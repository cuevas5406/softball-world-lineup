const node=(tag,text)=>{const e=document.createElement(tag);if(text!==undefined)e.textContent=String(text);return e;};
const num=n=>Number(n).toLocaleString('es-DO');
const date=v=>v?new Date(v).toLocaleString('es-DO',{timeZone:'America/Santo_Domingo'}):'—';
const yes=v=>v?'Sí':'No';
const metrics=[
 ['accounts','Cuentas registradas'],['confirmed','Correos confirmados'],['registered_7d','Nuevas cuentas (7 días)'],
 ['signin_24h','Último inicio de sesión (24 h)'],['signin_30d','Último inicio de sesión (30 días)'],
 ['profiles','Perfiles deportivos'],['teams','Equipos'],['players','Peloteros registrados'],
 ['linked_players','Peloteros con cuenta vinculada'],['rostered_players','Peloteros en nóminas vigentes'],['games','Partidos registrados'],
 ['impressions','Impresiones publicitarias registradas'],['clicks','Clics publicitarios registrados']
];
const cols={
 users:[['name','Nombre'],['role','Tipo de perfil'],['confirmed','Confirmado',yes],['registered','Registro',date],['last_sign_in','Último inicio de sesión',date]],
 teams:[['name','Equipo'],['code','Código'],['province','Provincia'],['municipality','Municipio'],['sector','Sector'],['roster_count','Peloteros',num],['registered','Registro',date]],
 players:[['name','Pelotero'],['code','Código'],['position','Posición'],['linked','Cuenta vinculada',yes],['teams','Equipos y ubicación',v=>(v??[]).map(t=>[t.name,t.municipality,t.province].filter(Boolean).join(' · ')).join('; ')||'—'],['registered','Registro',date]]
};
export function mountAudience(root,read,isCurrent){
 const panel=node('section');panel.id='audiencePanel';root.append(panel);
 const heading=node('h3','Audiencia y alcance comercial');panel.append(heading);
 const status=node('p','Consultando datos oficiales…');status.setAttribute('role','status');panel.append(status);
 const cards=node('div');cards.className='audience-metrics';panel.append(cards);
 const note=node('p','Los inicios de sesión no equivalen a usuarios activos ni a descargas de Google Play. Los registros deportivos pueden existir sin cuenta. Las impresiones y clics son eventos, no personas únicas.');panel.append(note);
 const form=node('form');form.className='audience-filter';const label=node('label','Directorio');const selector=node('select');
 for(const [v,t] of Object.entries({users:'Usuarios',teams:'Equipos',players:'Peloteros'})){const o=node('option',t);o.value=v;selector.append(o);}label.append(selector);
 const searchLabel=node('label','Buscar por nombre, código o ubicación disponible');const search=node('input');search.type='search';search.maxLength=100;searchLabel.append(search);
 const submit=node('button','Consultar');submit.type='submit';form.append(label,searchLabel,submit);panel.append(form);
 const list=node('div');list.className='audience-table-wrap';panel.append(list);
 const pager=node('div');pager.className='audience-pager';const prev=node('button','Anterior'),next=node('button','Siguiente'),count=node('span');
 prev.disabled=next.disabled=true;pager.append(prev,count,next);panel.append(pager);
 let seq=0,offset=0,currentSearch='',view='users';
 const live=()=>isCurrent()&&panel.isConnected;
 const fail=()=>{if(!live())return;cards.replaceChildren();list.replaceChildren();form.hidden=true;pager.hidden=true;status.textContent='Consulta no autorizada o no disponible. Vuelve a entrar al módulo.';};
 async function page(){
  const ticket=++seq;list.replaceChildren();prev.disabled=next.disabled=true;count.textContent='Consultando…';
  try{
   const data=await read(view,currentSearch,offset);
   if(!live()||ticket!==seq)return;
   if(!Array.isArray(data.rows)||!Number.isSafeInteger(data.total))throw Error('Directorio inválido');
   const table=node('table');const head=node('thead'),hr=node('tr');for(const [,name] of cols[view])hr.append(node('th',name));head.append(hr);table.append(head);
   const body=node('tbody');for(const row of data.rows){const tr=node('tr');for(const [key,,format] of cols[view])tr.append(node('td',row[key]==null?'—':format?format(row[key]):row[key]));body.append(tr);}table.append(body);
   if(data.rows.length)list.append(table);else list.append(node('p','No hay resultados.'));
   count.textContent=data.total?num(offset+1)+'–'+num(offset+data.rows.length)+' de '+num(data.total):'0 registros';
   prev.disabled=offset===0;next.disabled=offset+50>=data.total;
  }catch{if(ticket===seq)fail();}
 }
 form.onsubmit=e=>{e.preventDefault();offset=0;view=selector.value;currentSearch=search.value;void page();};
 selector.onchange=()=>{offset=0;view=selector.value;currentSearch=search.value;void page();};
 prev.onclick=()=>{offset=Math.max(0,offset-50);void page();};next.onclick=()=>{offset+=50;void page();};
 form.hidden=pager.hidden=true;
 void (async()=>{try{
  const data=await read('summary');if(!live())return;
  for(const [key,title] of metrics){if(typeof data[key]!=='number')throw Error('Resumen inválido');const card=node('div');card.append(node('strong',num(data[key])),node('span',title));cards.append(card);}
  status.textContent='Actualizado: '+date(data.as_of)+(data.ad_months===0?' · Sin eventos comerciales registrados.':'');
  form.hidden=pager.hidden=false;await page();
 }catch{fail();}})();
}
