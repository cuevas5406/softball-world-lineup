import assert from 'node:assert/strict';
import {generateKeyPairSync} from 'node:crypto';

const {privateKey} = generateKeyPairSync('rsa', {modulusLength: 2048});
const config = {
  SWL_NOTICE_WORKER_SECRET: 'simulated-secret',
  SUPABASE_SERVICE_ROLE_KEY: 'simulated-service-role',
  SUPABASE_URL: 'https://wgeziptdoabyicufnrfk.supabase.co',
  SWL_NOTICE_CUTOVER_UTC: '2026-12-04T00:00:00Z',
  SWL_FIREBASE_SERVICE_ACCOUNT_JSON: JSON.stringify({
    project_id: 'simulated', client_email: 'test@example.invalid',
    private_key: privateKey.export({format: 'pem', type: 'pkcs8'}),
  }),
};
let handle;
globalThis.Deno = {env: {get: (key) => config[key]}, serve: (callback) => {handle = callback;}};
const actions=[];
let claimed=false;
globalThis.fetch = async (url, params) => {
  if (url.endsWith('/swl_v59_notice_tick')) return Response.json(1);
  if (url.endsWith('/token')) {
    assert.equal(params.body.get('assertion').split('.').length,3);
    return Response.json({access_token:'simulated-bearer'});
  }
  if (url.endsWith('/swl_v59_notice_claim')) {
    assert.equal(JSON.parse(params.body).p_not_before,config.SWL_NOTICE_CUTOVER_UTC);
    if (claimed) return Response.json([]);
    claimed=true;
    return Response.json([{notice:'id-1',token:'device-1',session_id:'session-1',account:'account-1'},
      {notice:'id-2',token:'device-2',session_id:'session-2',account:'account-2'},
      {notice:'id-3',token:'device-3',session_id:'revoked',account:'account-3'}]);
  }
  if (url.endsWith('/swl_v59_notice_authorize')) return Response.json(JSON.parse(params.body).p_session !== 'revoked');
  if (url.endsWith(':send')) {
    const {message}=JSON.parse(params.body);
    assert.equal(message.data.screen,'notifications');
    assert.equal(message.data.account,message.token==='device-1'?'account-1':'account-2');
    assert.ok(!('notification' in message));
    assert.equal(message.android.ttl,'0s');
    assert.equal(message.data.session,message.token==='device-1'?'session-1':'session-2');
    assert.notEqual(message.token,'device-3');
    if (message.token==='device-1') return Response.json({name:'simulated-delivered'});
    throw Error('timeout after request');
  }
  if (url.endsWith('/swl_v59_notice_ack')) {
    actions.push(JSON.parse(params.body));
    return new Response(null,{status:204});
  }
  throw Error(url);
};
await import('./index.ts');
const invoke=(secret)=>handle(new Request('https://worker.example', {method:'POST',headers:{'x-swl-worker-secret':secret}}));
assert.equal((await invoke('incorrect')).status,403);
assert.deepEqual(await (await invoke(config.SWL_NOTICE_WORKER_SECRET)).json(),{processed:3});
assert.deepEqual(actions.map(x=>x.p_state).sort(),['REJECTED','SENT','UNKNOWN']);
assert.deepEqual(await (await invoke(config.SWL_NOTICE_WORKER_SECRET)).json(),{processed:0});
console.log('OK: autenticación, firma JWT, payload FCM, ack y no reintento ante resultado incierto.');
