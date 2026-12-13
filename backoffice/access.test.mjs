import assert from 'node:assert/strict';
import {createAccess,revalidateCapabilities,validateCampaign} from './access.mjs';
let aal='aal1',allowed=true,session=true,hasFactor=true,challengeError=null,verifyError=null;const calls=[];
const client={auth:{getSession:async()=>({data:{session:session?{}:null}}),mfa:{getAuthenticatorAssuranceLevel:async()=>({data:{currentLevel:aal}}),listFactors:async()=>({data:{totp:hasFactor?[{id:'factor',status:'verified'}]:[]}}),challenge:async()=>({data:{id:'challenge'},error:challengeError}),verify:async()=>{if(verifyError)return {error:verifyError};aal='aal2';return{};}},signOut:async()=>{session=false;return{};}},rpc:async(name)=>{calls.push(name);return {data:name.endsWith('capabilities')?{sponsors:allowed,stadiums:false}:[]};}};
const a=createAccess(client);
assert.equal((await a.inspect()).stage,'mfa');assert.equal(calls.length,0);
await assert.rejects(()=>a.read('sponsors'));assert.equal(calls.length,0);
assert.equal((await a.verify('123456')).stage,'ready');
await a.read('sponsors');await assert.rejects(()=>a.read('stadiums'));
assert.ok(!calls.includes('swl_pf_backoffice_stadiums'));
allowed=false;await assert.rejects(()=>a.read('sponsors'));
await a.logout();assert.equal((await a.inspect()).stage,'login');
const campaign={name:'Prueba',image_url:'https://example.invalid/banner.png',whatsapp:'+1 809 555 0123',starts_at:'2026-12-10T00:00:00Z',ends_at:'2027-01-01T00:00:00Z',enabled:false};
assert.equal(validateCampaign(campaign).whatsapp,'18095550123');
assert.throws(()=>validateCampaign({...campaign,image_url:'http://example.invalid/a'}));
assert.throws(()=>validateCampaign({...campaign,whatsapp:''}));
assert.throws(()=>validateCampaign({...campaign,ends_at:campaign.starts_at}));
await assert.rejects(()=>a.saveCampaign(campaign));
session=true;allowed=true;let saved;
client.rpc=async(name,args)=>{if(name.endsWith('capabilities'))return {data:{sponsors:allowed,stadiums:false}};saved=args;return {data:{id:'campaign',revision:3}};};
assert.equal((await a.saveCampaign(campaign,{id:'campaign',revision:2})).revision,3);
assert.equal(saved.p_revision,2);assert.equal(saved.p_data.whatsapp,'18095550123');
allowed=false;saved=null;await assert.rejects(()=>a.saveCampaign(campaign));assert.equal(saved,null);
let stadiumAllowed=true;const stadiumCalls=[];
client.rpc=async(name,args)=>{stadiumCalls.push(name);if(name.endsWith('capabilities'))return {data:{sponsors:false,stadiums:stadiumAllowed}};if(name.endsWith('picture'))return {data:'iVBORw0KGgo='};return {data:null};};
assert.equal(await a.stadiumPicture('stadium'),'iVBORw0KGgo=');
await a.decideStadium('stadium',true);
const sourceStadium='10000000-0000-4000-8000-000000000081';
const targetStadium='10000000-0000-4000-8000-000000000082';
await a.mergeStadium(sourceStadium,targetStadium);
await assert.rejects(()=>a.mergeStadium(sourceStadium,sourceStadium));
stadiumAllowed=false;
await assert.rejects(()=>a.stadiumPicture('stadium'));
await assert.rejects(()=>a.decideStadium('stadium',false));
await assert.rejects(()=>a.mergeStadium(sourceStadium,targetStadium));
assert.equal(stadiumCalls.filter(n=>n.endsWith('stadium_merge')).length,1);
assert.equal(stadiumCalls.filter(n=>n.endsWith('picture')).length,1);
assert.equal(stadiumCalls.filter(n=>n.endsWith('decision')).length,1);
aal='aal1';hasFactor=false;
assert.equal((await a.inspect()).stage,'enroll');
await assert.rejects(()=>a.verify('123456'));
hasFactor=true;
assert.equal((await a.inspect()).stage,'mfa');
await assert.rejects(()=>a.verify('1'));
verifyError=Error('OTP incorrecto');
await assert.rejects(()=>a.verify('123456'));
assert.equal(aal,'aal1');
verifyError=Error('Desafío caducado');
await assert.rejects(()=>a.verify('123456'));
verifyError=null;
let finishChallenge;
let attempted=false;
client.auth.mfa.challenge=()=>new Promise(resolve=>{finishChallenge=resolve;});
client.auth.mfa.verify=async()=>{attempted=true;return {};};
const oldVerification=a.verify('123456');
a.clear();finishChallenge({data:{id:'challenge'}});
await assert.rejects(oldVerification);
assert.equal(attempted,false);
let finishRead;
aal='aal2';stadiumAllowed=true;
const rpc=client.rpc;
client.rpc=(name,args)=>name.endsWith('picture')
 ? new Promise(resolve=>{finishRead=resolve;}) : rpc(name,args);
const oldPicture=a.stadiumPicture('stadium');
while(!finishRead) await new Promise(resolve=>setImmediate(resolve));
await a.logout();finishRead({data:'iVBORw0KGgo='});
await assert.rejects(oldPicture);
console.log('PF19 portal access, campaign and stadium fixtures passed');

const previous = {sponsors: true, stadiums: false};
const capabilitiesClient = result => ({
  rpc: () => ({abortSignal: async () => result}),
});
assert.equal(await revalidateCapabilities(capabilitiesClient({data: previous}), previous), true);
assert.equal(await revalidateCapabilities(capabilitiesClient({
  data: {sponsors: false, stadiums: true},
}), previous), false);
assert.equal(await revalidateCapabilities(capabilitiesClient({error: Error('Sin sesión')}), previous), false);

let timedOutSignal;
let completeOldPermission;
const stalled = {rpc: () => ({
  abortSignal: signal => {
    timedOutSignal = signal;
    return new Promise(resolve => { completeOldPermission = resolve; });
  },
})};
assert.equal(await revalidateCapabilities(stalled, previous, 5), false);
assert.equal(timedOutSignal.aborted, true);
completeOldPermission({data: previous});

const archiveId = '10000000-0000-4000-8000-000000000001';
let archiveEnabled = true;
let archiveArgs = null;
session = true;
aal = 'aal2';
client.rpc = async (name, args) => {
  if (name === 'swl_pf_backoffice_capabilities') return {data: {archive: archiveEnabled}};
  if (name === 'swl_pf_backoffice_archive_read') return {data: {id: args.p_id, state: 'REQUESTED'}};
  archiveArgs = args;
  return {data: {state: 'ARCHIVED'}};
};
assert.equal((await a.archiveChallenge(archiveId)).state, 'REQUESTED');
assert.equal((await a.archiveChallenge(archiveId, {
  action: 'approve', revision: 1, confirmation: archiveId,
})).state, 'ARCHIVED');
assert.deepEqual(archiveArgs, {
  p_id: archiveId, p_revision: 1, p_action: 'approve', p_confirm: archiveId,
});
archiveEnabled = false;
await assert.rejects(() => a.archiveChallenge(archiveId), /Sin permiso/);
assert.equal(await revalidateCapabilities(capabilitiesClient({data: {archive: false}}),
  {archive: true}), false);

await assert.rejects(() => a.audit(), /Sin permiso/);
archiveEnabled = true;
let completeAudit;
client.rpc = name => name.endsWith('capabilities')
  ? Promise.resolve({data: {archive: true}})
  : new Promise(resolve => {completeAudit = resolve;});
const previousAudit = a.audit();
while (!completeAudit) await new Promise(resolve => setImmediate(resolve));
a.clear();
completeAudit({data: [{action: 'challenge_archive_request'}]});
await assert.rejects(previousAudit, /Consulta no confirmada/);
