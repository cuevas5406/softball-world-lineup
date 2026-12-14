import assert from 'node:assert/strict';
import {handleDocument, importKey} from './handler.mjs';
const actor='10000000-0000-4000-8000-000000000001';
const team='10000000-0000-4000-8000-000000000002';
const player='10000000-0000-4000-8000-000000000003';
const synthetic='SYN-9903';
const material=[...crypto.getRandomValues(new Uint8Array(32))].map(n=>n.toString(16).padStart(2,'0')).join('');
let captured, stored, deny=false, calls=0;
const key=()=>importKey(material);
const deps={key,getActor:async token=>token==='Bearer synthetic'?actor:null,
  rpc:async args=>{
    calls++;
    assert(!JSON.stringify(args).includes(synthetic));
    assert.equal(args.p_actor,actor);
    if(deny)return {error:{code:'42501',message:'PF_DOCUMENT_CONSENT'}};
    if(args.p_action==='capture'){captured=args.p_envelope;stored=captured;return {data:{registered:true}};}
    return {data:{number:stored,kind:'cedula'}};
  }};
const call=(body,authorization='Bearer synthetic', overrides={})=>handleDocument(new Request('https://example.invalid',{
  method:'POST',headers:{authorization},body:JSON.stringify(body),
}),{...deps,...overrides});
const context={p_team:team,p_player:player};
const capture={...context,p_action:'capture',p_kind:'cedula',p_number:synthetic};
const exportBody={...context,p_action:'export'};
assert.equal((await call(capture,'Bearer invalid')).status,401);
assert.equal(calls,0);
assert.equal((await call(capture)).status,200);
assert.match(captured,/^v1\./);
let exported=await call(exportBody);
assert.equal(exported.headers.get('cache-control'),'no-store');
assert.equal((await exported.json()).number,synthetic);
const firstEnvelope=captured;
assert.equal((await call(capture)).status,200);
assert.notEqual(captured,firstEnvelope);
const original=stored;
stored=stored.slice(0,8)+(stored[8]==='A'?'B':'A')+stored.slice(9);
assert.equal((await call(exportBody)).status,503);
stored=original;
assert.equal((await call({...exportBody,p_player:actor})).status,503);
assert.equal((await call(exportBody,'Bearer synthetic',{key:()=>importKey('0'.repeat(64))})).status,503);
deny=true;
assert.equal((await call(exportBody)).status,403);
console.log('PF99_EDGE_VERIFIED');
