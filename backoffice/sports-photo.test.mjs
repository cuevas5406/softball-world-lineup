import test from 'node:test';
import assert from 'node:assert/strict';
import {validSportsPhotoPath,resolveSportsPhoto} from './sports-photo.mjs';
const id='12345678-abcd-4321-9876-123456789abc',other='22345678-abcd-4321-9876-123456789abc';
const path='sports/'+id+'/00000000-0000-4000-8000-000000000001.jpg';
const url='https://fixture.invalid/signed';
function fixture({rows=[{player_id:id,object_path:path}],error=null,session=true,changed=false,signError=null,signedUrl=url}={}){
 const calls=[];let sessionCalls=0;
 return {calls,client:{auth:{getSession:async()=>({data:{session:session?{user:{id:changed&&++sessionCalls>1?'changed':'account'}}:null}})},
 rpc:async(name,params)=>{calls.push([name,params]);return {data:rows,error}},
 storage:{from:bucket=>({createSignedUrl:async(p,ttl)=>{calls.push([bucket,p,ttl]);return {data:{signedUrl},error:signError};}})}}};
}
test('exact UUID sports path, not private path or another identity',()=>{
 assert.equal(validSportsPhotoPath(id,path),true);
 for(const p of ['private/'+id+'.jpg',path.replace(id,other),path.replace('.jpg','.png'),path.replace('00000000','--------'),path+'/extra'])assert.equal(validSportsPhotoPath(id,p),false);
});
test('sign only exact approved row and 300 second expiry',async()=>{
 const {client,calls}=fixture();
 assert.equal(await resolveSportsPhoto(client,id),url);
 assert.deepEqual(calls,[['swl_v59_sports_photo_paths',{p_player_ids:[id]}],['swl-player-photos',path,300]]);
});
test('reject foreign ID, invalid object and missing authorization',async()=>{
 for(const rows of [[],[{player_id:other,object_path:path}],[{player_id:id,object_path:'private.jpg'}]]){
  const {client,calls}=fixture({rows});assert.equal(await resolveSportsPhoto(client,id),null);assert.equal(calls.length,1);
 }
 const {client,calls}=fixture({error:'denied'});assert.equal(await resolveSportsPhoto(client,id),null);assert.equal(calls.length,1);
});
test('no session, stale session, invalid URL and signing failure',async()=>{
 for(const options of [{session:false},{changed:true},{signError:'denied'},{signedUrl:'javascript:alert(1)'}]){
  const {client}=fixture(options);assert.equal(await resolveSportsPhoto(client,id),null);
 }
 assert.equal(await resolveSportsPhoto({},'not-a-uuid'),null);
 assert.equal(await resolveSportsPhoto({},id),null);
});
