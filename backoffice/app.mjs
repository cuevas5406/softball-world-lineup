import {campaignInput,venueInput} from './campaign-form.mjs';
import {createAccess,revalidateCapabilities} from './access.mjs';
const el=id=>document.getElementById(id);
const client=globalThis.swlBackofficeClient;
if(client) {
 const access=createAccess(client); let version=0; let editing=null; let activePermissions=null;
 const labels={login:'Inicia sesión.',mfa:'Verifica tu autenticador.',enroll:'Inscríbete con tu aplicación autenticadora.',pending:'Hay una inscripción TOTP pendiente. Solicita al administrador que revise ese factor.',enrolling:'Agrega la cuenta a tu autenticador y verifica el primer código de seis dígitos.',ready:'Acceso autorizado.',denied:'Sin permisos administrativos.'};
 function hide(){el('totpManual').open=false;el('totpManual').hidden=true;el('totpSetupKey').textContent='';el('totpQr').removeAttribute('src');el('totpQr').hidden=true;activePermissions=null;el('mfa').reset();for(const id of ['login','mfa','enroll','logout','modules','sponsors','stadiums','archive','newCampaign','campaign'])el(id).hidden=true;editing=null;el('campaign').reset();el('results').replaceChildren();}
 function show(state){hide();if(document.hidden && state.stage==='ready'){restoreOnReturn=true;return;}activePermissions=state.stage==='ready'?state.capabilities:null;el('status').textContent=state.message??labels[state.stage];el('login').hidden=state.stage!=='login';el('enroll').hidden=state.stage!=='enroll';el('mfa').hidden=!['mfa','enrolling'].includes(state.stage);if(state.stage==='enrolling'){if(state.qr){el('totpQr').src=state.qr;el('totpQr').hidden=false;}if(state.setupKey){el('totpSetupKey').textContent=state.setupKey;el('totpManual').hidden=false;}}el('logout').hidden=state.stage==='login';el('modules').hidden=state.stage!=='ready';for(const scope of ['sponsors','stadiums','archive'])el(scope).hidden=state.capabilities?.[scope]!==true;}
 async function run(work){const stamp=++version;hide();try{const state=await work();if(stamp===version)show(state);}catch{if(stamp===version){hide();el('logout').hidden=false;el('status').textContent='Acceso no confirmado. Cierra sesión y vuelve a entrar.';}}}
 el('login').onsubmit=e=>{e.preventDefault();const data=new FormData(e.target);e.target.reset();void run(()=>access.login(data.get('email'),data.get('password')));};
 el('enroll').onclick=()=>void run(()=>access.enroll());
 el('mfa').onsubmit=e=>{e.preventDefault();const qr=el('totpQr').getAttribute('src');const setupKey=el('totpSetupKey').textContent;const code=new FormData(e.target).get('code');e.target.reset();void run(async()=>{
  try{return await access.verify(code);}catch{
   if(qr||setupKey)return {stage:'enrolling',qr,setupKey,message:'Código no confirmado. Inténtalo de nuevo.'};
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
 async function reviewStadium(row,li,rows){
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
  const targets=rows.filter(candidate=>candidate.id!==row.id&&candidate.approved===true);
  if(targets.length){
   const label=document.createElement('label');label.textContent='Conservar como ';
   const target=document.createElement('select');
   for(const candidate of targets){
    const option=document.createElement('option');option.value=candidate.id;
    option.textContent=[candidate.name,candidate.municipality,candidate.address].filter(Boolean).join(' · ');target.append(option);
   }
   label.append(target);
   const merge=document.createElement('button');merge.textContent='Unificar duplicado';
   merge.onclick=async()=>{
    if(stamp!==version||!globalThis.confirm('¿Unificar el duplicado con el estadio seleccionado?'))return;
    const destination=target.value,operation=++version;hide();
    try{
     await access.mergeStadium(row.id,destination);if(operation!==version)return;
     const state=await access.inspect();if(operation!==version)return;
     show(state);el('status').textContent='Unificación confirmada.';await load('stadiums');
    }catch{if(operation===version){hide();el('logout').hidden=false;el('status').textContent='Unificación no confirmada. Vuelve a consultar.';}}
   };
   li.append(label,merge);
  }
 }
 async function load(scope){
  const stamp=++version;editing=null;el('campaign').reset();el('campaign').hidden=true;el('newCampaign').hidden=true;el('results').replaceChildren();
  try{
   const rows=await access.read(scope);if(stamp!==version)return;
   el('newCampaign').hidden=scope!=='sponsors';
   for(const row of rows){const li=document.createElement('li');li.textContent=String(row.name??'Sin nombre');
    if(scope==='sponsors'){const edit=document.createElement('button');edit.textContent='Editar';edit.onclick=()=>openCampaign(row);li.append(' · ',row.enabled?'Activada':'Desactivada',' ',edit);}
    if(scope==='stadiums'){const review=document.createElement('button');review.textContent='Revisar';review.onclick=()=>void reviewStadium(row,li,rows);li.append(' · ',row.approved?'Aprobado':'Privado',' ',review);}
    el('results').append(li);
   }
  }catch{if(stamp===version){hide();el('logout').hidden=false;el('status').textContent='Consulta no autorizada o no disponible.';}}
 }
 for(const scope of ['sponsors','stadiums'])el(scope).onclick=()=>void load(scope);
 el('archive').onclick=()=>{
  ++version;
  editing=null;el('campaign').reset();el('campaign').hidden=true;el('newCampaign').hidden=true;
  const item=document.createElement('li');
  const form=document.createElement('form');
  const label=document.createElement('label');label.textContent='Identificador del encuentro ';
  const identifier=document.createElement('input');identifier.required=true;identifier.maxLength=36;
  const search=document.createElement('button');search.textContent='Consultar';
  const detail=document.createElement('div');
  label.append(identifier);form.append(label,search);item.append(form,detail);el('results').replaceChildren(item);
  form.onsubmit=async event=>{
   event.preventDefault();
   const request=++version;
   const id=identifier.value.trim().toLowerCase();
   detail.replaceChildren();
   try{
    const row=await access.archiveChallenge(id);
    if(request!==version||!item.isConnected)return;
    if(!row){detail.textContent='Encuentro no disponible para retiro.';return;}
    const states={AVAILABLE:'Disponible',REQUESTED:'Pendiente de segunda aprobación',
      ARCHIVED:'Retirado de Agenda',RESTORED:'Restaurado'};
    detail.textContent=[row.status,states[row.state],row.scheduled_at].join(' · ');
    if(Array.isArray(row.history)&&row.history.length){
     const actions={challenge_archive_request:'Solicitud',challenge_archive_approve:'Aprobación',
       challenge_archive_restore:'Restauración o cancelación'};
     const audit=document.createElement('ul');audit.setAttribute('aria-label','Historial de retiro');
     for(const entry of row.history){
      const line=document.createElement('li');
      line.textContent=[actions[entry.action],entry.at].join(' · ');
      audit.append(line);
     }
     detail.append(audit);
    }
    const buttons=[];
    if(['AVAILABLE','RESTORED'].includes(row.state))buttons.push(['request','Solicitar retiro']);
    if(row.can_approve)buttons.push(['approve','Aprobar retiro']);
    if(['REQUESTED','ARCHIVED'].includes(row.state))buttons.push(['restore','Restaurar o cancelar solicitud']);
    for(const [action,text] of buttons){
     const button=document.createElement('button');button.textContent=text;
     button.onclick=async()=>{
      if(request!==version||!item.isConnected)return;
      const confirmation=globalThis.prompt('Confirma copiando el identificador '+id);
      if(confirmation?.trim().toLowerCase()!==id)return;
      const operation=++version;
      detail.textContent='Confirmando operación…';
      try{
       await access.archiveChallenge(id,{revision:row.revision,action,confirmation:id});
       if(operation===version&&item.isConnected)form.requestSubmit();
      }catch{if(operation===version&&item.isConnected)detail.textContent='Operación no confirmada. Consulta otra vez.';}
     };
     detail.append(button);
    }
   }catch{if(request===version&&item.isConnected)detail.textContent='Consulta no confirmada.';}
  };
 };
 el('newCampaign').onclick=()=>openCampaign();
 el('cancelCampaign').onclick=()=>{editing=null;el('campaign').reset();el('campaign').hidden=true;};
 el('campaign').onsubmit=async e=>{
  e.preventDefault();const form=e.target;const stamp=++version;const row=editing;
  const fields=Object.fromEntries(new FormData(form));fields.enabled=form.elements.enabled.checked;
  hide();try{const data=campaignInput(fields,row);await access.saveCampaign(data,row);
   if(stamp!==version)return;const state=await access.inspect();if(stamp!==version)return;show(state);el('status').textContent='Guardado confirmado.';await load('sponsors');
  }catch{if(stamp===version){hide();el('logout').hidden=false;el('status').textContent='Guardado no confirmado. Actualiza las campañas antes de reintentar.';const state=await access.inspect().catch(()=>null);if(stamp===version&&state?.stage==='ready'){show(state);el('status').textContent='Guardado no confirmado. Consulta las campañas antes de reintentar.';}}}
 };
 client.auth.onAuthStateChange((event,session)=>{
  if(!['SIGNED_IN','SIGNED_OUT','USER_UPDATED','TOKEN_REFRESHED','MFA_CHALLENGE_VERIFIED'].includes(event) ||
     access.keepEnrollment(event,session)) return;
  access.clear();
  const scheduledVersion=++version;
  hide();
  setTimeout(()=>{
   if(scheduledVersion===version) void run(()=>access.inspect());
  },0);
 });

 // A role can be revoked without a browser auth event. Recheck while privileged
 // content is visible and discard responses from an earlier view.
 let checking=false;
 let restoreOnReturn=false;
 async function recheck(){
  if(!activePermissions || checking || document.hidden)return;
  const stamp=version;const previous=activePermissions;checking=true;
  try {
   const authorized=await revalidateCapabilities(client,previous);
   if(stamp!==version || activePermissions!==previous)return;
   if(!authorized){
    access.clear();version++;hide();el('logout').hidden=false;
    el('status').textContent='Acceso administrativo no confirmado.';
   }
  }finally{checking=false;}
 }
 globalThis.setInterval(()=>void recheck(),15000);
 document.addEventListener('visibilitychange',()=>{
  if(document.hidden && activePermissions){
   restoreOnReturn=true;
   access.clear();version++;hide();
  }else if(!document.hidden && restoreOnReturn){
   restoreOnReturn=false;
   void run(()=>access.inspect());
  }
 });
 void run(()=>access.inspect());
}
