import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {PGlite} from '@electric-sql/pglite';

const file = name => readFileSync(new URL(name, import.meta.url), 'utf8');
const db = new PGlite();
const run = sql => db.exec(sql);
const scalar = async sql => (await db.query(sql)).rows[0].value;
const B = '555553de-0a0d-43bb-a9d5-41b89bae035f';
const A = '10000000-0000-4000-8000-000000000001';
const other = '10000000-0000-4000-8000-000000000002';
const ids = [A, B, other].map(id => "('" + id + "')").join(',');
const check = async (id, aal, expected, validSession = true) => {
  await db.query("select set_config('fixture.claims', $1, false)", [
    JSON.stringify({sub:id, aal, session_id:validSession ? id : other}),
  ]);
  await run('SET ROLE authenticated');
  assert.equal(await scalar('select public.swl_pf_backoffice_totp_enrollment_allowed() as value'), expected);
  await run('RESET ROLE');
};
try {
  await run(`
    CREATE ROLE fixture_installer;
    CREATE ROLE supabase_auth_admin;
    CREATE ROLE authenticated;
    CREATE ROLE anon;
    CREATE ROLE service_role;
    CREATE ROLE authenticator;
    CREATE SCHEMA auth AUTHORIZATION supabase_auth_admin;
    CREATE SCHEMA swl_private AUTHORIZATION fixture_installer;
    CREATE TABLE auth.users(id uuid PRIMARY KEY, deleted_at timestamptz, banned_until timestamptz);
    CREATE TABLE auth.sessions(id uuid, user_id uuid, not_after timestamptz);
    CREATE TABLE auth.mfa_factors(user_id uuid, factor_type text, status text);
    ALTER TABLE auth.mfa_factors OWNER TO supabase_auth_admin;
    CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql STABLE
      AS $$ SELECT current_setting('fixture.claims', true)::jsonb $$;
    CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE
      AS $$ SELECT (auth.jwt()->>'sub')::uuid $$;
    GRANT USAGE ON SCHEMA auth TO fixture_installer;
    GRANT SELECT ON auth.users, auth.sessions TO fixture_installer;
    GRANT SELECT, UPDATE, TRIGGER ON auth.mfa_factors TO fixture_installer;
    GRANT CREATE ON SCHEMA public TO fixture_installer;
    CREATE TABLE swl_private.v59_ad_admin(user_id uuid);
    CREATE TABLE swl_private.pf_stadium_reviewer(account_id uuid);
    ALTER TABLE swl_private.v59_ad_admin OWNER TO fixture_installer;
    ALTER TABLE swl_private.pf_stadium_reviewer OWNER TO fixture_installer;
    INSERT INTO auth.users(id) VALUES ${ids};
    INSERT INTO auth.sessions SELECT id,id,NULL FROM auth.users;
    INSERT INTO swl_private.pf_stadium_reviewer VALUES ('${A}');
    SET ROLE fixture_installer;
  `);
  await run(file('reversion.sql').match(/CREATE OR REPLACE FUNCTION public[\s\S]+?\$\$;/)[0]);
  await run(`
    REVOKE ALL ON FUNCTION public.swl_pf_backoffice_totp_enrollment_allowed() FROM PUBLIC;
    GRANT EXECUTE ON FUNCTION public.swl_pf_backoffice_totp_enrollment_allowed() TO authenticated;
    RESET ROLE;
  `);
  await check(A, 'aal1', true);
  await check(B, 'aal1', false);
  await run("SET ROLE fixture_installer");
  await run(file('instalacion.sql').replace("current_user <> 'postgres'", "current_user <> 'fixture_installer'"));
  await run('RESET ROLE');
  await check(A, 'aal1', true);
  await check(B, 'aal1', true);
  await check(B, 'aal2', false);
  await check(other, 'aal1', false);
  await check(B, 'aal1', false, false);
  await run("UPDATE swl_private.pf_mfa_b_enrollment SET expires_at=now()-interval '1 second'");
  await check(B, 'aal1', false);
  await run(`
    UPDATE swl_private.pf_mfa_b_enrollment SET expires_at=now()+interval '1 hour';
    SET ROLE supabase_auth_admin;
    INSERT INTO auth.mfa_factors VALUES ('${B}','totp','unverified'), ('${A}','totp','verified');
    RESET ROLE;
  `);
  await check(B, 'aal1', true);
  await run(`
    SET ROLE supabase_auth_admin;
    UPDATE auth.mfa_factors SET status='verified' WHERE user_id='${B}';
    RESET ROLE;
  `);
  assert.equal(await scalar('select consumed_at is not null as value from swl_private.pf_mfa_b_enrollment'), true);
  await check(B, 'aal1', false);
  await run(`DELETE FROM auth.mfa_factors WHERE user_id='${B}'`);
  await check(B, 'aal1', false);
  assert.equal(await scalar("select has_table_privilege('authenticated','swl_private.pf_mfa_b_enrollment','SELECT') as value"), false);
  await run(`INSERT INTO auth.mfa_factors VALUES ('${B}','totp','verified')`);
  await run('SET ROLE fixture_installer');
  await run(file('reversion.sql').replace("current_user <> 'postgres'", "current_user <> 'fixture_installer'"));
  await run('RESET ROLE');
  await check(A, 'aal1', true);
  await check(B, 'aal1', false);
  assert.equal(await scalar("select to_regclass('swl_private.pf_mfa_b_enrollment') is null as value"), true);
  assert.equal(await scalar("select not exists (select from pg_trigger where tgname='swl_pf_mfa_b_consume') as value"), true);
  assert.equal(await scalar(`select count(*)::int as value from auth.mfa_factors where user_id='${B}' and status='verified'`), 1);
  console.log('SWL_MFA_B_INSTALL_EXPIRY_CONSUMPTION_ROLLBACK_OK');
} finally {
  await db.close();
}
