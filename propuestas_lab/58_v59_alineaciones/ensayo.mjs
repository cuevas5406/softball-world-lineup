import assert from 'node:assert/strict';
import {mkdtemp,readFile,rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {pathToFileURL} from 'node:url';

const {PGlite} = await import(pathToFileURL(process.argv[2]).href);
const directory = await mkdtemp(join(tmpdir(),'swl-lineups-'));
let db = await PGlite.create(directory);
const sql = (name) => readFile(new URL(name, import.meta.url), 'utf8');
const uuid = (number) => `00000000-0000-4000-8000-${String(number).padStart(12, '0')}`;
const team = uuid(66), otherTeam = uuid(67), manager = uuid(80), outsider = uuid(81);
const previous = uuid(90), current = uuid(91);
const players = Array.from({length: 14}, (_, index) => uuid(index + 1));

await db.exec(`
 CREATE ROLE anon;
 CREATE ROLE authenticated;
 CREATE SCHEMA auth;
 CREATE SCHEMA swl_private;
 CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS
 $$ SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
 CREATE TABLE public.teams(id uuid PRIMARY KEY);
 CREATE TABLE public.players(id uuid PRIMARY KEY, first_name text, last_name text);
 CREATE TABLE public.rosters(team_id uuid,player_id uuid,removed_at timestamptz);
 CREATE TABLE public.swl_live_games(id uuid PRIMARY KEY,status text);
 CREATE TABLE public.swl_game_lineups(game_id uuid,team_id uuid,lineup jsonb,
   pitcher_id uuid,pitcher_bats boolean,designated_hitter_id uuid,
   defensive_positions jsonb,updated_at timestamptz);
 CREATE TABLE public.test_team_managers(team_id uuid,user_id uuid);
 CREATE FUNCTION public.swl_can_manage_roster(uuid) RETURNS boolean LANGUAGE sql STABLE
   SECURITY DEFINER SET search_path='' AS
 $$ SELECT EXISTS(SELECT FROM public.test_team_managers WHERE team_id=$1 AND user_id=auth.uid()) $$;
`);
await db.query('INSERT INTO teams VALUES ($1),($2)', [team, otherTeam]);
await db.query('INSERT INTO test_team_managers VALUES ($1,$2),($3,$4)', [team, manager, otherTeam, outsider]);
for (const [i, id] of players.entries()) {
  await db.query("INSERT INTO players VALUES ($1,'Jugador',$2)", [id,String(i+1)]);
  await db.query('INSERT INTO rosters VALUES ($1,$2,NULL)', [team,id]);
}

const draft = {
  selected: players.slice(1),
  positions: Object.fromEntries(
    ['P','C','1B','2B','3B','SS','LF','CF','RF'].map((position,index) => [players[index],position])),
  pitcherBats: false, designatedId: players[9],
};
const battingPitcher = {...draft, selected: players.slice(0,13), pitcherBats: true, designatedId: null};
const lineup = draft.selected.map((player_id,i) => ({player_id,order:i+1}));
await db.query("INSERT INTO swl_live_games VALUES ($1,'OFFICIAL'),($2,'SCHEDULED')",[previous,current]);
await db.query(`INSERT INTO swl_game_lineups VALUES
 ($1,$2,$3,$4,false,$5,$6,now()),($7,$2,$3,$4,false,$5,$6,now())`,
 [previous,team,JSON.stringify(lineup),players[0],draft.designatedId,JSON.stringify(draft.positions),current]);
const sporting = async () => (await db.query(`SELECT
 (SELECT jsonb_agg(g ORDER BY id) FROM swl_live_games g) games,
 (SELECT jsonb_agg(l ORDER BY game_id) FROM swl_game_lineups l) lineups`)).rows[0];
const baseline = await sporting();
await db.exec(await sql('SWL-V59-Alineaciones-transaccion-LAB.sql'));
assert.deepEqual(await sporting(),baseline);
const signature = 'public.swl_v59_lineup_templates(uuid,uuid,text,integer,uuid,text,jsonb)';
assert.deepEqual((await db.query(`SELECT has_function_privilege('anon',$1,'EXECUTE') AS anon,
  has_function_privilege('authenticated',$1,'EXECUTE') AS authenticated`,[signature])).rows[0],
  {anon:false,authenticated:true});
assert.equal((await db.query(`SELECT prosecdef,proconfig FROM pg_proc
 WHERE oid=$1::regprocedure`,[signature])).rows[0].prosecdef, true);

await db.exec('SET ROLE authenticated');
await db.query("SELECT set_config('request.jwt.claim.sub',$1,false)",[manager]);
const call = async (operation='read', revision=null, id=null, name=null, data=null, target=team) =>
  (await db.query('SELECT swl_v59_lineup_templates($1,$2,$3,$4,$5,$6,$7) result',
    [target,current,operation,revision,id,name,data===null?null:JSON.stringify(data)])).rows[0].result;
await assert.rejects(db.query('SELECT * FROM swl_private.v59_lineup_templates'),{code:'42501'});
await assert.rejects(call('read',null,null,null,null,otherTeam),{code:'42501'});
await assert.rejects(call('create',0,null,'Ajena',draft,otherTeam),{code:'42501'});
const fresh = await call();
assert.deepEqual(fresh.templates,{});
assert.deepEqual(fresh.lastUsed.lineup,lineup);
assert.equal(fresh.lastUsed.pitcherId,players[0]);
let state = await call('create',0,null,'Domingo',draft);
const original = Object.keys(state.templates)[0];
assert.equal(state.templates[original].draft.selected.length,13);
assert.equal(state.templates[original].draft.designatedId,players[9]);
assert.equal(state.templates[original].draft.pitcherBats,false);
state = await call('create',1,null,'Titular',battingPitcher);
assert.equal(Object.keys(state.templates).length,2);
const second = Object.keys(state.templates).find((id) => id!==original);
assert.equal(state.templates[second].draft.pitcherBats,true);
await assert.rejects(call('default',1,original),{code:'40001'});
state = await call('default',2,original);
assert.equal(state.defaultId,original);
state = await call('duplicate',3,original,'Alternativa');
const copy = Object.keys(state.templates).find((id)=>id!==original && id!==second);
state = await call('update',4,copy,'Alternativa editada',battingPitcher);
assert.equal(state.templates[copy].draft.pitcherBats,true);
assert.deepEqual(state.templates[original].draft.selected,draft.selected);
await assert.rejects(call('update',5,original,'Repetida',
  {...draft,selected:[draft.selected[0],...draft.selected.slice(0,12)]}),/INVALID_TEMPLATE/);
await assert.rejects(call('update',5,original,'Posición duplicada',
  {...draft,positions:{...draft.positions,[players[9]]:'P'}}),/INVALID_TEMPLATE/);
await assert.rejects(call('update',5,original,'DH incorrecto',
  {...draft,designatedId:players[1]}),/INVALID_TEMPLATE/);
state = await call('delete',5,original);
assert.equal(state.defaultId,null);
assert.equal(Object.keys(state.templates).length,2);

await db.exec('RESET ROLE');
await db.query('UPDATE rosters SET removed_at=now() WHERE player_id=$1 AND team_id=$2',[players[1],team]);
await db.exec('SET ROLE authenticated');
assert.equal((await call()).templates[copy].draft.labels[players[1]],'Jugador 2');
await assert.rejects(call('update',6,copy,'Fuera del roster',draft),/TEMPLATE_ROSTER_CHANGED/);
await db.query("SELECT set_config('request.jwt.claim.sub',$1,false)",[outsider]);
await assert.rejects(call(),{code:'42501'});
assert.deepEqual((await call('read',null,null,null,null,otherTeam)).templates,{});
await db.query("SELECT set_config('request.jwt.claim.sub',$1,false)",[manager]);
assert.equal((await call()).revision,6);
const competing = await Promise.allSettled([
  call('default',6,copy),call('default',6,second),
]);
assert.equal(competing.filter((item) => item.status==='fulfilled').length,1);
assert.equal(competing.find((item) => item.status==='rejected').reason.code,'40001');
assert.equal((await call()).revision,7);
await db.exec('RESET ROLE');
assert.deepEqual(await sporting(),baseline);
await db.close();
db = await PGlite.create(directory);
await db.exec('SET ROLE authenticated');
await db.query("SELECT set_config('request.jwt.claim.sub',$1,false)",[manager]);
assert.equal((await call()).revision,7);
assert.equal((await call()).templates[copy].name,'Alternativa editada');
await db.exec('RESET ROLE');
await db.exec(await sql('SWL-V59-Alineaciones-reversion-LAB.sql'));
assert.equal((await db.query('SELECT to_regprocedure($1) AS rpc',[signature])).rows[0].rpc,null);
assert.equal((await db.query('SELECT count(*)::int FROM swl_private.v59_lineup_templates_archive')).rows[0].count,1);
assert.deepEqual(await sporting(),baseline);
console.log((await db.query('SHOW server_version')).rows[0]);
console.log('OK: instalación, ACL/RLS, CRUD, DH, 13 turnos, revisión obsoleta, roster, sesiones, aislamiento, preservación y reversión.');
await db.close();
await rm(directory,{recursive:true,force:true});
