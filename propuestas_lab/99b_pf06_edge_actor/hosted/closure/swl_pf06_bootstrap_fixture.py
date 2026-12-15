"""One-shot synthetic Auth and roster bootstrap for the approved LAB pilot."""
import hashlib
import json
from pathlib import Path
import secrets
from urllib.request import Request, build_opener
from uuid import UUID

from swl_provision_document_edge_pooler import PROJECT, RejectRedirect, ROLE, assert_tls

FIXTURE_HASH = "fc00c65eed3b39f8086e860023364c860032e24592f36bc5655c75fa0532de0b"
NAMES = {
    "manager": "pf06-synth-manager-v59@example.invalid",
    "outsider": "pf06-synth-observer-v59@example.invalid",
}
TEAM = "b62fd8d7-b714-4c1f-b416-2349cdcbf602"
OTHER = "b62fd8d7-b714-4c1f-b416-2349cdcbf603"
PLAYER = "b62fd8d7-b714-4c1f-b416-2349cdcbf604"


def request(url, method, headers, payload=None):
    data = json.dumps(payload).encode() if payload is not None else None
    req = Request(url, data=data, method=method, headers=headers)
    with build_opener(RejectRedirect()).open(req, timeout=15) as response:
        return json.loads(response.read(262145))


def bootstrap(connection, management_token):
    assert_tls(connection, "postgres")
    sql = Path(__file__).with_name("fixture.sql").read_bytes()
    if hashlib.sha256(sql).hexdigest() != FIXTURE_HASH:
        raise RuntimeError("Synthetic fixture hash mismatch")
    pristine = connection.execute(
        """
        SELECT NOT EXISTS(SELECT FROM auth.users WHERE email=ANY(%s))
           AND NOT EXISTS(SELECT FROM public.teams WHERE id=ANY(%s::uuid[]))
           AND NOT EXISTS(SELECT FROM public.players
                           WHERE id=%s::uuid OR universal_id='PF06-SYNTH-V59-01')
           AND EXISTS(SELECT FROM pg_roles WHERE rolname=%s AND NOT rolcanlogin)
        """, (list(NAMES.values()), [TEAM, OTHER], PLAYER, ROLE),
    ).fetchone()
    if pristine != (True,):
        raise RuntimeError("Synthetic fixture not pristine")
    keys = request(
        f"https://api.supabase.com/v1/projects/{PROJECT}/api-keys?reveal=true",
        "GET", {"Authorization": "Bearer " + management_token},
    )
    publishable = next((v for row in keys if isinstance(v := row.get("api_key"), str)
                        and v.startswith("sb_publishable_")), None)
    admin_key = next((v for row in keys if row.get("name") == "service_role"
                      and isinstance(v := row.get("api_key"), str) and v.count(".") == 2), None)
    if not publishable or not admin_key:
        raise RuntimeError("Existing LAB token cannot access the required Auth bootstrap keys")
    manifest = {"publishable_key": publishable, "team": TEAM, "other_team": OTHER, "player": PLAYER}
    for label, email in NAMES.items():
        password = secrets.token_urlsafe(32)
        user = request(
            f"https://{PROJECT}.supabase.co/auth/v1/admin/users", "POST",
            {"apikey": admin_key, "Authorization": "Bearer " + admin_key,
             "Content-Type": "application/json"},
            {"email": email, "password": password, "email_confirm": True},
        )
        if user.get("email") != email or not UUID(user["id"]):
            raise RuntimeError("Unexpected Auth identity")
        manifest[label] = {"email": email, "password": password}
    connection.execute(sql.decode("utf-8"))
    return manifest
