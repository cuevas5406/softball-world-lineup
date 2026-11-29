import assert from 'node:assert/strict';
import { readFile, mkdtemp, rm, appendFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { setTimeout as delay } from 'node:timers/promises';
import EmbeddedPostgres from 'embedded-postgres';

const directory = await mkdtemp(join(tmpdir(), 'swl-cl-pg-'));
const pg = new EmbeddedPostgres({
  databaseDir: directory,
  user: 'postgres',
  password: 'local-test',
  port: Number(process.env.SWL_LOCAL_TEST_PORT ?? 55437),
  persistent: false,
  onLog: () => {},
});
const fixture = await readFile(new URL('./esquema_sintetico.sql', import.meta.url), 'utf8');
const migration = await readFile(new URL('./transaccion_validacion.sql', import.meta.url), 'utf8');
const clients = [];
const connect = async () => {
  const client = pg.getPgClient();
  await client.connect();
  clients.push(client);
  return client;
};
const game = '30000000-0000-0000-0000-000000000001';
const manager = '20000000-0000-0000-0000-000000000001';
const review = 'SELECT public.swl_v57_review_cl_destinations($1,2,2,0,$2,$3,NULL) AS revision';
const parameters = [game, '{"runner":4,"batter":2}', '["runner","batter"]'];
const assume = async (client, role, actor) => {
  await client.query('BEGIN');
  await client.query(role === 'anon' ? 'SET LOCAL ROLE anon' : 'SET LOCAL ROLE authenticated');
  await client.query("SELECT set_config('request.jwt.claim.sub',$1,true)", [actor]);
};
let running = false;
try {
  await pg.initialise();
  await appendFile(join(directory, "postgresql.conf"), "\nunix_socket_directories = ''\n");
  await pg.start();
  running = true;
  const admin = await connect();
  await admin.query(fixture);
  const sportsState = async () => (await admin.query(`
    SELECT (SELECT jsonb_agg(g ORDER BY g.id) FROM swl_live_games g) AS games,
           (SELECT jsonb_agg(e ORDER BY e.game_id,e.version) FROM swl_game_events e) AS events,
           (SELECT jsonb_agg(u ORDER BY u.game_id,u.version) FROM swl_private.v57_dp_undo_state u) AS snapshots
  `)).rows;
  const schemaState = async () => (await admin.query(
    "SELECT to_regclass('swl_private.v57_cl_capture') AS capture"
  )).rows;
  const original = await sportsState();
  await admin.query(migration);
  assert.deepEqual(await sportsState(), original);
  assert.deepEqual(await schemaState(), [{capture: null}]);
  console.log('1. Transacción original y rollback íntegro: aprobado.');

  const corrupted = migration.replace('DO $verify$', `
    UPDATE public.swl_live_games SET status='IN_PROGRESS' WHERE game_pin='SWL-378859';
    DO $verify$`);
  assert.notEqual(corrupted, migration);
  await assert.rejects(admin.query(corrupted), {message: 'CL_PROTECTED_GAME_CHANGED'});
  await admin.query('ROLLBACK');
  assert.deepEqual(await sportsState(), original);
  assert.deepEqual(await schemaState(), [{capture: null}]);
  console.log('2. Fallo de integridad y rollback íntegro: aprobado.');

  assert.match(migration, /ROLLBACK;\s*$/);
  await admin.query(migration.replace(/ROLLBACK;\s*$/, 'COMMIT;'));
  await admin.query(`
    INSERT INTO auth.users VALUES('${manager}');
    INSERT INTO public.swl_live_games(id,game_pin,status,version,inning,is_top,away_team_id,away_manager_id)
    VALUES('${game}','SWL-990001','IN_PROGRESS',2,1,true,'10000000-0000-0000-0000-000000000001','${manager}');
    INSERT INTO public.swl_game_events VALUES
      (gen_random_uuid(),'${game}',1,1,true,'10000000-0000-0000-0000-000000000001','HIT','{"batter_id":"runner"}'),
      (gen_random_uuid(),'${game}',2,1,true,'10000000-0000-0000-0000-000000000001','HIT','{"batter_id":"batter"}');
  `);
  const beforeReview = await sportsState();
  const first = await connect();
  const second = await connect();
  await assume(first, 'authenticated', manager);
  await assume(second, 'authenticated', manager);
  assert.deepEqual((await first.query(review, parameters)).rows, [{revision:1}]);
  const competing = second.query(review, parameters).then(
    result => ({result}),
    error => ({error}),
  );
  let blocked = false;
  for (let attempt = 0; attempt < 100; attempt++) {
    const {rows} = await admin.query('SELECT pg_blocking_pids($1) AS blockers', [second.processID]);
    if (rows[0].blockers.includes(first.processID)) {
      blocked = true;
      break;
    }
    await delay(20);
  }
  assert.ok(blocked, 'La segunda sesión debe esperar el bloqueo de la primera');
  await first.query('COMMIT');
  const {error} = await competing;
  assert.equal(error?.code, '40001');
  assert.equal(error?.message, 'CL_REVIEW_STALE');
  await second.query('ROLLBACK');
  assert.deepEqual(await sportsState(), beforeReview);
  assert.deepEqual((await admin.query('SELECT revision FROM swl_private.v57_cl_destinations')).rows, [{revision:1}]);
  console.log('3. Dos sesiones PostgreSQL, una revisión confirmada y una obsoleta: aprobado.');

  for (const [role, actor] of [
    ['anon', ''],
    ['authenticated', '20000000-0000-0000-0000-000000000002'],
  ]) {
    await assume(second, role, actor);
    await assert.rejects(second.query(review, parameters), {code: '42501'});
    await second.query('ROLLBACK');
  }
  assert.deepEqual(await sportsState(), beforeReview);
  console.log('4. Rechazo de edición anónima y de una cuenta autenticada sin gestión: aprobado.');
} finally {
  await Promise.all(clients.map(client => client.end()));
  if (running) await pg.stop();
  await rm(directory, {recursive: true, force: true});
}
