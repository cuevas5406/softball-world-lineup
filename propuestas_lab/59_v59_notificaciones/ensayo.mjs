import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {pathToFileURL} from 'node:url';
const {PGlite} = await import(pathToFileURL(process.argv[2]).href);
const db = await PGlite.create();
const artifact = (name) => readFile(new URL(name, import.meta.url), 'utf8');
const id = (n) => `00000000-0000-4000-8000-${String(n).padStart(12,'0')}`;
const [manager,rival,player,fan,outsider,home,away,game,challenge,athlete] =
  Array.from({length:10},(_,n)=>id(n+1));
await db.exec(`
 CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role BYPASSRLS;
 CREATE SCHEMA auth; CREATE SCHEMA swl_private;
 CREATE TABLE auth.users(id uuid PRIMARY KEY);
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
 CREATE TABLE swl_v57_cancel_decisions(game_id uuid,actor_id uuid,version bigint,action text);
`);
for(const account of [manager,rival,player,fan,outsider]) await db.query('INSERT INTO auth.users VALUES($1)',[account]);
await db.query('INSERT INTO teams VALUES($1),($2)',[home,away]);
await db.query("INSERT INTO team_managers VALUES($1,$2,'active',now(),null),($3,$4,'active',now(),null)",[home,manager,away,rival]);
await db.query("INSERT INTO team_admins VALUES($1,$2,'active',null)",[home,manager]);
await db.query('INSERT INTO rosters VALUES($1,$2,null)',[home,athlete]);
await db.query('INSERT INTO swl_private.player_identity VALUES($1,$2)',[player,athlete]);
await db.query("INSERT INTO swl_live_games VALUES($1,$2,$3,$4,$5,'SCHEDULED',NULL)",[game,home,away,manager,rival]);
await db.query("INSERT INTO swl_game_lineups VALUES($1,$2,'{}','[]')",[game,athlete]);
await db.exec(await artifact('SWL-V59-Notificaciones-transaccion-LAB.sql'));
async function as(who, fn, role='authenticated') {
  await db.exec(`SET ROLE ${role}`);
  await db.query("SELECT set_config('request.jwt.claim.sub',$1,false)",[who]);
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
await as(fan,()=>center('device',{token:token+'second'}));
await db.query("INSERT INTO swl_v56_challenges VALUES($1,$2,$3,$4,now()+interval '2 days','Estadio','SENT')",[challenge,home,away,game]);
assert.deepEqual(await kinds(rival),['CHALLENGE']);
assert.deepEqual(await kinds(fan),[]);
await db.query("UPDATE swl_v56_challenges SET status='ACCEPTED' WHERE id=$1",[challenge]);
assert.deepEqual(await kinds(manager),['CHALLENGE','CONFIRMED']);
assert.deepEqual(await kinds(player),['CONFIRMED']);
await db.exec("UPDATE swl_game_lineups SET lineup=lineup; UPDATE swl_game_lineups SET lineup=lineup");
assert.deepEqual(await kinds(player),['CONFIRMED','LINEUP']);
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
assert.equal(claims.rows.length,12);
assert.equal(new Set(claims.rows.map(row=>row.notice)).size,6);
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
await db.query("UPDATE swl_v56_challenges SET scheduled_at=now()+interval '2 days' WHERE id=$1",[challenge]);
const later = await as('',()=>db.query('SELECT * FROM swl_v59_notice_claim()'),'service_role');
const obsolete = (await as(fan,center)).items.find(row=>row.kind==='REMINDER').id;
assert.equal(later.rows.some(row=>row.notice===obsolete),false);
await as(fan,()=>center('revoke_device',{token}));
await db.query("INSERT INTO swl_v57_cancel_decisions VALUES($1,$2,3,'CANCEL_ACCEPT')",[game,rival]);
await db.query("UPDATE swl_v56_challenges SET status='CANCELLED' WHERE id=$1",[challenge]);
assert.equal((await kinds(fan)).filter(kind=>kind==='CANCELLED').length,1);
await db.exec(await artifact('SWL-V59-Notificaciones-reversion-LAB.sql'));
assert.equal((await db.query("SELECT to_regprocedure('public.swl_v59_notifications(text,jsonb)') rpc")).rows[0].rpc,null);
assert.equal((await db.query("SELECT count(*)::int n FROM swl_private.v59_notice_inbox")).rows[0].n>0,true);
console.log((await db.query('SHOW server_version')).rows[0]);
console.log('OK: autoridad, destinatarios, preferencias, adelantos, recordatorio reprogramado, deduplicación, lecturas y reversión.');
await db.close();
