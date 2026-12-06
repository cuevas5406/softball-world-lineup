import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {pathToFileURL} from 'node:url';
const native = process.env.SWL_ISOLATED_PG_URL;
let db;
let openConnection;
if (native) {
  const url = new URL(native);
  assert.equal(url.hostname, '127.0.0.1');
  assert.equal(url.pathname, '/swl_notice_isolated');
  const {default: pg} = await import(pathToFileURL(process.argv[2]).href);
  openConnection = async () => {
    const client = new pg.Client({connectionString: native});
    await client.connect();
    return client;
  };
  const client = await openConnection();
  db = {exec: sql => client.query(sql), query: (sql, params) => client.query(sql, params),
    close: () => client.end()};
} else {
  const {PGlite} = await import(pathToFileURL(process.argv[2]).href);
  db = await PGlite.create();
}
const artifact = (name) => readFile(new URL(name, import.meta.url), 'utf8');
const id = (n) => `00000000-0000-4000-8000-${String(n).padStart(12,'0')}`;
const [manager,rival,player,fan,outsider,home,away,game,challenge,athlete] =
  Array.from({length:10},(_,n)=>id(n+1));
await db.exec(`
 CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role BYPASSRLS;
 CREATE SCHEMA auth; CREATE SCHEMA swl_private;
 CREATE TABLE auth.users(id uuid PRIMARY KEY);
 CREATE TABLE auth.sessions(id uuid PRIMARY KEY,user_id uuid NOT NULL REFERENCES auth.users,not_after timestamptz);
 CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql STABLE AS
 $$ SELECT jsonb_build_object('session_id',nullif(current_setting('request.jwt.claim.session_id',true),'')) $$;
 CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS
 $$ SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
 CREATE TABLE teams(id uuid PRIMARY KEY);
 CREATE TABLE team_managers(team_id uuid,user_id uuid,status text,starts_at timestamptz,expires_at timestamptz);
 CREATE TABLE team_admins(team_id uuid,user_id uuid,status text,revoked_at timestamptz);
 CREATE TABLE rosters(team_id uuid,player_id uuid,removed_at timestamptz);
 CREATE TABLE swl_private.player_identity(account_id uuid,player_id uuid);
 CREATE FUNCTION swl_private.v59_fan_can_list(uuid) RETURNS boolean LANGUAGE sql AS $$ SELECT true $$;
 CREATE FUNCTION public.swl_can_manage_roster(uuid) RETURNS boolean LANGUAGE sql AS
 $$ SELECT EXISTS(SELECT FROM public.team_managers WHERE team_id=$1 AND user_id=auth.uid()) $$;
 CREATE TABLE swl_live_games(id uuid PRIMARY KEY,home_team_id uuid,away_team_id uuid,home_manager_id uuid,
   away_manager_id uuid,status text,swl_cancel_requested_by uuid);
 CREATE TABLE swl_game_lineups(game_id uuid,pitcher_id uuid,defensive_positions jsonb,lineup jsonb);
 CREATE TABLE swl_v56_challenges(id uuid PRIMARY KEY,home_team_id uuid,away_team_id uuid,
   game_id uuid,scheduled_at timestamptz,stadium text,status text);
  CREATE TABLE public.swl_push_outbox(recipient_user_id uuid,challenge_id uuid,event_type text,delivered_at timestamptz);
 CREATE TABLE swl_v57_cancel_decisions(game_id uuid,actor_id uuid,version bigint,action text);
`);
for(const account of [manager,rival,player,fan,outsider]) await db.query('INSERT INTO auth.users VALUES($1)',[account]);
const sessions = new Map([manager,rival,player,fan,outsider].map((account,index)=>[account,id(30+index)]));
const secondSession=id(45);
for (const [account,session] of sessions) await db.query('INSERT INTO auth.sessions VALUES($1,$2,NULL)',[session,account]);
await db.query('INSERT INTO auth.sessions VALUES($1,$2,NULL)',[secondSession,fan]);
await db.query('INSERT INTO teams VALUES($1),($2)',[home,away]);
await db.query("INSERT INTO team_managers VALUES($1,$2,'active',now(),null),($3,$4,'active',now(),null)",[home,manager,away,rival]);
await db.query("INSERT INTO team_admins VALUES($1,$2,'active',null)",[home,manager]);
await db.query('INSERT INTO rosters VALUES($1,$2,null)',[home,athlete]);
await db.query('INSERT INTO swl_private.player_identity VALUES($1,$2)',[player,athlete]);
await db.query("INSERT INTO swl_live_games VALUES($1,$2,$3,$4,$5,'SCHEDULED',NULL)",[game,home,away,manager,rival]);
await db.query("INSERT INTO swl_game_lineups VALUES($1,$2,'{}','[]')",[game,athlete]);
await db.exec(await artifact('SWL-V59-Notificaciones-transaccion-LAB.sql'));
await db.exec(await artifact('SWL-V59-Notificaciones-vigencia-propuesta-LAB.sql'));
await db.exec('BEGIN');
await db.query("UPDATE swl_live_games SET status='IN_PROGRESS' WHERE id=$1",[game]);
assert.equal((await db.query('SELECT status FROM swl_live_games WHERE id=$1',[game])).rows[0].status,'IN_PROGRESS');
await db.exec('ROLLBACK');
async function as(who, fn, role='authenticated', session=sessions.get(who)??'') {
  await db.exec(`SET ROLE ${role}`);
  await db.query("SELECT set_config('request.jwt.claim.sub',$1,false)",[who]);
  await db.query("SELECT set_config('request.jwt.claim.session_id',$1,false)",[session]);
  try {return await fn();} finally {await db.exec('RESET ROLE');}
}
const center = async (action='read',data={}) => (await db.query('SELECT swl_v59_notifications($1,$2) result',[action,JSON.stringify(data)])).rows[0].result;
const advance = async (action='read',rev=null) => (await db.query('SELECT swl_v59_advance($1,$2,$3) result',[game,action,rev])).rows[0].result;
const kinds = async (account) => (await as(account,center)).items.map(n=>n.kind).sort();
await assert.rejects(as(outsider,()=>advance()),{code:'42501'});
await assert.rejects(as(outsider,()=>db.query('SELECT * FROM swl_private.v59_notice_inbox')),{code:'42501'});
await assert.rejects(as(fan,()=>db.query('SELECT * FROM swl_v59_notice_claim()')),{code:'42501'});
await as(fan,()=>center('favorite',{kind:'team',target:home,enabled:true}));
await as(fan,()=>center('favorite',{kind:'player',target:athlete,enabled:true}));
await as(fan,()=>center('preferences',{push:true}));
const token='fictional_android_device_token_for_fixture';
await as(fan,()=>center('device',{token}));
await as(fan,()=>center('device',{token:token+'second'}),'authenticated',secondSession);
await as(player,()=>center('preferences',{push:true}));
await assert.rejects(as(player,()=>center('device',{token})),{code:'23505'});
assert.equal((await db.query('SELECT account FROM swl_private.v59_notice_devices WHERE token=$1',[token])).rows[0].account,fan);
const playerToken='fictional_player_token_for_fixture';
await as(player,()=>center('device',{token:playerToken}));
await db.query("INSERT INTO swl_v56_challenges VALUES($1,$2,$3,$4,now()+interval '2 days','Estadio','SENT')",[challenge,home,away,game]);
assert.deepEqual(await kinds(rival),['CHALLENGE']);
assert.deepEqual(await kinds(fan),[]);
await db.query("UPDATE swl_v56_challenges SET status='ACCEPTED' WHERE id=$1",[challenge]);
assert.deepEqual(await kinds(manager),['CHALLENGE','CONFIRMED']);
assert.deepEqual(await kinds(player),['CONFIRMED']);
await db.exec("UPDATE swl_game_lineups SET lineup=lineup; UPDATE swl_game_lineups SET lineup=lineup");
assert.deepEqual(await kinds(player),['CONFIRMED','LINEUP']);
const participation=(await as(player,center)).items.find(row=>row.kind==='LINEUP');
const authSend=async (notice,device,session)=>(await as('',()=>db.query(
  'SELECT swl_v59_notice_authorize($1,$2,$3) ok',[notice,device,session]),'service_role')).rows[0].ok;
await as('',()=>db.query('SELECT * FROM swl_v59_notice_claim()'),'service_role');
assert.equal(await authSend(participation.id,playerToken,sessions.get(player)),true);
await as('',()=>db.query("SELECT swl_v59_notice_ack($1,$2,'SENT')",[participation.id,playerToken]),'service_role');
const firstFan=(await as(fan,center)).items[0];
assert.equal(await authSend(firstFan.id,token,sessions.get(fan)),true);
await db.query("INSERT INTO public.swl_push_outbox VALUES($1,$2,'CHALLENGE_ACCEPTED',now())",[fan,challenge]);
assert.equal(await authSend(firstFan.id,token,sessions.get(fan)),false);
await db.query("DELETE FROM public.swl_push_outbox WHERE recipient_user_id=$1",[fan]);
await as(fan,()=>center('device',{token:token+'rotated'}));
assert.equal(await authSend(firstFan.id,token,sessions.get(fan)),false);
await assert.rejects(as(player,()=>center('device',{token})),{code:'23505'});
await assert.rejects(as(fan,()=>center('device',{token}),'authenticated',secondSession),{code:'23505'});
assert.equal(await authSend(firstFan.id,token+'second',secondSession),true);
await db.exec("UPDATE swl_game_lineups SET pitcher_id=NULL,defensive_positions='{}',lineup='[]'");
assert.equal(await authSend(participation.id,playerToken,sessions.get(player)),false);
assert.ok((await as(player,center)).items.find(row=>row.id===participation.id).invalidated_at);
await db.query('UPDATE swl_game_lineups SET pitcher_id=$1',[athlete]);
assert.equal((await as(player,center)).items.filter(row=>row.kind==='LINEUP').length,2);
const readded=(await as(player,center)).items.find(row=>row.kind==='LINEUP' && !row.invalidated_at);
await db.exec("UPDATE swl_game_lineups SET pitcher_id=NULL");
const pending=await as('',()=>db.query('SELECT * FROM swl_v59_notice_claim()'),'service_role');
assert.equal(pending.rows.some(row=>row.notice===readded.id),false);
await db.query('UPDATE swl_game_lineups SET pitcher_id=$1',[athlete]);
await db.query('DELETE FROM auth.sessions WHERE id=$1',[sessions.get(player)]);
await assert.rejects(as(player,()=>center('device',{token:playerToken})),{code:'42501'});
assert.equal(await authSend(participation.id,playerToken,sessions.get(player)),false);

assert.deepEqual(await kinds(fan),['CONFIRMED']);
assert.deepEqual(await kinds(outsider),[]);
assert.deepEqual((await db.query('SELECT minutes FROM swl_private.v59_notice_reminders ORDER BY minutes')).rows
  .map(row=>row.minutes),[15,60,1440]);
await assert.rejects(db.query("UPDATE swl_live_games SET status='IN_PROGRESS' WHERE id=$1",[game]),/SWL_EARLY_START_APPROVAL_REQUIRED/);
const request = await as(manager,()=>advance('request'));
assert.equal(request.pending,true);
await assert.rejects(as(manager,()=>advance('accept',request.revision)),{code:'40001'});
await as(rival,()=>advance('reject',request.revision));
assert.equal((await kinds(fan)).includes('ADVANCE_REJECTED'),false);
const again = await as(manager,()=>advance('request'));
await assert.rejects(as(rival,()=>advance('accept',request.revision)),{code:'40001'});
await as(rival,()=>advance('accept',again.revision));
await db.query("UPDATE swl_live_games SET status='IN_PROGRESS' WHERE id=$1",[game]);
await db.query("INSERT INTO swl_v57_cancel_decisions VALUES($1,$2,1,'CANCEL_REQUEST'),($1,$3,2,'CANCEL_REJECT')",[game,manager,rival]);
assert.equal((await kinds(fan)).includes('CANCEL_REQUEST'),false);
await db.query("UPDATE swl_live_games SET status='FINAL' WHERE id=$1",[game]);
await db.query("UPDATE swl_live_games SET status='OFFICIAL' WHERE id=$1",[game]);
assert.deepEqual(await kinds(fan),['ADVANCE_ACCEPTED','CHANGE','CONFIRMED','FINAL','OFFICIAL','START']);
const claims = await as('',()=>db.query('SELECT * FROM swl_v59_notice_claim()'),'service_role');
assert.equal(claims.rows.length,10);
assert.equal(new Set(claims.rows.map(row=>row.notice)).size,5);
assert.equal((await as('',()=>db.query('SELECT * FROM swl_v59_notice_claim()'),'service_role')).rows.length,0);
const first = (await as(fan,center)).items[0];
await as(outsider,()=>center('mark',{id:first.id}));
assert.equal((await as(fan,center)).unread,6);
assert.equal((await as(fan,()=>center('mark',{id:first.id}))).unread,5);
assert.equal((await as(fan,()=>center('read_all'))).unread,0);

await db.query("UPDATE swl_live_games SET status='SCHEDULED' WHERE id=$1",[game]);
await db.query("UPDATE swl_v56_challenges SET scheduled_at=now()+interval '20 minutes' WHERE id=$1",[challenge]);
await db.query("UPDATE swl_private.v59_notice_reminders SET due_at=now()-interval '1 minute' WHERE challenge=$1",[challenge]);
assert.equal((await as('',()=>db.query('SELECT swl_v59_notice_tick() count'),'service_role')).rows[0].count,1);
assert.equal((await as('',()=>db.query('SELECT swl_v59_notice_tick() count'),'service_role')).rows[0].count,0);
const reminder = (await as(fan,center)).items.find(row=>row.kind==='REMINDER');
const reminderDevice = token+'rotated';
const windowSql = `SELECT swl_v59_notice_window($1,$2,$3,
  encode(sha256(convert_to($4,'UTF8')),'hex'),$5)::text AS deadline`;
const args = [reminder.id,fan,sessions.get(fan),reminderDevice,true];
const windowFor = (parameters = args) => as('',async () =>
  (await db.query(windowSql,parameters)).rows[0].deadline,'service_role');
await assert.rejects(as(fan,()=>db.query(windowSql,args)),{code:'42501'});
assert.equal(await windowFor(),null); // Never validate an unclaimed push.
await as('',()=>db.query('SELECT * FROM swl_v59_notice_claim()'),'service_role');
const deadline = Number(await windowFor());
assert.ok(deadline > Date.now()/1000+550 && deadline <= Date.now()/1000+600);
assert.equal(await windowFor([reminder.id,fan,sessions.get(fan),token,true]),null);
assert.equal(await windowFor([reminder.id,fan,secondSession,reminderDevice,true]),null);
assert.equal(await windowFor([reminder.id,outsider,sessions.get(fan),reminderDevice,true]),null);
await as('',()=>db.query("SELECT swl_v59_notice_ack($1,$2,'SENT')",[reminder.id,reminderDevice]),'service_role');
assert.equal(Number(await windowFor()),deadline);
assert.equal(await windowFor([...args.slice(0,4),false]),null); // Already sent.
for (const change of [
  "UPDATE auth.sessions SET not_after=now()-interval '1 second'",
  "UPDATE swl_v56_challenges SET status='CANCELLED'",
  "UPDATE swl_live_games SET status='CANCELLED'",
  // The existing advance guard is tested above; use a fixture to isolate the receipt check of game status.
  "ALTER TABLE swl_live_games DISABLE TRIGGER swl_v59_notice_start_guard; UPDATE swl_live_games SET status='IN_PROGRESS'",
  "UPDATE swl_private.v59_notice_preferences SET push=false",
  "UPDATE swl_private.v59_notice_devices SET refreshed_at=now()-interval '31 days'",
  "UPDATE swl_private.v59_notice_inbox SET read_at=now() WHERE kind='REMINDER'",
]) {
  await db.exec('BEGIN');
  await db.exec(change);
  assert.equal(await windowFor(),null,change);
  await db.exec('ROLLBACK');
  assert.equal(Number(await windowFor()),deadline);
}
await db.query("UPDATE swl_v56_challenges SET scheduled_at=now()+interval '2 days' WHERE id=$1",[challenge]);
assert.equal(await windowFor(),null);
await db.exec('BEGIN');
await db.query("UPDATE swl_v56_challenges SET scheduled_at=now()+interval '45 seconds' WHERE id=$1",[challenge]);
const nearStart = (await db.query(`WITH notice AS (
  INSERT INTO swl_private.v59_notice_inbox (account,event_key,kind,title,body,game_id,challenge_id)
    SELECT $1,'fixture:reminder:'||extract(epoch FROM c.scheduled_at),'REMINDER','Ensayo','Ensayo',c.game_id,c.id
    FROM swl_v56_challenges c WHERE c.id=$2 RETURNING id
)
SELECT notice.id,floor(extract(epoch FROM c.scheduled_at))::text AS deadline
  FROM notice CROSS JOIN swl_v56_challenges c WHERE c.id=$2`,[fan,challenge])).rows[0];
await as('',()=>db.query('SELECT * FROM swl_v59_notice_claim()'),'service_role');
assert.equal(await windowFor([nearStart.id,...args.slice(1)]),nearStart.deadline);
await db.exec('ROLLBACK');
const later = await as('',()=>db.query('SELECT * FROM swl_v59_notice_claim()'),'service_role');
const obsolete = (await as(fan,center)).items.find(row=>row.kind==='REMINDER').id;
assert.equal(later.rows.some(row=>row.notice===obsolete),false);
await as(fan,()=>center('revoke_device',{token:token+'rotated'}));
await db.query("INSERT INTO swl_v57_cancel_decisions VALUES($1,$2,3,'CANCEL_ACCEPT')",[game,rival]);
await db.query("UPDATE swl_v56_challenges SET status='CANCELLED' WHERE id=$1",[challenge]);
assert.equal((await kinds(fan)).filter(kind=>kind==='CANCELLED').length,1);
await db.query("UPDATE swl_live_games SET status='CANCELLED' WHERE id=$1",[game]);
assert.equal((await db.query("SELECT count(*)::int n FROM swl_private.v59_notice_inbox WHERE game_id=$1 AND kind='LINEUP' AND invalidated_at IS NULL",[game])).rows[0].n,0);
if (openConnection) {
  const left = await openConnection();
  const right = await openConnection();
  async function identity(client, account, session) {
    await client.query('SET ROLE authenticated');
    await client.query("SELECT set_config('request.jwt.claim.sub',$1,false),set_config('request.jwt.claim.session_id',$2,false)",[account,session]);
  }
  async function server(client) {
    await client.query('RESET ROLE');
    await client.query('SET ROLE service_role');
  }
  const contested = 'fixture_concurrent_token_072';
  try {
    await as(rival,()=>center('preferences',{push:true}));
    await identity(left, fan, secondSession);
    await identity(right, rival, sessions.get(rival));
    const register = client => client.query("SELECT swl_v59_notifications('device',$1)",[JSON.stringify({token:contested})]);
    const registrations=await Promise.allSettled([register(left),register(right)]);
    const winner=registrations.findIndex(entry=>entry.status==='fulfilled');
    assert.ok(winner>=0);
    assert.equal(registrations.filter(entry=>entry.status==='fulfilled').length,1);
    assert.equal(registrations[1-winner].reason.code,'23505');
    const account=[fan,rival][winner];
    const session=[secondSession,sessions.get(rival)][winner];
    const fixture=async key => (await db.query(`INSERT INTO swl_private.v59_notice_inbox
      (account,event_key,kind,title,body) VALUES($1,$2,'CHALLENGE','Ensayo','Ensayo') RETURNING id`,[account,key])).rows[0].id;
    const notice=await fixture('concurrency:claim');
    await Promise.all([server(left),server(right)]);
    const batches=await Promise.all([left.query('SELECT * FROM swl_v59_notice_claim()'),right.query('SELECT * FROM swl_v59_notice_claim()')]);
    assert.equal(batches.flatMap(result=>result.rows).filter(row=>row.notice===notice&&row.token===contested).length,1);
    const authorize=client=>client.query('SELECT swl_v59_notice_authorize($1,$2,$3) ok',[notice,contested,session]);
    assert.equal((await authorize(left)).rows[0].ok,true);
    await db.query('DELETE FROM auth.sessions WHERE id=$1',[session]);
    assert.equal((await authorize(right)).rows[0].ok,false);
    console.log('SWL_V59_NOTICE_INDEPENDENT_CONNECTIONS_VERIFIED');
  } finally {
    await Promise.all([left.end(),right.end()]);
  }
}
await db.exec(await artifact('../62_pf_inicio/instalacion.sql'));
await db.query("UPDATE swl_live_games SET status='SCHEDULED' WHERE id=$1",[game]);
await db.query("UPDATE swl_v56_challenges SET status='ACCEPTED', scheduled_at=now()+interval '31 minutes' WHERE id=$1",[challenge]);
await assert.rejects(db.query("UPDATE swl_live_games SET status='IN_PROGRESS' WHERE id=$1",[game]),/SWL_EARLY_START_APPROVAL_REQUIRED/);
await db.query("UPDATE swl_v56_challenges SET scheduled_at=now()+interval '30 minutes' WHERE id=$1",[challenge]);
const fixtureReminder = await db.query(`INSERT INTO swl_private.v59_notice_inbox
  (account,event_key,kind,title,body,game_id,challenge_id)
  VALUES ($1,'fixture:pf21','REMINDER','Aviso','Ensayo',$2,$3) RETURNING id`,[fan,game,challenge]);
await db.query("UPDATE swl_live_games SET status='IN_PROGRESS' WHERE id=$1",[game]);
assert.ok((await db.query("SELECT invalidated_at FROM swl_private.v59_notice_inbox WHERE id=$1",[fixtureReminder.rows[0].id])).rows[0].invalidated_at);
if (openConnection) {
  const start = await openConnection();
  const tick = await openConnection();
  const startGame = client => client.query(
    "UPDATE swl_live_games SET status='IN_PROGRESS' WHERE id=$1",[game]);
  const runTick = async () => (await tick.query('SELECT swl_v59_notice_tick() count')).rows[0].count;
  const schedule = async () => {
    await db.query("UPDATE swl_live_games SET status='SCHEDULED' WHERE id=$1",[game]);
    await db.query("UPDATE swl_v56_challenges SET scheduled_at=clock_timestamp()+interval '15 minutes' WHERE id=$1",[challenge]);
    await db.query("UPDATE swl_private.v59_notice_reminders SET due_at=now()-interval '1 minute' WHERE challenge=$1",[challenge]);
  };
  const liveReminders = async () => (await db.query(
    "SELECT count(*)::int n FROM swl_private.v59_notice_inbox WHERE game_id=$1 AND kind='REMINDER' AND invalidated_at IS NULL",
    [game])).rows[0].n;
  try {
    await tick.query('SET ROLE service_role');
    await schedule();
    await start.query('BEGIN');
    await startGame(start);
    assert.equal(await runTick(),0);
    await start.query('COMMIT');
    assert.equal(await runTick(),0);
    assert.equal(await liveReminders(),0);

    await schedule();
    await start.query('BEGIN');
    await startGame(start);
    assert.equal(await runTick(),0);
    await start.query('ROLLBACK');
    assert.equal(await runTick(),1);
    assert.ok(await liveReminders()>0);
    await startGame(start);
    assert.equal(await liveReminders(),0);
    console.log('OK PF-21: conexiones independientes, inicio confirmado e inicio revertido');
  } finally {
    await Promise.all([start.end(),tick.end()]);
  }
}
await db.exec(await artifact('../62_pf_inicio/reversion.sql'));
await db.query("UPDATE swl_live_games SET status='SCHEDULED' WHERE id=$1",[game]);
await assert.rejects(db.query("UPDATE swl_live_games SET status='IN_PROGRESS' WHERE id=$1",[game]),/SWL_EARLY_START_APPROVAL_REQUIRED/);
console.log('OK PF-21: límite de 30 minutos, invalidación y reversión');
await db.exec(await artifact('SWL-V59-Notificaciones-vigencia-reversion-LAB.sql'));
assert.equal((await db.query("SELECT to_regprocedure('public.swl_v59_notice_window(uuid,uuid,uuid,text,boolean)') rpc")).rows[0].rpc,null);
assert.equal((await db.query("SELECT count(*)::int n FROM swl_private.v59_notice_delivery")).rows[0].n>0,true);
await db.exec(await artifact('SWL-V59-Notificaciones-reversion-LAB.sql'));
assert.equal((await db.query("SELECT to_regprocedure('public.swl_v59_notifications(text,jsonb)') rpc")).rows[0].rpc,null);
assert.equal((await db.query("SELECT count(*)::int n FROM swl_private.v59_notice_inbox")).rows[0].n>0,true);
console.log((await db.query('SHOW server_version')).rows[0]);
console.log('OK: autoridad, destinatarios, preferencias, adelantos, recordatorio reprogramado, deduplicación, lecturas y reversión.');
await db.close();
