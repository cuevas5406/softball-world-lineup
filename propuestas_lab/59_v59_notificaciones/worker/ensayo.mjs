import assert from 'node:assert/strict';
import {createHash, generateKeyPairSync} from 'node:crypto';

const {privateKey} = generateKeyPairSync('rsa', {modulusLength: 2048});
const config = {
  SWL_PUSH_DISPATCH_SECRET: 'simulated-secret',
  SUPABASE_SERVICE_ROLE_KEY: 'simulated-service-role',
  SUPABASE_URL: 'https://wgeziptdoabyicufnrfk.supabase.co',
  SWL_NOTICE_CUTOVER_UTC: new Date(Date.now()-60000).toISOString(),
  FCM_SERVICE_ACCOUNT_JSON: JSON.stringify({
    project_id: 'softball-world-lineup', client_email: 'test@example.invalid',
    private_key: privateKey.export({format: 'pem', type: 'pkcs8'}),
  }),
};
let handle;
globalThis.Deno = {env: {get: (key) => config[key]}, serve: (callback) => {handle = callback;}};
const uuid = (id) => '00000000-0000-4000-8000-' + String(id).padStart(12,'0');
const attempts = Array.from({length:3}, (_, i) => ({
  notice:uuid(i+1), token:'device-'+i, session_id:uuid(i+10), account:uuid(i+20),
}));
const actions=[];
const proofs=[];
let claimed=false;
let revoked=false;
let offline=false;
let ticks=0;
let wakeRedeemed=false;
const wakeToken=uuid(900);
const expires = Math.floor(Date.now()/1000)+90;
globalThis.fetch = async (url, params) => {
  if (url.endsWith('/swl_v59_notice_tick')) { ticks++; return Response.json(1); }
  if (url.endsWith('/swl_v59_notice_redeem_wake')) {
    const accepted=!wakeRedeemed && JSON.parse(params.body).p_wake===wakeToken;
    wakeRedeemed ||= accepted;
    return Response.json(accepted);
  }
  if (url.endsWith('/token')) {
    assert.equal(params.body.get('assertion').split('.').length,3);
    return Response.json({access_token:'simulated-bearer'});
  }
  if (url.endsWith('/swl_v59_notice_claim')) {
    assert.equal(JSON.parse(params.body).p_not_before,config.SWL_NOTICE_CUTOVER_UTC);
    if (claimed) return Response.json([]);
    claimed=true;
    return Response.json(attempts);
  }
  if (url.endsWith('/swl_v59_notice_window')) {
    if (offline) throw Error('database unavailable');
    const args = JSON.parse(params.body);
    const attempt = attempts.find(a=>a.notice===args.p_notice);
    assert.equal(args.p_account,attempt.account);
    assert.equal(args.p_session,attempt.session_id);
    assert.equal(args.p_device_hash,createHash('sha256').update(attempt.token).digest('hex'));
    return Response.json(attempt === attempts[2] || (args.p_receipt && revoked) ? null : expires);
  }
  if (url.endsWith(':send')) {
    assert.match(url,/\/v1\/projects\/softball-world-lineup\/messages:send$/);
    const {message}=JSON.parse(params.body);
    assert.equal(message.data.screen,'notifications');
    assert.ok(!('notification' in message));
    const ttl=parseInt(message.android.ttl,10);
    assert.ok(ttl > 0 && ttl <= 90);
    const attempt=attempts.find(a=>a.token===message.token);
    const [notice,account,session,,until]=message.data.receipt.split('.');
    assert.equal(notice,attempt.notice);
    assert.equal(account,attempt.account);
    assert.equal(session,attempt.session_id);
    assert.equal(Number(until),expires);
    assert.notEqual(attempt,attempts[2]);
    proofs.push(message.data.receipt);
    if (attempt===attempts[0]) return Response.json({name:'simulated-delivered'});
    throw Error('timeout after request');
  }
  if (url.endsWith('/swl_v59_notice_ack')) {
    actions.push(JSON.parse(params.body));
    return new Response(null,{status:204});
  }
  throw Error(url);
};
const metrics=[];
const originalInfo=console.info;
console.info=(line)=>{metrics.push(JSON.parse(line));};
await import('./index.ts');
const request=(headers,receipt=false)=>handle(new Request('https://worker.example'+(receipt?'?receipt=1':''),{method:'POST',headers}));
const invoke=(secret,receipt=false)=>request({Authorization:'Bearer '+secret},receipt);
assert.equal((await invoke('incorrect')).status,403);
assert.equal((await request({'x-swl-worker-secret':config.SWL_PUSH_DISPATCH_SECRET})).status,403);
assert.equal((await invoke(config.SWL_PUSH_DISPATCH_SECRET,true)).status,403);
const credentials=config.FCM_SERVICE_ACCOUNT_JSON;
config.FCM_SERVICE_ACCOUNT_JSON=credentials.replace('softball-world-lineup','wrong-project');
assert.equal((await invoke(config.SWL_PUSH_DISPATCH_SECRET)).status,503);
config.FCM_SERVICE_ACCOUNT_JSON=credentials;
assert.deepEqual(await (await invoke(config.SWL_PUSH_DISPATCH_SECRET)).json(),{processed:3});
assert.deepEqual(actions.map(x=>x.p_state).sort(),['REJECTED','SENT','UNKNOWN']);
assert.deepEqual(await (await invoke(config.SWL_PUSH_DISPATCH_SECRET)).json(),{processed:0});
const wake=(token,extra='')=>handle(new Request('https://worker.example?wake=1'+extra,
  {method:'POST',headers:{Authorization:'Bearer '+token}}));
const priorTicks=ticks;
assert.equal((await wake(wakeToken,'&receipt=1')).status,403);
assert.equal((await wake(uuid(901))).status,403);
assert.deepEqual(await (await wake(wakeToken)).json(),{processed:0});
assert.equal((await wake(wakeToken)).status,403);
assert.equal(ticks,priorTicks);
assert.equal(actions.length,3);
const dispatch=metrics.find(row=>row.completed && row.processed===3);
assert.ok(dispatch);
assert.equal(dispatch.event,'swl_dispatch_timing');
assert.equal(dispatch.phases.window.count,3);
assert.equal(dispatch.phases.fcm.count,2);
assert.equal(dispatch.phases.oauth.count,1);
assert.ok(dispatch.totalMs>=0);
assert.ok(!JSON.stringify(metrics).includes('device-'));
assert.ok(!JSON.stringify(metrics).includes('simulated-secret'));
assert.ok(!JSON.stringify(metrics).includes(attempts[0].account));
console.info=originalInfo;
for (const proof of proofs) assert.equal((await invoke(proof,true)).status,204);
assert.equal((await invoke(proofs[0])).status,403);
assert.equal((await invoke(proofs[0].replace(/^[^.]+/,uuid(3)),true)).status,403);
assert.equal((await invoke(proofs[0].replace(/\.\d{10}\./,'.1000000000.'),true)).status,403);
offline=true;
assert.equal((await invoke(proofs[0],true)).status,503);
offline=false;
revoked=true;
assert.equal((await invoke(proofs[0],true)).status,403);
console.log('OK: Bearer, Firebase HTTP v1, TTL, validación de recibo, revocación y no reintento.');
