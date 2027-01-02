export async function revalidateCapabilities(client, previous, timeoutMs = 5000) {
  const controller = new AbortController();
  let timer;
  try {
    const expired = new Promise(resolve => {
      timer = setTimeout(() => {
        resolve(null);
        controller.abort();
      }, timeoutMs);
    });
    const request = client.rpc('swl_pf_backoffice_capabilities')
      .abortSignal(controller.signal);
    const result = await Promise.race([request, expired]);
    return Boolean(result && !result.error &&
      ['sponsors', 'stadiums', 'archive'].every(scope => !previous[scope] || result.data?.[scope] === true));
  } catch {
    return false;
  } finally {
    clearTimeout(timer);
  }
}

function normalizeTotpQr(value) {
  if(typeof value!=='string' || value.length>200000) return null;
  const prefix=/^data:image\/svg\+xml(?:;utf-8|;charset=utf-8|;base64)?,/i;
  const header=value.match(prefix)?.[0];
  if(header?.toLowerCase().endsWith(';base64,')) {
    return /^[A-Za-z0-9+/]+={0,2}$/.test(value.slice(header.length)) ? value : null;
  }
  let svg=value.slice(header?.length??0).trim();
  if(svg.startsWith('%')) {
    try{svg=decodeURIComponent(svg);}catch{return null;}
  }
  if(!/^(?:<\?xml[^>]*\?>\s*)?<svg(?:\s|>)/i.test(svg)) return null;
  return 'data:image/svg+xml;charset=utf-8,'+encodeURIComponent(svg);
}

export function enrollmentSessionKey(session) {
  try {
    const token=session.access_token.split('.')[1].replace(/-/g,'+').replace(/_/g,'/');
    const claims=JSON.parse(atob(token));
    return typeof claims.session_id==='string' && claims.sub===session.user?.id
      ? claims.sub+':'+claims.session_id : null;
  } catch {return null;}
}

export function createAccess(client) {
  let generation=0;
  let capabilities=null;
  let factor=null;
  let enrollmentSession=null;
  const clear=()=>{generation++;capabilities=null;factor=null;enrollmentSession=null;};
  async function inspect() {
    clear(); const epoch=generation;
    const {data,error}=await client.auth.getSession();
    if(epoch!==generation) throw Error('Sesión modificada');
    if(error || !data?.session) return {stage:'login'};
    const level=await client.auth.mfa.getAuthenticatorAssuranceLevel();
    if(level.error || epoch!==generation) throw Error('Acceso no confirmado');
    if(level.data.currentLevel!=='aal2') {
      const list=await client.auth.mfa.listFactors();
      if(list.error || epoch!==generation) throw Error('MFA no confirmado');
      factor=list.data.totp.find(f=>f.status==='verified')?.id;
      const pending=(list.data.all??list.data.totp).some(f=>f.factor_type==='totp'&&f.status==='unverified');
      return {stage:factor?'mfa':pending?'pending':'enroll'};
    }
    const result=await client.rpc('swl_pf_backoffice_capabilities');
    if(result.error || epoch!==generation) throw Error('Permisos no confirmados');
    capabilities={sponsors:result.data?.sponsors===true,stadiums:result.data?.stadiums===true,
      archive:result.data?.archive===true};
    return {stage:Object.values(capabilities).some(Boolean)?'ready':'denied',capabilities:{...capabilities},sessionKey:enrollmentSessionKey(data.session)};
  }
  async function login(email,password) {
    clear(); const result=await client.auth.signInWithPassword({email,password});
    if(result.error) throw Error('No se confirmó el acceso');
    return inspect();
  }
  async function enroll() {
    const state=await inspect();
    const epoch=generation;
    if(state.stage!=='enroll') throw Error('Inscripción no disponible');
    const session=await client.auth.getSession();
    const key=enrollmentSessionKey(session.data?.session);
    if(!key || epoch!==generation) throw Error('Sesión no confirmada');
    enrollmentSession=key;
    const permission=await client.rpc('swl_pf_backoffice_totp_enrollment_allowed');
    if(epoch!==generation) throw Error('Sesión modificada');
    if(permission.error || typeof permission.data!=='boolean')
      return {stage:'enroll',message:'No se pudo comprobar la autorización de inscripción. Inténtalo de nuevo.'};
    if(!permission.data)
      return {stage:'enrollmentDenied',message:'Esta cuenta Oficial requiere autorización de inscripción del autenticador.'};
    const result=await client.auth.mfa.enroll({
      factorType:'totp',friendlyName:'SWL Oficial '+crypto.randomUUID(),
    });
    const after=await client.auth.getSession();
    if(epoch!==generation || enrollmentSession!==enrollmentSessionKey(after.data?.session))
      throw Error('Sesión modificada');
    const qr=normalizeTotpQr(result.data?.totp?.qr_code);
    const rawKey=result.data?.totp?.secret;
    const setupKey=typeof rawKey==='string' && /^[A-Z2-7]{16,128}$/i.test(rawKey) ? rawKey : null;
    if(result.error || epoch!==generation || typeof result.data?.id!=='string' ||
       (!qr && !setupKey))
      throw Error('Inscripción no confirmada');
    factor=result.data.id;
    return {stage:'enrolling',qr,setupKey};
  }
  function keepEnrollment(event,session) {
    return ['TOKEN_REFRESHED','SIGNED_IN','USER_UPDATED','MFA_CHALLENGE_VERIFIED'].includes(event) &&
      enrollmentSession!==null && enrollmentSession===enrollmentSessionKey(session);
  }
  async function verify(code) {
    if(!factor || !/^\d{6}$/.test(code)) throw Error('Código inválido');
    const epoch=generation;
    const factorId=factor;
    const challenge=await client.auth.mfa.challenge({factorId});
    if(challenge.error || epoch!==generation || !challenge.data?.id) throw Error('Desafío no confirmado');
    const result=await client.auth.mfa.verify({factorId,challengeId:challenge.data.id,code});
    if(result.error || epoch!==generation) throw Error('No se confirmó el código');
    return inspect();
  }
  async function audit() {
    const state=await inspect(),epoch=generation;
    if(state.stage!=='ready')throw Error('Sin permiso');
    const result=await client.rpc('swl_pf_backoffice_my_audit');
    if(result.error||epoch!==generation||!Array.isArray(result.data))throw Error('Consulta no confirmada');
    return result.data;
  }
  async function read(scope) {
    const state=await inspect(); const epoch=generation;
    if(state.stage!=='ready'||!capabilities?.[scope]||!['sponsors','stadiums'].includes(scope)) throw Error('Sin permiso');
    const result=await client.rpc(scope==='sponsors'?'swl_pf_backoffice_sponsors':'swl_pf_backoffice_stadium_catalog');
    if(result.error || epoch!==generation || !Array.isArray(result.data)) throw Error('Consulta no confirmada');
    return result.data;
  }
  async function editorial(action,kind,item=null,payload=null) {
    const state=await inspect(), epoch=generation;
    if(state.stage!=='ready'||!state.capabilities.sponsors) throw Error('Sin permiso');
    if(payload?.content?.zones?.length){
      const geo=await client.rpc('swl_pf_ad_placement',{p_placement:'capabilities'});
      if(geo.error||geo.data?.zones!==true||epoch!==generation)throw Error('Cobertura geográfica aún no disponible');
    }
    const args={p_action:action,p_kind:kind};
    if(item){args.p_id=item.id;args.p_revision=item.revision;}
    if(payload)args.p_payload=payload;
    const result=await client.rpc('swl_pf_editorial',args);
    if(result.error||epoch!==generation)throw Error('Acción editorial no confirmada');
    if(action==='list'&&!Array.isArray(result.data))throw Error('Listado inválido');
    if(action!=='list'&&!result.data?.id)throw Error('Registro no confirmado');
    return result.data;
  }
  async function audience(view='capabilities',search='',offset=0) {
    const state=await inspect(),epoch=generation;
    if(state.stage!=='ready'||!state.capabilities.sponsors)throw Error('Sin permiso');
    const result=await client.rpc('swl_pf_backoffice_audience',{p_view:view,p_search:search,p_offset:offset});
    if(result.error||epoch!==generation||!result.data||typeof result.data!=='object')throw Error('Consulta no disponible');
    return result.data;
  }
  async function commercialReport() {
    const state=await inspect(),epoch=generation;
    if(state.stage!=='ready'||!state.capabilities.sponsors)throw Error('Sin permiso');
    const placement=await client.rpc('swl_pf_ad_placement',{p_placement:'capabilities'});
    if(epoch!==generation)throw Error('Sesión modificada');
    if(placement.error||placement.data?.commercial!==true)return null;
    const result=await client.rpc('swl_pf_ad_commercial_report');
    if(epoch!==generation)throw Error('Sesión modificada');
    if(['PGRST202','42883'].includes(result.error?.code))return null;
    if(result.error||!Array.isArray(result.data))throw Error('Informe comercial no disponible');
    return result.data;
  }
  async function uploadAdImage(file){
    const state=await inspect(),epoch=generation;
    const types={'image/png':'png','image/jpeg':'jpg','image/webp':'webp'};
    if(state.stage!=='ready'||!state.capabilities.sponsors)throw Error('Sin permiso');
    if(!types[file.type]||file.size<1||file.size>2*1024*1024)throw Error('Imagen no admitida');
    const bucket=client.storage.from('swl-sponsor-banners');
    const path=crypto.randomUUID()+'.'+types[file.type];
    const result=await bucket.upload(path,file,{upsert:false,contentType:file.type});
    if(result.error||epoch!==generation)throw Error('Carga no confirmada');
    return bucket.getPublicUrl(path).data.publicUrl;
  }
  async function saveCampaign(data, existing=null) {
    const state=await inspect(); const epoch=generation;
    if(state.stage!=='ready'||!state.capabilities.sponsors) throw Error('Sin permiso');
    const payload=validateCampaign(data);
    const args={p_data:payload};
    if(existing!==null) {
      if(typeof existing.id!=='string'||!Number.isInteger(existing.revision)) throw Error('Revisión inválida');
      args.p_id=existing.id;args.p_revision=existing.revision;
    }
    const result=await client.rpc('swl_pf_backoffice_sponsors',args);
    if(result.error||epoch!==generation||!result.data?.id) throw Error('Guardado no confirmado; actualiza antes de reintentar');
    return result.data;
  }
  async function stadiumPicture(id) {
    const state=await inspect();const epoch=generation;
    if(state.stage!=='ready'||!state.capabilities.stadiums||typeof id!=='string') throw Error('Sin permiso');
    const result=await client.rpc('swl_pf_backoffice_stadium_picture',{p_stadium:id});
    if(result.error||epoch!==generation||typeof result.data!=='string'||result.data.length>327680||
       !result.data.startsWith('iVBORw0KGgo')||!/^[A-Za-z0-9+/]+={0,2}$/.test(result.data)) throw Error('Foto no verificada');
    return result.data;
  }
  async function editStadium(row, data) {
    const state=await inspect(),epoch=generation;
    if(state.stage!=='ready'||!state.capabilities.stadiums)throw Error('Sin permiso');
    const result=await client.rpc('swl_pf_backoffice_stadium_edit',{
      p_id:row.id,p_revision:row.revision,p_data:data,
    });
    if(epoch!==generation)throw Error('Sesión cambiada');
    if(result.error?.code==='23505')throw Error('Posible duplicado. Revisa los estadios y usa Unificar duplicado.');
    if(result.error?.code==='40001')throw Error('El estadio cambió. Abre de nuevo el registro.');
    if(result.error)throw Error('Edición no confirmada.');
  }
  async function mergeStadium(source,target) {
    const state=await inspect();
    const uuid=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;
    if(state.stage!=='ready'||!state.capabilities.stadiums||
      typeof source!=='string'||typeof target!=='string'||!uuid.test(source)||!uuid.test(target)||source===target) throw Error('Sin permiso');
    const result=await client.rpc('swl_pf_backoffice_stadium_merge',{p_source:source,p_target:target});
    if(result.error) throw Error('Unificación no confirmada');
  }
  async function decideStadium(id,approved) {
    const state=await inspect();const epoch=generation;
    if(state.stage!=='ready'||!state.capabilities.stadiums||typeof id!=='string'||typeof approved!=='boolean') throw Error('Sin permiso');
    const result=await client.rpc('swl_pf_backoffice_stadium_decision',{p_stadium:id,p_approved:approved});
    if(result.error||epoch!==generation) throw Error('Revisión no confirmada');
  }
  async function archiveChallenge(id, decision = null) {
    const state = await inspect();
    const epoch = generation;
    if (state.stage !== 'ready' || !state.capabilities.archive) throw Error('Sin permiso');
    if (!/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(id)) throw Error('Identificador inválido');
    const result = decision === null
      ? await client.rpc('swl_pf_backoffice_archive_read', {p_id: id})
      : await client.rpc('swl_pf_backoffice_archive_act', {
        p_id: id, p_revision: decision.revision, p_action: decision.action, p_confirm: decision.confirmation,
      });
    if (result.error || epoch !== generation) throw Error('Operación no confirmada');
    return result.data;
  }
  async function logout(){clear();const result=await client.auth.signOut();if(result.error)throw Error('Cierre no confirmado');}
  return {inspect,login,enroll,keepEnrollment,verify,audit,read,editorial,audience,commercialReport,uploadAdImage,saveCampaign,stadiumPicture,editStadium,decideStadium,mergeStadium,archiveChallenge,logout,clear};
}

export function validateCampaign(input) {
 const name=String(input.name??'').trim();
 const https=value=>{if(!value)return '';const url=new URL(value);if(url.protocol!=='https:'||url.username||url.password)throw Error('URL inválida');return url.href;};
 const image_url=https(input.image_url),website=https(input.website),contact_url=https(input.contact_url);
 const phone=value=>{const digits=String(value??'').replace(/[^0-9]/g,'');if(digits&&!/^[1-9][0-9]{7,14}$/.test(digits))throw Error('Teléfono inválido');return digits;};
 const whatsapp=phone(input.whatsapp),telephone=phone(input.phone);
 const start=new Date(input.starts_at),end=new Date(input.ends_at);
 if(!name||name.length>120||!image_url||(!website&&!contact_url&&!whatsapp&&!telephone)||!Number.isFinite(+start)||!(end>start)||typeof input.enabled!=='boolean')throw Error('Campaña inválida');
 return {name,image_url,website,contact_url,whatsapp,phone:telephone,starts_at:start.toISOString(),ends_at:end.toISOString(),enabled:input.enabled,team_id:input.team_id??null};
}
