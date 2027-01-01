import assert from 'node:assert/strict';
import {createAccess} from './access.mjs';

let permitted=false, verified=false, enrollments=0, pending=true, permissionUnavailable=false;
const session={user:{id:'u'},access_token:'fixture.'+btoa(JSON.stringify({sub:'u',session_id:'same'}))+'.fixture'};
const raw='<svg xmlns="http://www.w3.org/2000/svg" width="8" height="8"><rect fill="#000" width="8" height="8"/></svg>';
const client={
  auth:{getSession:async()=>({data:{session}}),mfa:{
    getAuthenticatorAssuranceLevel:async()=>({data:{currentLevel:verified?'aal2':'aal1'}}),
    listFactors:async()=>({data:{totp:pending?[{id:'abandoned',factor_type:'totp',status:'unverified'}]:[]}}),
    enroll:async args=>{
      enrollments++;
      assert.equal(args.factorType,'totp');
      assert.match(args.friendlyName,/^SWL Oficial [a-f0-9-]{36}$/);
      return {data:{id:'new',totp:{qr_code:'data:image/svg+xml;utf-8,'+raw}}};
    },
    challenge:async({factorId})=>{assert.equal(factorId,'new');return {data:{id:'challenge'}};},
    verify:async args=>{
      assert.equal(args.challengeId,'challenge');
      if(args.code!=='123456')return {error:true};
      verified=true;
      return {};
    },
  }},
  rpc:async name=>{
    if(name.endsWith('allowed')) return permissionUnavailable?{error:true}:{data:permitted};
    assert.equal(verified,true);
    return {data:{sponsors:true,stadiums:true,archive:false}};
  },
};
const access=createAccess(client);
assert.equal((await access.inspect()).stage,'pending');
await assert.rejects(()=>access.enroll(),/no disponible/);
pending=false;
assert.equal((await access.enroll()).stage,'enrollmentDenied');
permissionUnavailable=true;
assert.equal((await access.enroll()).stage,'enroll');
permissionUnavailable=false;
assert.equal(enrollments,0);
permitted=true;
const state=await access.enroll();
assert.equal(state.stage,'enrolling');
assert.equal(access.keepEnrollment('TOKEN_REFRESHED',session),true);
assert.equal(access.keepEnrollment('USER_UPDATED',session),true);
assert.equal(access.keepEnrollment('SIGNED_OUT',null),false);
assert.equal(access.keepEnrollment('SIGNED_IN',{...session,user:{id:'other'}}),false);
assert.equal(state.qr,'data:image/svg+xml;charset=utf-8,'+encodeURIComponent(raw));
assert.equal((await access.inspect()).stage,'enroll');
await access.enroll();
await assert.rejects(()=>access.verify('111111'),/código/);
assert.deepEqual(await access.verify('123456'),{stage:'ready',capabilities:{sponsors:true,stadiums:true,archive:false},sessionKey:'u:same'});
