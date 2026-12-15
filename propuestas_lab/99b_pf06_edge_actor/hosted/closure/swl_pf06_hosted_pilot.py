"""Candidate coordinator. Requires a pre-existing, explicitly approved custodian."""
import base64
import re
import json
import os
import subprocess
import sys
import urllib.parse
import urllib.request

import psycopg
from psycopg.conninfo import conninfo_to_dict

import swl_provision_document_edge_pooler as provision
from swl_pf06_bootstrap_fixture import bootstrap
from swl_pf06_managed_custody import stage_and_verify
from swl_pf06_offline_custody import verify
from swl_stage_document_edge_key import PROJECT

EDGE_COMMIT = "f5d1639c4eaeee81ea6b44dcce97b86aa1d08ed9"


def custody_clients(config):
    import boto3

    url = os.environ["ACTIONS_ID_TOKEN_REQUEST_URL"]
    separator = "&" if "?" in url else "?"
    request = urllib.request.Request(
        url + separator + urllib.parse.urlencode({"audience": "sts.amazonaws.com"}),
        headers={"Authorization": "Bearer " + os.environ["ACTIONS_ID_TOKEN_REQUEST_TOKEN"]},
    )
    with urllib.request.build_opener(provision.RejectRedirect()).open(request, timeout=10) as response:
        token = json.load(response)["value"]
    sts = boto3.client("sts", region_name=config["region"])
    credentials = sts.assume_role_with_web_identity(
        RoleArn=config["role_arn"], RoleSessionName="swl-pf06-lab",
        WebIdentityToken=token, DurationSeconds=900,
    )["Credentials"]
    session = boto3.Session(
        aws_access_key_id=credentials["AccessKeyId"],
        aws_secret_access_key=credentials["SecretAccessKey"],
        aws_session_token=credentials["SessionToken"], region_name=config["region"],
    )
    return session.client("kms"), session.client("s3")


def admin():
    params = conninfo_to_dict(os.environ["SWL_LAB_POOLER_ADMIN_DSN"])
    provision.validate_admin_parameters(params)
    conn = psycopg.connect(**provision.connection_parameters(params), autocommit=True)
    try:
        provision.assert_tls(conn, "postgres")
    except BaseException:
        conn.close()
        raise
    return conn


def api(method="GET", payload=None):
    return provision.secret_api(os.environ["SWL_LAB_MANAGEMENT_TOKEN"], method, payload)


def pilot():
    # Import the established live checks. Their connection factory is passed
    # explicitly so the earlier dedicated pilot keeps its original transport.
    from swl_test_document_edge_lab import fixture, run_checks, scoped_revoke

    checkout = os.environ["SWL_PF06_EDGE_CHECKOUT"]
    revision = subprocess.check_output(
        ["git", "rev-parse", "HEAD"], cwd=checkout, stderr=subprocess.DEVNULL, text=True
    ).strip()
    if revision != EDGE_COMMIT:
        raise RuntimeError("Unauthorized Edge revision")

    with admin() as connection:
        if connection.execute(
            "SELECT pg_try_advisory_lock(%s)", (provision.LOCK_ID,)
        ).fetchone() != (True,):
            raise RuntimeError("Pilot mutex busy")
        provision.check_role(connection)
        if set(provision.SECRET_NAMES) & api():
            raise RuntimeError("Pilot secrets occupied")
        offline = os.environ.get("SWL_PF06_OFFLINE_RECEIPT")
        if offline:
            key = os.environ.pop("SWL_PF06_OFFLINE_DOCUMENT_KEY").encode("ascii")
            public = base64.b64decode(os.environ["SWL_PF06_CUSTODIAN_PUBLIC_PEM_B64"], validate=True)
            receipt = {"sha256": verify(
                key, json.loads(offline), public, os.environ["SWL_PF06_CUSTODIAN_PUBLIC_SHA256"],
            )}
        else:
            config = json.loads(os.environ["SWL_PF06_KMS_CUSTODY"])
            key, receipt = stage_and_verify(
                *custody_clients(config), key_arn=config["key_arn"], bucket=config["bucket"],
                run_id=os.environ["GITHUB_RUN_ID"], attempt=os.environ["GITHUB_RUN_ATTEMPT"],
            )
        if not re.fullmatch(rb"[0-9a-f]{64}", key):
            raise RuntimeError("Unexpected documentary key format")
        print("PF06 external recovery verified. SHA-256 " + receipt["sha256"], flush=True)
        if not os.environ.get("SWL_PF06_SYNTHETIC_FIXTURE"):
            manifest = bootstrap(connection, os.environ["SWL_LAB_MANAGEMENT_TOKEN"])
            os.environ["SWL_PF06_SYNTHETIC_FIXTURE"] = json.dumps(manifest)
        fixture(connection)
        params = provision.connection_parameters(
            conninfo_to_dict(os.environ["SWL_LAB_POOLER_ADMIN_DSN"])
        )
        # The runner's provisioning function removes any resources created
        # after its own preflight if provisioning itself fails.
        provision.provision(connection, psycopg.connect, params, api, key)
        try:
            env = {name: os.environ[name] for name in ("HOME", "PATH") if name in os.environ}
            env["SUPABASE_ACCESS_TOKEN"] = os.environ["SWL_LAB_MANAGEMENT_TOKEN"]
            subprocess.run(
                ["supabase", "functions", "deploy", "swl-document-edge",
                 "--project-ref", PROJECT, "--use-api"],
                cwd=checkout, env=env,
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True,
            )
            run_checks(admin)
        finally:
            cleaned = provision.cleanup(connection, api)
            scoped_revoke(connection)
            if not cleaned:
                raise RuntimeError("Pilot cleanup incomplete")


def guarded_main():
    if (os.environ.get("GITHUB_REPOSITORY"), os.environ.get("GITHUB_REF"),
        os.environ.get("GITHUB_EVENT_NAME")) != (
        "cuevas5406/softball-world-lineup", "refs/heads/pruebas-de-V5.9", "workflow_dispatch"
    ):
        raise RuntimeError("Unauthorized workflow context")
    from swl_test_document_edge_lab import fixture, scoped_revoke, verify_clean

    action = sys.argv[1]
    if action == "preflight":
        with admin() as connection:
            provision.check_role(connection)
            if os.environ.get("SWL_PF06_SYNTHETIC_FIXTURE"):
                fixture(connection)
            if set(provision.SECRET_NAMES) & api():
                raise RuntimeError("Pilot secrets occupied")
    elif action == "pilot":
        pilot()
    elif action == "cleanup":
        with admin() as connection:
            cleaned = provision.cleanup(connection, api)
            scoped_revoke(connection)
            if not cleaned:
                raise RuntimeError("Pilot cleanup incomplete")
    elif action == "verify":
        verify_clean(admin)
    else:
        raise ValueError("Unknown operation")


if __name__ == "__main__":
    try:
        guarded_main()
    except BaseException:
        raise SystemExit("PF06 hosted candidate failed. Sensitive diagnostics suppressed; verify cleanup.") from None
