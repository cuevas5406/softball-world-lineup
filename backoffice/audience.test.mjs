import test from 'node:test';
import assert from 'node:assert/strict';
import {createAccess} from './access.mjs';
test('audience requires ready sponsor, propagates server denial and discards stale response',async()=>{
 let aal='aal1',sponsor=true,denied=false,calls=[],finish;
 const client={auth:{getSession:async()=>({data:{session:{}}}),mfa:{getAuthenticatorAssuranceLevel:async()=>({data:{currentLevel:aal}}),listFactors:async()=>({data:{totp:[]}})}},rpc:async(name,args)=>{
  if(name==='swl_pf_backoffice_capabilities')return {data:{sponsors:sponsor}};
  calls.push({name,args});
  if(denied)return {error:{code:'42501'}};
  if(args.p_view==='players')return new Promise(resolve=>{finish=resolve;});
  return {data:{allowed:true}};
 }};
 const a=createAccess(client);
 await assert.rejects(()=>a.audience());assert.equal(calls.length,0);
 aal='aal2';sponsor=false;await assert.rejects(()=>a.audience());assert.equal(calls.length,0);
 sponsor=true;denied=true;await assert.rejects(()=>a.audience());denied=false;
 assert.equal((await a.audience()).allowed,true);
 const pending=a.audience('players','test',50);while(!finish)await new Promise(r=>setImmediate(r));
 a.clear();finish({data:{rows:[],total:0}});await assert.rejects(pending);
 assert.deepEqual(calls.at(-1),{name:'swl_pf_backoffice_audience',args:{p_view:'players',p_search:'test',p_offset:50}});
});
