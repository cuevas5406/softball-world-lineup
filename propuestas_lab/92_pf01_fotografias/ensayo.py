"""Test the storage policy in a fresh loopback database; never touches remote files."""
from pathlib import Path
import sys
import psycopg

folder = Path(__file__).resolve().parent
actor = "10000000-0000-4000-8000-000000000001"
other = "10000000-0000-4000-8000-000000000002"
old, new = (f"{actor}/{number}.jpg" for number in (1,2))
with psycopg.connect(host="127.0.0.1",port=int(sys.argv[1]),dbname="swl_v59_isolated",
                     user="postgres",autocommit=True) as db:
    db.execute("""
      CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
      CREATE SCHEMA auth; CREATE SCHEMA swl_private; CREATE SCHEMA storage;
      CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql AS
        $$ SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
      CREATE TABLE swl_private.player_identity(account_id uuid PRIMARY KEY,bio text,photo_path text);
      CREATE TABLE swl_private.v59_fan_adult_authorization(approved_photo_url text);
      CREATE TABLE storage.objects(bucket_id text,name text);
      ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY;
      CREATE POLICY test_read ON storage.objects FOR SELECT TO authenticated USING (true);
      GRANT USAGE ON SCHEMA storage,swl_private TO authenticated;
      GRANT SELECT,DELETE ON storage.objects TO authenticated;
    """)
    source=(folder.parent / "28_v57_roles_box_score.sql").read_text()
    part=source[source.index("create function swl_private.can_store_player_photo"):
                source.index("grant usage on schema swl_private")]
    db.execute(part)
    part=source[source.index("create function public.swl_v57_update_my_player"):
                source.index("create function swl_private.game_batting")]
    db.execute(part)
    db.execute("INSERT INTO swl_private.player_identity VALUES(%s,NULL,%s)",(actor,old))
    db.execute("INSERT INTO storage.objects VALUES('swl-player-photos',%s),('swl-player-photos',%s)",(old,new))
    db.execute((folder / "instalacion.sql").read_text())
    def user(uid):
        db.execute("RESET ROLE")
        db.execute("SELECT set_config('request.jwt.claim.sub',%s,false)",(uid,))
        db.execute("SET ROLE authenticated")
    user(actor)
    assert db.execute("DELETE FROM storage.objects WHERE name=%s",(old,)).rowcount==0
    assert db.execute("SELECT public.swl_pf_replace_my_player_photo(%s,%s)",(old,new)).fetchone()[0]==old
    user(other)
    assert db.execute("DELETE FROM storage.objects WHERE name=%s",(old,)).rowcount==0
    user(actor)
    try:
        db.execute("SELECT public.swl_v57_update_my_player(NULL,%s)",(old,))
    except psycopg.Error as error:
        assert error.diag.message_primary=="PF_PHOTO_RETIRED"
    else:
        raise AssertionError("No se bloqueó la revinculación de un objeto retirado")
    assert db.execute("DELETE FROM storage.objects WHERE name=%s",(new,)).rowcount==0
    assert db.execute("DELETE FROM storage.objects WHERE name=%s",(old,)).rowcount==0
    db.execute("RESET ROLE")
    db.execute((folder / "reversion.sql").read_text())
    assert db.execute("SELECT photo_path FROM swl_private.player_identity").fetchone()[0]==new
    assert db.execute("SELECT count(*) FROM storage.objects").fetchone()[0] == 2
    print("OK 92: propiedad, rutas preservadas, sin borrado y reversión")
