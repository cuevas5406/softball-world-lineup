const encoder = new TextEncoder();
const decoder = new TextDecoder('utf-8', {fatal:true});
const uuid = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;
const kinds = new Set(['cedula','pasaporte','otro']);
const response = (status, body) => Response.json(body, {
  status, headers:{'cache-control':'no-store','x-content-type-options':'nosniff'},
});
const b64 = bytes => btoa(String.fromCharCode(...bytes)).replaceAll('+','-').replaceAll('/','_').replace(/=+$/,'');
const bytes = string => Uint8Array.from(atob(string.replaceAll('-','+').replaceAll('_','/')),c=>c.charCodeAt(0));
const context = (actor,team,player,kind) => encoder.encode(JSON.stringify(
  team ? ['swl-document-v1',team,player,kind] : ['swl-document-v1',actor,kind]));

export async function importKey(key) {
  if (!/^[a-f0-9]{64}$/.test(key ?? '')) throw Error('PF_DOCUMENT_STORAGE_UNAVAILABLE');
  return crypto.subtle.importKey('raw',Uint8Array.from(key.match(/../g),x=>Number.parseInt(x,16)),
    'AES-GCM',false,['encrypt','decrypt']);
}

export async function handleDocument(request,{getActor,rpc,key}) {
  if(request.method!=='POST')return response(405,{message:'PF_DOCUMENT_INVALID'});
  try {
    const auth = request.headers.get('authorization');
    if(!/^Bearer [^\s,]+$/.test(auth??''))return response(401,{message:'PF_DOCUMENT_ACCESS'});
    const actor = (await getActor(auth))?.toLowerCase();
    if(!uuid.test(actor??''))return response(401,{message:'PF_DOCUMENT_ACCESS'});
    const raw = await request.text();
    if(raw.length>4096)return response(400,{message:'PF_DOCUMENT_INVALID'});
    const body=JSON.parse(raw);
    if(!body||typeof body!=='object'||Array.isArray(body))return response(400,{message:'PF_DOCUMENT_INVALID'});
    const action=body.p_action;
    const team=typeof body.p_team==='string'?body.p_team.toLowerCase():null;
    const player=typeof body.p_player==='string'?body.p_player.toLowerCase():null;
    const write=action==='save'||action==='capture';
    const args={p_actor:actor,p_action:action};
    const validScope=team!==null||player!==null
      ? uuid.test(team??'')&&uuid.test(player??'')&&['capture','export'].includes(action)
      : body.p_team==null&&body.p_player==null&&['save','status','remove'].includes(action);
    if(!validScope)return response(400,{message:'PF_DOCUMENT_INVALID'});
    if(team){args.p_team=team;args.p_player=player;}
    if(write){
      const kind=body.p_kind;
      const number=typeof body.p_number==='string'?body.p_number.trim():'';
      if(!kinds.has(kind)||!/^[\p{L}\p{N}][\p{L}\p{N} -]{2,39}$/u.test(number))
        return response(400,{message:'PF_DOCUMENT_INVALID'});
      const iv=crypto.getRandomValues(new Uint8Array(12));
      const encrypted=new Uint8Array(await crypto.subtle.encrypt({
        name:'AES-GCM',iv,additionalData:context(actor,team,player,kind),
      },await key(),encoder.encode(number)));
      args.p_kind=kind;
      args.p_envelope='v1.'+b64(Uint8Array.from([...iv,...encrypted]));
    }
    // Verify key availability before requesting an audit-bearing export.
    const decryptKey=action==='export'?await key():null;
    const result=await rpc(args);
    if(result.error){
      const known=new Set(['PF_DOCUMENT_ACCESS','PF_DOCUMENT_CONSENT','PF_DOCUMENT_INVALID','PF_DOCUMENT_RETENTION_PENDING']);
      const message=known.has(result.error.message)?result.error.message:'PF_DOCUMENT_STORAGE_UNAVAILABLE';
      const status=result.error.code==='42501'?403:result.error.code==='22023'?400:result.error.code==='55000'?409:503;
      return response(status,{code:result.error.code,message});
    }
    if(action==='export'){
      const {number,kind}=result.data??{};
      if(!kinds.has(kind)||!/^v1\.[A-Za-z0-9_-]{42,252}$/.test(number??''))throw Error();
      const data=bytes(number.slice(3));
      const clear=await crypto.subtle.decrypt({
        name:'AES-GCM',iv:data.slice(0,12),additionalData:context(actor,team,player,kind),
      },decryptKey,data.slice(12));
      return response(200,{kind,number:decoder.decode(clear)});
    }
    return response(200,{registered:result.data?.registered===true,
      ...(kinds.has(result.data?.kind)?{kind:result.data.kind}:{})});
  } catch {
    // No request, token, key, document, or upstream error is logged or echoed.
    return response(503,{message:'PF_DOCUMENT_STORAGE_UNAVAILABLE'});
  }
}
