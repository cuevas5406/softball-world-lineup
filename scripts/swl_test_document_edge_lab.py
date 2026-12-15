"""Orchestrate synthetic PF-06 checks without printing requests or diagnostics."""
import hashlib
import json
import os
from pathlib import Path
import secrets
import subprocess
import sys
import time
import urllib.request
from urllib.parse import urlsplit
from uuid import UUID

import psycopg
from psycopg.conninfo import conninfo_to_dict

import swl_provision_document_edge_lab as provision
from swl_stage_document_edge_key import recover, stage

BASE = f"https://{provision.PROJECT}.supabase.co"
REFERENCE = f"PF06-SYNTH-{os.environ['GITHUB_RUN_ID']}-{os.environ['GITHUB_RUN_ATTEMPT']}"
ROUTE = "/functions/v1/swl-document-edge"
KEY = Path("/run/swl-pf06/custodian.pem")


class CheckpointFailure(Exception):
    pass


def require(condition, label):
    if not condition:
        raise CheckpointFailure(label)


def request(url, method, data=None, headers=None):
    require(urlsplit(url).scheme == "https", "HTTPS required")
    req = urllib.request.Request(url, data=data, method=method, headers=headers or {})
    opener = urllib.request.build_opener(provision.RejectRedirect())
    try:
        with opener.open(req, timeout=15) as response:
            return response.status, response.read(65537)
    except urllib.error.HTTPError as error:
        with error:
            return error.code, error.read(65537)


def call(path, apikey, body, token=None):
    headers = {"apikey": apikey, "Content-Type": "application/json"}
    if token:
        headers["Authorization"] = "Bearer " + token
    code, raw = request(BASE + path, "POST", json.dumps(body).encode(), headers)
    try:
        data = json.loads(raw)
    except ValueError:
        data = None
    return code, data


def admin():
    params = conninfo_to_dict(os.environ["SWL_LAB_ADMIN_DSN"])
    provision.validate_admin_parameters(params)
    connection = psycopg.connect(**provision.connection_parameters(params), autocommit=True)
    try:
        provision.assert_tls(connection, "postgres")
    except BaseException:
        connection.close()
        raise
    return connection


def api(method="GET", payload=None):
    return provision.secret_api(os.environ["SWL_LAB_MANAGEMENT_TOKEN"], method, payload)


def sports(connection, teams):
    return connection.execute(
        """
        SELECT md5(coalesce(string_agg(md5(t::text),'' ORDER BY t.id),''))
        FROM public.teams t WHERE t.id=ANY(%s)
        """, (teams,)
    ).fetchone()[0], connection.execute(
        """
        SELECT md5(coalesce(string_agg(md5(r::text),'' ORDER BY md5(r::text)),''))
        FROM public.rosters r WHERE r.team_id=ANY(%s)
        """, (teams,)
    ).fetchone()[0]


def cron(connection):
    return connection.execute(
        """
        SELECT max(d.end_time) FROM cron.job j JOIN cron.job_run_details d USING(jobid)
        WHERE j.jobname='swl-push-dispatch-minute' AND j.active AND d.status='succeeded'
        """
    ).fetchone()[0]


def fixture(connection):
    f = json.loads(os.environ["SWL_PF06_SYNTHETIC_FIXTURE"])
    require(f["publishable_key"].startswith("sb_publishable_"), "publishable key required")
    team, other, player = (UUID(f[k]) for k in ("team", "other_team", "player"))
    require(team != other, "distinct synthetic teams")
    require(connection.execute(
        "SELECT count(*) FROM public.teams WHERE id=ANY(%s) AND name LIKE 'PF06-SYNTH-%%'",
        ([team, other],),
    ).fetchone() == (2,), "synthetic team markers")
    require(connection.execute(
        "SELECT EXISTS(SELECT FROM public.players WHERE id=%s AND first_name='PF06-SYNTH')",
        (player,),
    ).fetchone() == (True,), "synthetic player marker")
    require(connection.execute(
        "SELECT EXISTS(SELECT FROM public.rosters WHERE team_id=%s AND player_id=%s AND removed_at IS NULL)",
        (team, player),
    ).fetchone() == (True,), "synthetic roster")
    logins = {}
    for label in ("manager", "outsider"):
        identity = f[label]
        require(identity["email"].endswith("@example.invalid")
                and identity["email"].startswith("pf06-synth-"), "synthetic account marker")
        status, auth = call("/auth/v1/token?grant_type=password", f["publishable_key"], identity)
        require(status == 200 and isinstance(auth, dict), "synthetic sign-in")
        require(auth["user"]["email"] == identity["email"], "account match")
        logins[label] = (UUID(auth["user"]["id"]), auth["access_token"])
    mgr, outside = (logins[label][0] for label in ("manager", "outsider"))
    require(mgr != outside, "distinct synthetic accounts")
    require(connection.execute(
        """
        SELECT swl_private.pf99b_can_manage_roster(%s,%s),
               swl_private.pf99b_can_manage_roster(%s,%s),
               swl_private.pf99b_can_manage_roster(%s,%s)
        """, (team, mgr, team, outside, other, mgr)
    ).fetchone() == (True, False, False), "fixture permissions")
    require(connection.execute(
        """
        SELECT NOT EXISTS(SELECT FROM swl_private.pf_team_document WHERE player_id=%s)
           AND NOT EXISTS(SELECT FROM swl_private.pf_document_consent
                           WHERE player_id=%s AND revoked_at IS NULL AND expires_at>now())
        """, (player, player),
    ).fetchone() == (True,), "fresh synthetic fixture")
    return f["publishable_key"], team, other, player, logins


def backup(directory):
    custody = json.loads(os.environ["SWL_PF06_CUSTODY_URLS"])
    require(KEY.is_file(), "custodian key mount")
    public = directory / "recipient.pem"
    bundle = directory / "backup.bin"
    subprocess.run(
        ["openssl", "pkey", "-in", str(KEY), "-pubout", "-out", str(public)],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True,
    )
    stage(public, bundle)
    data = bundle.read_bytes()
    put, _ = request(custody["put"], "PUT", data, {"If-None-Match": "*"})
    require(put in (200, 201, 204), "external custody upload")
    get, copy = request(custody["get"], "GET")
    require(get == 200 and copy == data, "external custody round trip")
    checked = directory / "external-copy.bin"
    checked.write_bytes(copy)
    require(recover(KEY, checked) == recover(KEY, bundle), "RSA recovery")
    print("External encrypted backup verified. SHA-256 " + hashlib.sha256(data).hexdigest())
    return checked


def scoped_revoke(connection):
    ids = connection.execute(
        "SELECT id FROM swl_private.pf_document_consent WHERE evidence_reference=%s AND revoked_at IS NULL",
        (REFERENCE,),
    ).fetchall()
    for (grant_id,) in ids:
        connection.execute("SELECT public.swl_pf_revoke_document_consent(%s)", (grant_id,))
    require(connection.execute(
        "SELECT NOT EXISTS(SELECT FROM swl_private.pf_document_consent "
        "WHERE evidence_reference=%s AND revoked_at IS NULL)", (REFERENCE,),
    ).fetchone() == (True,), "synthetic consent cleanup")


def run_checks(admin_factory=admin):
    with admin_factory() as connection:
        key, team, other, player, logins = fixture(connection)
        before = sports(connection, [team, other])
        initial_cron = cron(connection)
        require(initial_cron is not None, "cron baseline")
        manager, manager_token = logins["manager"]
        _, outsider_token = logins["outsider"]
        sample = "SYN-" + secrets.token_hex(8)

        def edge(action, token=manager_token, scope=team, number=None):
            body = {"p_action": action, "p_team": str(scope), "p_player": str(player)}
            if number is not None:
                body.update(p_kind="otro", p_number=number)
            return call(ROUTE, key, body, token)

        # Allow propagation of the deployment, before any synthetic mutations.
        for attempt in range(8):
            if edge("export", None)[0] == 401:
                break
            time.sleep(5)
        else:
            raise CheckpointFailure("Edge authentication")
        require(edge("capture", number=sample)[0] == 403, "missing consent")
        require(edge("export", outsider_token)[0] == 403, "user isolation")
        require(edge("export", scope=other)[0] == 403, "team isolation")
        for rpc, body in [
            ("swl_pf_my_identity_document", {"p_action": "status"}),
            ("swl_pf_team_document", {"p_team": str(team), "p_player": str(player), "p_action": "export"}),
        ]:
            status, _ = call("/rest/v1/rpc/" + rpc, key, body, manager_token)
            require(status in (401, 403, 404), "legacy RPC denied")

        grants = {}
        for scope in ("capture", "export"):
            grants[scope] = connection.execute(
                "SELECT public.swl_pf_register_document_consent("
                "%s,%s,%s,%s,%s,now()+interval '15 minutes')",
                (team, player, manager, scope, REFERENCE),
            ).fetchone()[0]
        require(edge("capture", number=sample)[0] == 200, "consented capture")
        status, data = edge("export")
        require(status == 200 and data.get("number") == sample, "AES-GCM round trip")
        require(connection.execute(
            """
            SELECT encrypted_number IS NOT NULL
              AND convert_from(encrypted_number,'UTF8') LIKE 'v1.%%'
              AND convert_from(encrypted_number,'UTF8')<>%s
            FROM swl_private.pf_team_document WHERE team_id=%s AND player_id=%s
            """, (sample, team, player),
        ).fetchone() == (True,), "ciphertext in PostgreSQL")
        scoped_revoke(connection)
        require(edge("export")[0] == 403, "export revocation")
        require(edge("capture", number=sample)[0] == 403, "capture revocation")
        audit = connection.execute(
            "SELECT grant_id,action,count(*) FROM swl_private.pf_document_access "
            "WHERE grant_id=ANY(%s) GROUP BY 1,2",
            (list(grants.values()),),
        ).fetchall()
        require(set(audit) == {(grants[scope], scope, 1) for scope in grants}, "document audit")
        require(sports(connection, [team, other]) == before, "sports fixture unchanged")
        for attempt in range(9):
            current = cron(connection)
            if current and current > initial_cron:
                break
            time.sleep(10)
        else:
            raise CheckpointFailure("notification cron continuity")
        print("PF06 live synthetic Edge checks passed")


def verify_clean(admin_factory=admin):
    with admin_factory() as connection:
        state = connection.execute(
            "SELECT NOT rolcanlogin,rolpassword IS NULL,"
            "NOT EXISTS(SELECT FROM pg_stat_activity WHERE usename=rolname)"
            " FROM pg_catalog.pg_authid WHERE rolname=%s", (provision.ROLE,),
        ).fetchone()
        require(state == (True, True, True), "role, password and sessions")
        require(connection.execute(
            "SELECT NOT EXISTS(SELECT FROM swl_private.pf_document_consent "
            "WHERE evidence_reference=%s AND revoked_at IS NULL)", (REFERENCE,),
        ).fetchone() == (True,), "no active pilot consent")
    require(not (set(provision.SECRET_NAMES) & api()), "temporary secrets absent")
    print("PF06 independently verified NOLOGIN, null password, zero sessions and no temporary secrets")


def main():
    action = sys.argv[1]
    if action == "prepare":
        with admin() as connection:
            provision.check_role(connection)
            fixture(connection)
        require(not (set(provision.SECRET_NAMES) & api()), "empty secret slots")
        backup(Path(sys.argv[2]))
    elif action == "test":
        run_checks()
    elif action == "revoke":
        with admin() as connection:
            scoped_revoke(connection)
    elif action == "verify":
        verify_clean()
    else:
        raise ValueError("Unknown mode")


if __name__ == "__main__":
    try:
        main()
    except CheckpointFailure as error:
        sys.exit(f"PF06 failed: {error}")  # Only fixed checkpoint labels reach this branch.
    except BaseException:
        sys.exit("PF06 failed. Sensitive diagnostics suppressed.")
