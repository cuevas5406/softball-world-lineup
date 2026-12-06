"""Run only against a fresh PostgreSQL 17 cluster in loopback."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import sys
import psycopg

directory = Path(__file__).resolve().parent
with psycopg.connect(host="127.0.0.1", hostaddr="127.0.0.1", port=int(sys.argv[1]),
                     dbname="swl_players_isolated", user="postgres", autocommit=True) as connection:
    print("PostgreSQL", connection.execute("SHOW server_version").fetchone()[0])
    connection.execute((directory / "ensayo.sql").read_text(), prepare=False)
    connection.execute((directory.parent / "12_posiciones_del_pelotero.sql").read_text(), prepare=False)
    source = (directory.parent / "48_vinculacion_v58" / "SWL-Vinculacion-V58-LAB.sql").read_text()
    issuer = source[source.index("CREATE FUNCTION swl_private.v58_check_link_issuer"):
                    source.index("CREATE FUNCTION public.swl_v58_player_invitation")]
    connection.execute(issuer, prepare=False)
    connection.execute((directory / "SWL-V59-peloteros-transaccion-LAB.sql").read_text(), prepare=False)
    connection.execute((directory / "regresion.sql").read_text(), prepare=False)
    print("OK registro, edición, lectura, invitación, identidad, expiración y ACL")
    with psycopg.connect(host="127.0.0.1", hostaddr="127.0.0.1", port=int(sys.argv[1]),
                         dbname="swl_players_isolated", user="postgres", autocommit=True) as reopened:
        reopened.execute("""
          SELECT set_config('request.jwt.claim.sub',id::text,false)
          FROM auth.users WHERE email='player@example.invalid'
        """)
        reopened.execute("SET ROLE authenticated")
        assert reopened.execute("""
            SELECT primary_position,secondary_position FROM public.swl_v59_player_positions()
        """).fetchone() == ("SS", "2B")
    print("OK posiciones confirmadas desde otra conexión autenticada")
    proposal = directory.parent / "60_pf_registro"
    registration = """
      SELECT public.swl_v56_register_player_positions(t.id,'Jodon','Prueba Uno','90','DH','1B','')
      FROM public.teams t LIMIT 1
    """
    connection.execute("SELECT set_config('request.jwt.claim.sub',created_by::text,false) FROM public.teams")
    try:
        connection.execute(registration)
        raise AssertionError("La versión previa debe rechazar DH")
    except psycopg.errors.RaiseException as error:
        assert "posición principal" in str(error)
    connection.execute("""
      CREATE FUNCTION public.swl_sign_player(t uuid,p uuid,refuerzo boolean) RETURNS boolean
      LANGUAGE plpgsql AS $$
      BEGIN
        IF EXISTS (SELECT FROM public.players WHERE id=p AND first_name='Fallido') THEN
          RAISE EXCEPTION 'Fichaje simulado rechazado';
        END IF;
        INSERT INTO public.rosters VALUES(t,p,refuerzo,NULL);
        RETURN true;
      END $$;
    """)
    connection.execute((proposal / "instalacion.sql").read_text(), prepare=False)
    row = connection.execute(registration).fetchone()[0]
    assert row["universal_id"].startswith("SWL-")
    assert connection.execute("""
      SELECT jersey_number,primary_position,secondary_position FROM public.players WHERE id=%s
    """, (row["player_id"],)).fetchone() == ("90", "DH", "1B")
    request = "10000000-0000-4000-8000-000000000001"
    atomic = """
      SELECT public.swl_pf_register_and_sign(t.id,%s,%s,'Prueba Dos','','DH','1B','')
      FROM public.teams t LIMIT 1
    """
    try:
        connection.execute(atomic, (request, "Fallido"))
        raise AssertionError("El fichaje debe fallar en la fixture")
    except psycopg.errors.RaiseException as error:
        assert "Fichaje simulado" in str(error)
    assert not connection.execute("SELECT EXISTS(SELECT FROM public.players WHERE first_name='Fallido')").fetchone()[0]
    registered = connection.execute(atomic, (request, "Prueba")).fetchone()[0]
    assert connection.execute(atomic, (request, "Prueba")).fetchone()[0] == registered
    assert connection.execute("SELECT count(*) FROM public.rosters WHERE player_id=%s",
                              (registered["player_id"],)).fetchone()[0] == 1
    try:
        connection.execute(atomic, (request, "Otro"))
        raise AssertionError("El mismo recibo no puede cambiar de payload")
    except psycopg.errors.InvalidParameterValue as error:
        assert "PF_REGISTRATION_REPLAY_MISMATCH" in str(error)
    actor = connection.execute("SELECT created_by FROM public.teams LIMIT 1").fetchone()[0]
    def concurrent_registration(_):
        with psycopg.connect(host="127.0.0.1", port=int(sys.argv[1]),
                             dbname="swl_players_isolated", user="postgres", autocommit=True) as concurrent:
            concurrent.execute("SELECT set_config('request.jwt.claim.sub',%s,false)", (str(actor),))
            return concurrent.execute(atomic, ("10000000-0000-4000-8000-000000000002", "Concurrencia")).fetchone()[0]
    with ThreadPoolExecutor(max_workers=2) as workers:
        first, second = workers.map(concurrent_registration, range(2))
    assert first == second
    assert connection.execute("SELECT count(*) FROM public.rosters WHERE player_id=%s",
                              (first["player_id"],)).fetchone()[0] == 1
    print("OK PF-01: alta y fichaje atómicos, reintento sin duplicar y rechazo de datos distintos")
    invitation = directory.parent / "64_pf_invitacion"
    connection.execute((invitation / "instalacion.sql").read_text(), prepare=False)
    claimant = connection.execute("""INSERT INTO auth.users VALUES
      (gen_random_uuid(),'pf-claimant@example.invalid',now()) RETURNING id""").fetchone()[0]
    connection.execute("SELECT set_config('request.jwt.claim.sub',%s,false)", (str(claimant),))
    assert connection.execute("SELECT public.swl_pf_link_request('request',%s)",
                              (registered["universal_id"],)).fetchone()[0] == {"state": "requested"}
    assert connection.execute("SELECT count(*) FROM swl_private.player_identity WHERE account_id=%s",
                              (claimant,)).fetchone()[0] == 0
    connection.execute("SELECT set_config('request.jwt.claim.sub',%s,false)", (str(actor),))
    team_id = connection.execute("SELECT id FROM public.teams LIMIT 1").fetchone()[0]
    pending = connection.execute("SELECT public.swl_pf_link_request('status',NULL,%s,%s)",
                                 (team_id, registered["player_id"])).fetchone()[0]["requests"]
    assert len(pending) == 1 and pending[0]["email"] == "pf-claimant@example.invalid"
    assert connection.execute("SELECT public.swl_pf_link_request('approve',NULL,%s,%s,%s)",
                             (team_id, registered["player_id"], pending[0]["id"])).fetchone()[0] == {"state": "linked"}
    connection.execute((invitation / "reversion.sql").read_text(), prepare=False)
    assert connection.execute("SELECT count(*) FROM swl_private.player_identity WHERE account_id=%s",
                             (claimant,)).fetchone()[0] == 1
    connection.execute("DELETE FROM swl_private.player_identity WHERE account_id=%s", (claimant,))
    print("OK PF-02: el código solicita, el administrador aprueba y el rollback conserva el vínculo")
    connection.execute("""
      CREATE TABLE swl_private.v59_fan_adult_authorization(
        player_id uuid PRIMARY KEY, evidence_ref text NOT NULL, revoked_at timestamptz);
      CREATE TABLE swl_private.v59_public_player(player_id uuid PRIMARY KEY, listed boolean);
      CREATE FUNCTION swl_private.v59_fan_can_list(p uuid) RETURNS boolean
      LANGUAGE sql AS $$ SELECT EXISTS(SELECT FROM swl_private.v59_fan_adult_authorization
        WHERE player_id=p AND revoked_at IS NULL) $$;
    """)
    visibility = directory.parent / "63_pf_visibilidad"
    at_registration = directory.parent / "65_pf_visibilidad_alta"
    for migration in (visibility, at_registration):
        connection.execute((migration / "instalacion.sql").read_text(), prepare=False)
    call = """SELECT public.swl_pf_register_public_player(
      %s,'10000000-0000-4000-8000-000000000003','Adulto','Sintético','','DH','1B','',%s,true,'AUT-ABCDEFGH')"""
    connection.execute("SET ROLE authenticated")
    try:
        connection.execute(call, (team_id, False))
        raise AssertionError("Debe rechazar el alta pública sin mayoría de edad verificada")
    except psycopg.errors.InvalidParameterValue:
        pass
    published = connection.execute(call, (team_id, True)).fetchone()[0]
    assert published["publication"] == "public"
    assert connection.execute(call, (team_id, True)).fetchone()[0] == published
    connection.execute("SELECT public.swl_pf_publication('withdraw',%s,%s)",
                       (published["player_id"], team_id))
    assert connection.execute(call, (team_id, True)).fetchone()[0]["publication"] == "withdrawn"
    connection.execute("RESET ROLE")
    assert connection.execute("SELECT count(*) FROM swl_private.player_identity WHERE player_id=%s",
                              (published["player_id"],)).fetchone()[0] == 0
    assert connection.execute("SELECT count(*) FROM public.players WHERE first_name='Adulto'").fetchone()[0] == 1
    for migration in (at_registration, visibility):
        connection.execute((migration / "reversion.sql").read_text(), prepare=False)
    assert connection.execute("SELECT count(*) FROM swl_private.pf_publication_audit WHERE player_id=%s",
                              (published["player_id"],)).fetchone()[0] == 2
    print("OK PF-11: alta pública atómica, reintento sin duplicar y retiro respetado")
    connection.execute((proposal / "reversion.sql").read_text(), prepare=False)
    assert connection.execute("SELECT primary_position FROM public.players WHERE id=%s",
                              (row["player_id"],)).fetchone()[0] == "DH"
    print("OK PF-01: reproducción previa, alta DH/1B y conservación al revertir")
    connection.execute((directory / "SWL-V59-peloteros-reversion-LAB.sql").read_text(), prepare=False)
    assert connection.execute("""
      SELECT count(*)=1 AND NOT has_function_privilege(
        'authenticated','public.swl_v59_whatsapp_invitation(text,uuid,uuid,text)','EXECUTE')
      FROM swl_private.player_identity
    """).fetchone()[0]
    print("OK reversión conserva el vínculo y suspende el acceso")
