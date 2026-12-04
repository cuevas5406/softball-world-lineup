"""Run only against a fresh PostgreSQL 17 cluster in loopback."""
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
    connection.execute((directory / "SWL-V59-peloteros-reversion-LAB.sql").read_text(), prepare=False)
    assert connection.execute("""
      SELECT count(*)=1 AND NOT has_function_privilege(
        'authenticated','public.swl_v59_whatsapp_invitation(text,uuid,uuid,text)','EXECUTE')
      FROM swl_private.player_identity
    """).fetchone()[0]
    print("OK reversión conserva el vínculo y suspende el acceso")
