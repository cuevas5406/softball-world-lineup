import {createAccess} from './access.mjs';
const el=id=>document.getElementById(id);
const client=globalThis.swlBackofficeClient;
if(client) {
 const access=createAccess(client); let version=0;
 const labels={login:'Inicia sesión.',mfa:'Verifica tu autenticador.',enroll:'Se requiere un factor TOTP inscrito por el administrador.',ready:'Acceso autorizado.',denied:'Sin permisos administrativos.'};
 function hide(){for(const id of ['login','mfa','logout','modules','sponsors','stadiums'])el(id).hidden=true;el('results').replaceChildren();}
 function show(state){hide();el('status').textContent=labels[state.stage];el('login').hidden=state.stage!=='login';el('mfa').hidden=state.stage!=='mfa';el('logout').hidden=state.stage==='login';el('modules').hidden=state.stage!=='ready';for(const scope of ['sponsors','stadiums'])el(scope).hidden=state.capabilities?.[scope]!==true;}
 async function run(work){const stamp=++version;hide();try{const state=await work();if(stamp===version)show(state);}catch{if(stamp===version){hide();el('logout').hidden=false;el('status').textContent='Acceso no confirmado. Cierra sesión y vuelve a entrar.';}}}
 el('login').onsubmit=e=>{e.preventDefault();const data=new FormData(e.target);e.target.reset();void run(()=>access.login(data.get('email'),data.get('password')));};
 el('mfa').onsubmit=e=>{e.preventDefault();const code=new FormData(e.target).get('code');e.target.reset();void run(()=>access.verify(code));};
 el('logout').onclick=()=>void run(async()=>{await access.logout();return {stage:'login'};});
 for(const scope of ['sponsors','stadiums'])el(scope).onclick=async()=>{const stamp=++version;el('results').replaceChildren();try{const rows=await access.read(scope);if(stamp!==version)return;for(const row of rows){const li=document.createElement('li');li.textContent=String(row.name??'Sin nombre');el('results').append(li);}}catch{if(stamp===version){hide();el('logout').hidden=false;el('status').textContent='Consulta no autorizada o no disponible.';}}};
 client.auth.onAuthStateChange(event=>{if(['SIGNED_OUT','USER_UPDATED','TOKEN_REFRESHED'].includes(event)){access.clear();version++;hide();queueMicrotask(()=>void run(()=>access.inspect()));}});
 void run(()=>access.inspect());
}
