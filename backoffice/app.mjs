import {campaignInput,venueInput} from './campaign-form.mjs';
import {createAccess} from './access.mjs';
const el=id=>document.getElementById(id);
const client=globalThis.swlBackofficeClient;
if(client) {
 const access=createAccess(client); let version=0; let editing=null; let activePermissions=null;
 const labels={login:'Inicia sesión.',mfa:'Verifica tu autenticador.',enroll:'Se requiere un factor TOTP inscrito por el administrador.',ready:'Acceso autorizado.',denied:'Sin permisos administrativos.'};
 function hide(){activePermissions=null;el('mfa').reset();for(const id of ['login','mfa','logout','modules','sponsors','stadiums','newCampaign','campaign'])el(id).hidden=true;editing=null;el('campaign').reset();el('results').replaceChildren();}
 function show(state){hide();activePermissions=state.stage==='ready'?state.capabilities:null;el('status').textContent=state.message??labels[state.stage];el('login').hidden=state.stage!=='login';el('mfa').hidden=state.stage!=='mfa';el('logout').hidden=state.stage==='login';el('modules').hidden=state.stage!=='ready';for(const scope of ['sponsors','stadiums'])el(scope).hidden=state.capabilities?.[scope]!==true;}
 async function run(work){const stamp=++version;hide();try{const state=await work();if(stamp===version)show(state);}catch{if(stamp===version){hide();el('logout').hidden=false;el('status').textContent='Acceso no confirmado. Cierra sesión y vuelve a entrar.';}}}
 el('login').onsubmit=e=>{e.preventDefault();const data=new FormData(e.target);e.target.reset();void run(()=>access.login(data.get('email'),data.get('password')));};
 el('mfa').onsubmit=e=>{e.preventDefault();const code=new FormData(e.target).get('code');e.target.reset();void run(async()=>{
  try{return await access.verify(code);}catch{
   const state=await access.inspect();
   return state.stage==='mfa'?{...state,message:'Código no confirmado. Inténtalo de nuevo.'}:state;
  }
 });};
 el('logout').onclick=()=>void run(async()=>{await access.logout();return {stage:'login'};});
 function openCampaign(row=null){
  editing=row;const form=el('campaign');form.reset();el('campaignTitle').textContent=row?'Editar campaña':'Nueva campaña';
  for(const key of ['name','image_url','whatsapp','phone','website','contact_url'])form.elements[key].value=row?.[key]??'';
  for(const key of ['starts_at','ends_at'])form.elements[key].value=venueInput(row?.[key]);
  form.elements.enabled.checked=row?.enabled===true;form.hidden=false;
 }
 async function reviewStadium(row,li){
  const stamp=++version;el('results').replaceChildren(li);
  li.replaceChildren(document.createTextNode(String(row.name??'Estadio')+' · '+String(row.municipality??'')+' · '+String(row.address??'')));
  let canApprove=row.has_photo!==true;
  const approve=document.createElement('button');approve.textContent='Aprobar estadio';approve.disabled=!canApprove;
  if(row.has_photo===true){
   try{const photo=await access.stadiumPicture(row.id);if(stamp!==version)return;
    const img=document.createElement('img');img.alt='Fotografía del estadio';img.style.maxWidth='100%';
    img.onload=()=>{if(stamp===version){canApprove=true;approve.disabled=false;}};
    img.onerror=()=>{if(stamp===version){canApprove=false;approve.disabled=true;li.append(' · Foto no verificada');}};
    img.src='data:image/png;base64,'+photo;li.append(img);
   }catch{if(stamp!==version)return;li.append(' · Foto no verificada');}
  }
  if(stamp!==version)return;
  const keep=document.createElement('button');keep.textContent='Mantener privado';
  async function decision(value){
   if(stamp!==version||(value&&!canApprove))return;
   if(!globalThis.confirm(value?'¿Aprobar este estadio?':'¿Mantener este estadio privado?'))return;
   const operation=++version;hide();
   try{await access.decideStadium(row.id,value);if(operation!==version)return;
    const state=await access.inspect();if(operation!==version)return;show(state);el('status').textContent='Revisión confirmada.';await load('stadiums');
   }catch{if(operation===version){hide();el('logout').hidden=false;el('status').textContent='Revisión no confirmada. Vuelve a consultar antes de reintentar.';}}
  }
  approve.onclick=()=>void decision(true);keep.onclick=()=>void decision(false);li.append(approve,keep);
 }
 async function load(scope){
  const stamp=++version;editing=null;el('campaign').reset();el('campaign').hidden=true;el('newCampaign').hidden=true;el('results').replaceChildren();
  try{
   const rows=await access.read(scope);if(stamp!==version)return;
   el('newCampaign').hidden=scope!=='sponsors';
   for(const row of rows){const li=document.createElement('li');li.textContent=String(row.name??'Sin nombre');
    if(scope==='sponsors'){const edit=document.createElement('button');edit.textContent='Editar';edit.onclick=()=>openCampaign(row);li.append(' · ',row.enabled?'Activada':'Desactivada',' ',edit);}
    if(scope==='stadiums'){const review=document.createElement('button');review.textContent='Revisar';review.onclick=()=>void reviewStadium(row,li);li.append(' · ',row.approved?'Aprobado':'Privado',' ',review);}
    el('results').append(li);
   }
  }catch{if(stamp===version){hide();el('logout').hidden=false;el('status').textContent='Consulta no autorizada o no disponible.';}}
 }
 for(const scope of ['sponsors','stadiums'])el(scope).onclick=()=>void load(scope);
 el('newCampaign').onclick=()=>openCampaign();
 el('cancelCampaign').onclick=()=>{editing=null;el('campaign').reset();el('campaign').hidden=true;};
 el('campaign').onsubmit=async e=>{
  e.preventDefault();const form=e.target;const stamp=++version;const row=editing;
  const fields=Object.fromEntries(new FormData(form));fields.enabled=form.elements.enabled.checked;
  hide();try{const data=campaignInput(fields,row);await access.saveCampaign(data,row);
   if(stamp!==version)return;const state=await access.inspect();if(stamp!==version)return;show(state);el('status').textContent='Guardado confirmado.';await load('sponsors');
  }catch{if(stamp===version){hide();el('logout').hidden=false;el('status').textContent='Guardado no confirmado. Actualiza las campañas antes de reintentar.';const state=await access.inspect().catch(()=>null);if(stamp===version&&state?.stage==='ready'){show(state);el('status').textContent='Guardado no confirmado. Consulta las campañas antes de reintentar.';}}}
 };
 client.auth.onAuthStateChange(event=>{if(['SIGNED_IN','SIGNED_OUT','USER_UPDATED','TOKEN_REFRESHED','MFA_CHALLENGE_VERIFIED'].includes(event)){access.clear();version++;hide();setTimeout(()=>void run(()=>access.inspect()),0);}});

 // A role can be revoked without a browser auth event. Recheck while privileged
 // content is visible and discard responses from an earlier view.
 let checking=false;
 async function recheck(){
  if(!activePermissions || checking || document.hidden)return;
  const stamp=version;const previous=activePermissions;checking=true;
  try {
   const state=await client.rpc('swl_pf_backoffice_capabilities');
   if(stamp!==version || activePermissions!==previous)return;
   if(state.error || ['sponsors','stadiums'].some(scope=>previous[scope] && state.data?.[scope]!==true)){
    access.clear();version++;hide();el('logout').hidden=false;
    el('status').textContent='Acceso administrativo no confirmado.';
   }
  }catch{
   if(stamp===version && activePermissions===previous){
    access.clear();version++;hide();el('logout').hidden=false;
    el('status').textContent='Acceso administrativo no confirmado.';
   }
  }finally{checking=false;}
 }
 globalThis.setInterval(()=>void recheck(),15000);
 document.addEventListener('visibilitychange',()=>{
  if(!document.hidden && activePermissions)void run(()=>access.inspect());
 });
 void run(()=>access.inspect());
}
