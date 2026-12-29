const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
export function validSportsPhotoPath(id,path){
 if(typeof id!=='string'||!uuid.test(id)||typeof path!=='string')return false;
 const parts=path.split('/');
 return parts.length===3&&parts[0]==='sports'&&parts[1]===id&&parts[2].endsWith('.jpg')&&uuid.test(parts[2].slice(0,-4));
}
export async function resolveSportsPhoto(client,id){
 if(typeof id!=='string'||!uuid.test(id))return null;
 let timer;
 try{
  const resolve=async()=>{
   const start=await client.auth.getSession();
   const account=start?.data?.session?.user?.id;
   if(!account||start.error)return null;
   const response=await client.rpc('swl_v59_sports_photo_paths',{p_player_ids:[id]});
   if(response?.error||!Array.isArray(response?.data))return null;
   const row=response.data.find(x=>x?.player_id===id&&validSportsPhotoPath(id,x.object_path));
   if(!row)return null;
   const signed=await client.storage.from('swl-player-photos').createSignedUrl(row.object_path,300);
   const end=await client.auth.getSession();
   if(end?.error||end?.data?.session?.user?.id!==account||signed?.error)return null;
   const url=signed?.data?.signedUrl;
   return typeof url==='string'&&new URL(url).protocol==='https:'?url:null;
  };
  return await Promise.race([resolve(),new Promise(done=>{timer=setTimeout(()=>done(null),2500)})]);
 }catch{return null;}
 finally{clearTimeout(timer);}
}
