import assert from 'node:assert/strict';
import { appendFile, mkdtemp, readFile, rm } from 'node:fs/promises';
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
if (!process.argv[2]) throw Error('Indique la ruta al esquema de LAB sin datos.');
const fixture = await readFile(process.argv[2], 'utf8');
const migration = await readFile(new URL('./SWL-Carreras-Limpias-transaccion-LAB.sql', import.meta.url), 'utf8');
const clients = [];
const connect = async () => {
  const client = pg.getPgClient();
  await client.connect();
  clients.push(client);
  return client;
};
const game = '30000000-0000-0000-0000-000000000001';
const manager = '20000000-0000-0000-0000-000000000001';
const rival = '20000000-0000-0000-0000-000000000002';
const fan = '20000000-0000-0000-0000-000000000003';
const playerAccount = '20000000-0000-0000-0000-000000000004';
const outsider = '20000000-0000-0000-0000-000000000005';
const home = '10000000-0000-0000-0000-000000000002';
const away = '10000000-0000-0000-0000-000000000001';
const runner = '40000000-0000-0000-0000-000000000001';
const batter = '40000000-0000-0000-0000-000000000002';
const pitcher = '40000000-0000-0000-0000-000000000003';
const review = 'SELECT public.swl_v57_review_cl_destinations($1,3,2,0,$2,$3,NULL) AS revision';
const parameters = [game, JSON.stringify({[runner]:3,[batter]:1}), JSON.stringify([runner,batter])];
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
  await admin.query(`
    INSERT INTO swl_private.v57_participation_gate VALUES(true);
    INSERT INTO auth.users(id) VALUES('${manager}'),('${rival}'),('${fan}'),('${playerAccount}'),('${outsider}');
    UPDATE profiles SET role='manager' WHERE id IN ('${manager}','${rival}');
    INSERT INTO teams(id,name,province,created_by) VALUES
      ('${away}','Visitante local de prueba','Prueba','${manager}'),
      ('${home}','Anfitrión local de prueba','Prueba','${rival}');
    INSERT INTO team_admins(team_id,user_id) VALUES ('${away}','${manager}'),('${home}','${rival}');
    INSERT INTO players(id,universal_id,first_name,last_name) VALUES
      ('${runner}','SWL-9991','Corredor','Prueba'),('${batter}','SWL-9992','Bateador','Prueba'),
      ('${pitcher}','SWL-9993','Lanzador','Prueba');
    INSERT INTO players(id,universal_id,first_name,last_name)
    SELECT gen_random_uuid(),'SWL-'||(9900+i)::text,'Bateador',i::text FROM generate_series(3,9) i;
    UPDATE profiles SET role='player',player_id='${runner}' WHERE id='${playerAccount}';
    INSERT INTO swl_live_games(game_pin,status,home_team_id,away_team_id,created_by,home_manager_id,away_manager_id,version)
    SELECT pin,'OFFICIAL','${home}','${away}','${manager}','${rival}','${manager}',2
    FROM unnest(ARRAY['SWL-378859','SWL-001542','SWL-280507']) AS pin;
    INSERT INTO swl_game_lineups(game_id,team_id,lineup,submitted_by,pitcher_id)
    SELECT id,'${home}','[{"player_id":"${pitcher}","order":1}]','${rival}','${pitcher}'
    FROM swl_live_games;
    INSERT INTO swl_game_events(game_id,actor_id,batting_team_id,inning,is_top,event_type,event_data,version)
    SELECT id,'${manager}','${away}',1,true,'HIT','{"batter_id":"${runner}"}',1 FROM swl_live_games;
    INSERT INTO swl_game_batting_turns(game_id,team_id,next_order)
    SELECT id,'${away}',2 FROM swl_live_games;
    INSERT INTO swl_v56_pitching_events SELECT id,1,'${pitcher}',0,0,0,1 FROM swl_live_games;
    INSERT INTO swl_private.v57_dp_undo_state(game_id,version,prior,snapshot_schema)
    SELECT id,v,to_jsonb(g),v FROM swl_live_games g CROSS JOIN generate_series(1,2) v
    WHERE game_pin IN ('SWL-378859','SWL-280507');
  `);
  const sportsState = async () => (await admin.query(`
    SELECT (SELECT jsonb_agg(g ORDER BY g.id) FROM swl_live_games g) AS games,
           (SELECT jsonb_agg(e ORDER BY e.game_id,e.version) FROM swl_game_events e) AS events,
           (SELECT jsonb_agg(u ORDER BY u.game_id,u.version) FROM swl_private.v57_dp_undo_state u) AS snapshots,
           (SELECT jsonb_agg(l ORDER BY l.game_id,l.team_id) FROM swl_game_lineups l) AS lineups,
           (SELECT jsonb_agg(t ORDER BY t.game_id,t.team_id) FROM swl_game_batting_turns t) AS turns,
           (SELECT jsonb_agg(p ORDER BY p.game_id,p.version,p.pitcher_id) FROM swl_v56_pitching_events p) AS pitches,
           (SELECT jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r)) FROM swl_v56_runner_identity r) AS runners,
           (SELECT jsonb_agg(to_jsonb(c) ORDER BY to_jsonb(c)) FROM swl_v56_pitcher_changes c) AS changes,
           (SELECT jsonb_agg(to_jsonb(d) ORDER BY to_jsonb(d)) FROM swl_v56_match_decisions d) AS decisions,
           (SELECT jsonb_agg(to_jsonb(d) ORDER BY to_jsonb(d)) FROM swl_v57_cancel_decisions d) AS cancellations,
           (SELECT jsonb_agg(to_jsonb(k) ORDER BY to_jsonb(k)) FROM swl_private.v57_knockout_audit k) AS knockout,
           (SELECT jsonb_agg(to_jsonb(p) ORDER BY to_jsonb(p)) FROM swl_private.v57_participation p) AS participation
  `)).rows;
  const schemaState = async () => (await admin.query(
    "SELECT to_regclass('swl_private.v57_cl_capture') AS capture"
  )).rows;
  const original = await sportsState();
  assert.match(migration, /COMMIT;\s*$/);
  await admin.query(migration.replace(/COMMIT;\s*$/, 'ROLLBACK;'));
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

  await admin.query(migration);
  const installed = await sportsState();
  const {games: installedGames, ...installedRelated} = installed[0];
  const {games: originalGames, ...originalRelated} = original[0];
  assert.deepEqual(installedRelated, originalRelated);
  assert.deepEqual(installedGames, originalGames.map(g => ({...g, swl_cl_capture_enabled:false})));
  console.log('7. Instalación exacta y conservación de partidos históricos: aprobado.');
  await admin.query(`
    INSERT INTO swl_live_games(id,game_pin,status,home_team_id,away_team_id,created_by,home_manager_id,away_manager_id)
    VALUES('${game}','SWL-990001','SCHEDULED','${home}','${away}','${manager}','${rival}','${manager}');
    INSERT INTO swl_game_lineups(game_id,team_id,lineup,submitted_by,pitcher_id) VALUES
    ('${game}','${away}',('[{"player_id":"${runner}","order":1},{"player_id":"${batter}","order":2}]'::jsonb ||
    (SELECT jsonb_agg(jsonb_build_object('player_id',id,'order',right(universal_id,1)::int) ORDER BY universal_id)
    FROM players WHERE universal_id BETWEEN 'SWL-9903' AND 'SWL-9909')),'${manager}',NULL),
    ('${game}','${home}','[{"player_id":"${pitcher}","order":1}]','${rival}','${pitcher}');
    UPDATE swl_live_games SET status='IN_PROGRESS' WHERE id='${game}';
  `);
  const scorer = await connect();
  await assume(scorer, 'authenticated', manager);
  await scorer.query('SELECT swl_v56_apply_hit($1,0,$2,1,NULL,NULL,NULL)', [game,runner]);
  await scorer.query('SELECT swl_v56_apply_hit($1,1,$2,1,3,NULL,NULL)', [game,batter]);
  const move = "SELECT swl_v57_passed_ball_with_cl($1,2,'RUNNER_MOVE',NULL,$2) AS result";
  assert.deepEqual((await scorer.query(move, [game, '{"source":3,"destination":0,"advance_cause":"PASSED_BALL"}'])).rows, [{result:{id:game,version:3}}]);
  await scorer.query('COMMIT');
  assert.equal((await admin.query('SELECT away_runs FROM swl_live_games WHERE id=$1',[game])).rows[0].away_runs,1);
  assert.deepEqual((await admin.query("SELECT facts FROM swl_private.v57_cl_capture WHERE game_id=$1",[game])).rows,[{facts:{3:'THIRD'}}]);
  console.log('8. Dos hits y bola pasada mediante RPC deportivas reales: aprobado.');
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
    ...([rival,fan,playerAccount,outsider].map(actor => ['authenticated',actor])),
  ]) {
    await assume(second, role, actor);
    await assert.rejects(second.query(review, parameters), {code: '42501'});
    await second.query('ROLLBACK');
  }
  assert.deepEqual(await sportsState(), beforeReview);
  console.log('4. Rechazo de edición para rival, pelotero, fanático, usuario ajeno y anónimo: aprobado.');

  const box = 'SELECT swl_v57_spectator_box_source($1) AS box';
  let reference;
  for (const actor of [manager,rival,fan,playerAccount,outsider]) {
    await assume(second, 'authenticated', actor);
    const {rows:[{box:payload}]} = await second.query(box, [game]);
    assert.equal(payload.game.version, 3);
    assert.equal(payload.game.away_runs, 1);
    assert.equal(payload.lineups.length, 2);
    assert.equal(payload.events[2].event_data.advance_cause, 'PASSED_BALL');
    const evidence = (await second.query("SELECT swl_v57_cl_box_evidence($1,3) AS evidence", [game])).rows[0].evidence;
    assert.deepEqual(evidence.find(item => item.version === 2).cl_errorless.destinations, JSON.parse(parameters[1]));
    assert.ok(payload.pitches.some(entry => entry.pitcher_id === pitcher));
    assert.ok(payload.players.every(entry => !Object.hasOwn(entry, 'phone_number')));
    assert.ok(payload.events.every(entry => !Object.hasOwn(entry, 'actor_id')));
    reference ??= payload;
    assert.deepEqual(payload, reference);
    await second.query('ROLLBACK');
  }
  await assume(second, 'anon', '');
  await assert.rejects(second.query(box, [game]), {code:'42501'});
  await second.query('ROLLBACK');
  console.log('5. Proyección de Box Score por rol y acceso anónimo: aprobado.');

  const errorBatter = (await admin.query("SELECT id FROM players WHERE universal_id='SWL-9903'")).rows[0].id;
  const scoreError = 'SELECT swl_v57_defensive_error_with_cl($1,3,$2,$3,$4)';
  const errorInput = {p_batter_id:errorBatter,p_batter_base:1,p_first_to:2,cl_evidence:{0:'OUT'}};
  await assume(second, 'authenticated', manager);
  await second.query(scoreError,[game,'ERROR',errorBatter,errorInput]);
  await second.query('COMMIT');
  assert.deepEqual((await admin.query(`
    SELECT g.version,g.away_runs,g.home_errors,c.facts,e.event_data->>'pitcher_id' AS pitcher
    FROM swl_live_games g JOIN swl_private.v57_cl_capture c ON c.game_id=g.id AND c.play_version=g.version
    JOIN swl_game_events e ON e.game_id=g.id AND e.version=g.version WHERE g.id=$1`,[game])).rows,
    [{version:'4',away_runs:1,home_errors:1,facts:{0:'OUT'},pitcher}]);
  const beforeSecondReview = await sportsState();
  await assume(second, 'authenticated', manager);
  const {rows:[{revision}]} = await second.query(
    'SELECT swl_v57_review_cl_evidence($1,4,4,1,$2) AS revision', [game,'{"0":"OUT","1":"FIRST"}']);
  assert.equal(revision, 2);
  await second.query('COMMIT');
  assert.deepEqual(await sportsState(), beforeSecondReview);
  console.log('6. Error defensivo, pitcher acreditado y revisión sin cambios deportivos: aprobado.');

  const wildPitch = "SELECT swl_v56_special_play($1,4,'RUNNER_MOVE',NULL,$2)";
  await assume(second, 'authenticated', manager);
  await second.query(wildPitch, [game,'{"source":2,"destination":3,"advance_cause":"WILD_PITCH"}']);
  await second.query('COMMIT');
  assert.deepEqual((await admin.query(`
    SELECT e.event_data->>'advance_cause' AS cause,
      EXISTS (SELECT FROM swl_private.v57_cl_capture c WHERE c.game_id=e.game_id AND c.play_version=e.version) AS evidence
    FROM swl_game_events e WHERE e.game_id=$1 AND e.version=5`, [game])).rows,
    [{cause:'WILD_PITCH',evidence:false}]);
  console.log('9. Lanzamiento descontrolado sin evidencia de bola pasada: aprobado.');
} finally {
  await Promise.all(clients.map(client => client.end()));
  if (running) await pg.stop();
  await rm(directory, {recursive: true, force: true});
}
