import assert from 'node:assert/strict';
import {generateKeyPairSync} from 'node:crypto';

const {privateKey} = generateKeyPairSync('rsa', {modulusLength: 2048});
const config = {
  SWL_NOTICE_WORKER_SECRET: 'simulated-secret',
  SUPABASE_SERVICE_ROLE_KEY: 'simulated-service-role',
  SUPABASE_URL: 'https://lab.example',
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
    if (claimed) return Response.json([]);
    claimed=true;
    return Response.json([{notice:'id-1',token:'device-1',title:'SWL'},
      {notice:'id-2',token:'device-2',title:'SWL'}]);
  }
  if (url.endsWith(':send')) {
    const {message}=JSON.parse(params.body);
    assert.equal(message.data.screen,'notifications');
    assert.equal(message.android.notification.tag,message.token==='device-1'?'id-1':'id-2');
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
assert.deepEqual(await (await invoke(config.SWL_NOTICE_WORKER_SECRET)).json(),{processed:2});
assert.deepEqual(actions.map(x=>x.p_state).sort(),['SENT','UNKNOWN']);
assert.deepEqual(await (await invoke(config.SWL_NOTICE_WORKER_SECRET)).json(),{processed:0});
console.log('OK: autenticación, firma JWT, payload FCM, ack y no reintento ante resultado incierto.');
