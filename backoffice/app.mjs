import {mountAudience} from './audience.mjs';
import {profiles,bannerGeometry,carouselGeometry,campaignClickDestination,carouselContent,campaignStatus,coverage} from './ad-preview.mjs';
import {campaignInput,commercialTerms,venueInput} from './campaign-form.mjs';
import {createAccess,revalidateCapabilities,validateCampaign,enrollmentSessionKey} from './access.mjs';
import {readLiveRanking} from './live-ranking.mjs';
import {resolveSportsPhoto} from './sports-photo.mjs';
const el=id=>document.getElementById(id);
const client=globalThis.swlBackofficeClient;
if(client) {
 const access=createAccess(client),audienceAccess=createAccess(client); let version=0; let editing=null; let activePermissions=null; let editorialKind='campaign'; let draftItem=null; let previewFile=null; let previewSignature=null; let imageUrl=null; let imageGeneration=0;
 const workspaces=new Map(), scrollPositions=new Map();
 const socialStorageKey='swl.backoffice.socialDraft';
 const socialSectionKey='swl.backoffice.socialSection';
 function clearStoredSocialDraft(){
  try{
   sessionStorage.removeItem(socialStorageKey);
   sessionStorage.removeItem(socialSectionKey);
  }catch{}
 }
 function restoreStoredSocialDraft(){
  if(!sessionKey)return null;
  try{
   const stored=JSON.parse(sessionStorage.getItem(socialStorageKey));
   if(stored?.session===sessionKey)return stored;
   sessionStorage.removeItem(socialStorageKey);
  }catch{}
  return null;
 }
 function saveSocialDraft(form){
  const fields=[...form.elements].filter(field=>field.name&&field.type!=='file');
  const draft={session:sessionKey,values:Object.fromEntries(fields.map(field=>[field.name,field.value]))};
  workspaces.set('social',draft);
  if(sessionKey){
   try{sessionStorage.setItem(socialStorageKey,JSON.stringify(draft));}catch{}
  }
 }
 let view=null, dirty=false, busy=false, sessionKey=null, suspended=null;
 const fieldsToRetain=['name','image_url','whatsapp','phone','website','contact_url','starts_at','ends_at','category','position','commercial_package','commercial_goal','commercial_interval','commercial_exposure','commercial_priority'];

 function coverageValues(){
  return [...el('coverageRows').children].map(row=>
    Object.fromEntries([...row.querySelectorAll('input,select')].map(input=>[input.name,input.value])));
 }
 function rememberView(){
  if(view)scrollPositions.set(view,window.scrollY);
  const socialForm=el('socialEditor');
  if(view==='social'&&socialForm)saveSocialDraft(socialForm);
  const form=el('campaign');
  if(form.hidden)return;
  const values=Object.fromEntries(fieldsToRetain.map(key=>[key,form.elements[key].value]));
  workspaces.set(editorialKind,{
   row:editing,item:draftItem,values,zones:coverageValues(),enabled:form.elements.enabled.checked,
   file:form.elements.image_file.files[0]??null,device:el('adDevice').value,dirty,
  });
 }
 function clearEditor(){
  resetPreview();
  editing=null;draftItem=null;dirty=false;busy=false;
  el('campaign').reset();el('coverageRows').replaceChildren();el('campaign').hidden=true;
 }
 function restoreEditor(){
  const saved=workspaces.get(editorialKind);
  if(!saved)return;
  openCampaign(saved.row,saved.item);
  const form=el('campaign');
  for(const [key,value] of Object.entries(saved.values))form.elements[key].value=value;
  form.elements.enabled.checked=saved.enabled;
  el('coverageRows').replaceChildren();
  for(const zone of saved.zones)addCoverage(zone);
  if(saved.file){
   const files=new DataTransfer();
   files.items.add(saved.file);
   form.elements.image_file.files=files.files;
  }
  el('adDevice').value=saved.device;
  dirty=saved.dirty;
 }
 function restoreScroll(scope,stamp){
  requestAnimationFrame(()=>{
   if(stamp===version&&view===scope)window.scrollTo(0,scrollPositions.get(scope)??0);
  });
 }
 function hasChanges(){
  return dirty||[...workspaces.values()].some(saved=>saved.dirty);
 }
 function sameAuthorization(state,key,permissions){
  return Boolean(key&&key===state.sessionKey&&state.stage==='ready'&&permissions&&
    Object.keys(permissions).every(scope=>!permissions[scope]||state.capabilities[scope]));
 }
 function refreshAfterOperation(state){
  show(state,sameAuthorization(state,sessionKey,activePermissions));
 }
 function confirmDiscard(){
  return globalThis.confirm('Hay cambios sin guardar. ¿Quieres descartarlos?');
 }
 globalThis.addEventListener('beforeunload',event=>{
  if(hasChanges()){event.preventDefault();event.returnValue='';}
 });

 const socialButton=document.createElement('button');
 socialButton.id='social';
 socialButton.textContent='Contenido para redes';
 socialButton.hidden=true;
 el('audit').after(socialButton);
 const awardButton=document.createElement('button');
 awardButton.id='awardsShortcut';awardButton.textContent='Premios y MVP';awardButton.hidden=true;
 const rankingButton=document.createElement('button');
 rankingButton.id='rankingsShortcut';rankingButton.textContent='Rankings deportivos';rankingButton.hidden=true;
 socialButton.before(awardButton,rankingButton);

 function openSocialEditor(initialKind=null){
  const form=document.createElement('form');
  form.innerHTML=`
    <label>Publicación <select name="kind">
      <optgroup label="Premios SWL">
        <option value="winner" selected>Jugador del Mes</option>
        <option value="year">Jugador del Año</option>
        <option value="top_mvp">Top 5 de Premios del Mes</option>
        <option value="top_year">Top 5 de Premios del Año</option>
      </optgroup>
      <optgroup label="Ranking acumulado">
        <option value="live_month">Ranking acumulado del mes</option>
        <option value="live_year">Ranking acumulado del año</option>
      </optgroup>
      <optgroup label="Ranking de bateo">
        <option value="top">Top 5 mensual por categoría</option>
      </optgroup>
    </select></label>
    <label>Mes <input type="month" name="month" required></label>
    <label hidden>Año <input type="number" name="year" min="1" max="9999" step="1" disabled required></label>
    <label>Categoría <select name="category">
      <option value="hits">Hits</option>
      <option value="home_runs">Jonrones</option>
      <option value="rbi">Impulsadas</option>
      <option value="average">Promedio (AVE)</option>
    </select></label>
    <label hidden><span data-award-label>Premio</span> <select name="award" disabled>
      <option value="BATTING">MVP de bateo</option>
      <option value="PITCHING">Pitcher destacado</option>
    </select></label>
    <label>Provincia <select name="province"><option value="">Nacional</option></select></label>
    <label>Municipio <select name="municipality" disabled><option value="">Todos los municipios</option></select></label>
    <label hidden>Sector deportivo <select name="sector" disabled><option value="">Todos los sectores</option></select></label>
    <label hidden>Clasificación <select name="limit" disabled>
     <option value="5">Top 5</option><option value="10">Top 10</option><option value="20">Top 20</option>
     <option value="50">Top 50</option><option value="100" selected>Top 100</option>
    </select></label>
    <p role="status" data-location-status hidden></p>
    <fieldset data-sponsorship hidden>
      <legend>Patrocinio opcional</legend>
      <label>Nombre del patrocinador <input name="sponsorName" maxlength="90"></label>
      <label>Imagen de campaña <select name="sponsorCampaign"><option value="">Sin imagen de campaña</option></select></label>
      <label>Logo o foto del patrocinador <input type="file" name="sponsorImage" accept="image/png,image/jpeg,image/webp"></label>
      <p>PNG, JPEG o WebP hasta 5 MB. Si eliges un archivo, se usará en la tarjeta como imagen del patrocinador.</p>
      <p role="status" data-sponsor-status></p>
    </fieldset>
    <button>Preparar vista previa</button>
    <p role="status" data-status></p>
    <section data-comparison hidden></section>
    <label data-pages hidden>Tarjeta <select aria-label="Tarjeta"></select></label>
    <canvas width="1080" height="1080" aria-label="Vista previa de la tarjeta" style="width:100%;max-width:540px" hidden></canvas>
    <label data-caption hidden>Texto para redes <textarea rows="8" readonly></textarea></label>
    <button type="button" data-download hidden>Descargar PNG</button>
  `;
  const canvas=form.querySelector('canvas');
  const caption=form.querySelector('[data-caption]');
  const download=form.querySelector('[data-download]');
  const status=form.querySelector('[data-status]');
  const comparison=form.querySelector('[data-comparison]');
  const pages=form.querySelector('[data-pages]');
  const pagePicker=pages.querySelector('select');
  const {kind,month,year,award,category,province,municipality,sector,limit,sponsorName,sponsorCampaign,sponsorImage}=form.elements;
  const sponsorship=form.querySelector('[data-sponsorship]');
  const sponsorStatus=form.querySelector('[data-sponsor-status]');
  const locationStatus=form.querySelector('[data-location-status]');
  const campaigns=new Map();
  let campaignRequest;
  const monthParts=new Intl.DateTimeFormat('es-DO',{year:'numeric',month:'2-digit',timeZone:'America/Santo_Domingo'}).formatToParts(new Date());
  year.value=monthParts.find(part=>part.type==='year').value;
  month.value=year.value+'-'+monthParts.find(part=>part.type==='month').value;
  const saved=workspaces.get('social')??restoreStoredSocialDraft();
  const annual=()=>['top_year','year','live_year'].includes(kind.value);
  const live=()=>['live_month','live_year'].includes(kind.value);
  let sectorRequest=0;
  let locations=[];
  let request=0;
  let ready=null;
  function showControl(field,visible){
   field.parentElement.hidden=!visible;
   field.disabled=!visible;
  }
  function resetPreview(){
   ready=null;
   comparison.hidden=true;
   comparison.replaceChildren();
   canvas.hidden=true;caption.hidden=true;download.hidden=true;pages.hidden=true;
   status.textContent='';
   showControl(month,!annual());
   showControl(year,annual());
   showControl(category,kind.value==='top');
   showControl(award,kind.value!=='top');
   form.querySelector('[data-award-label]').textContent=live()?'Disciplina':'Premio';
   showControl(limit,live());
   showControl(sector,live()&&!!municipality.value);
   if(live()&&municipality.value&&!sector.options.length)sector.disabled=true;
   sponsorship.hidden=false;
   sponsorship.disabled=false;
   loadSponsorCampaigns();
  }
  function updateMunicipalities(selected=''){
   municipality.replaceChildren(new Option('Todos los municipios',''));
   const names=new Set(locations.filter(row=>row.province===province.value).map(row=>row.municipality));
   names.add(selected);
   for(const name of names){
    if(name)municipality.add(new Option(name,name));
   }
   municipality.disabled=!province.value;
   municipality.value=province.value?selected:'';
  }
  async function updateSectors(selected=''){
   const ticket=++sectorRequest;
   sector.replaceChildren(new Option('Todos los sectores',''));
   showControl(sector,live()&&!!municipality.value);
   if(!live()||!municipality.value)return;
   sector.disabled=true;
   try{
    const {data,error}=await client.rpc('swl_v59_ranking_sectors',{
     p_province:province.value,p_municipality:municipality.value,
    });
    if(ticket!==sectorRequest||!form.isConnected)return;
    if(error)throw error;
    for(const row of data)sector.add(new Option(row.sector,row.sector_key));
    if([...sector.options].some(option=>option.value===selected))sector.value=selected;
    sector.disabled=false;
   }catch{
    if(ticket===sectorRequest&&form.isConnected){
     sector.replaceChildren(new Option('Sectores no disponibles',''));
     sector.disabled=true;
    }
   }
  }
  function loadSponsorCampaigns(){
   campaignRequest??=(async()=>{
    sponsorStatus.textContent='Consultando campañas…';
    try{
     const rows=await access.read('sponsors');
     if(!form.isConnected)return;
     for(const row of rows){
      if(typeof row.id!=='string'||typeof row.name!=='string'||!row.name.trim()||!row.image_url)continue;
      campaigns.set(row.id,row);
      sponsorCampaign.add(new Option(row.name,row.id));
     }
     if(campaigns.has(saved?.values.sponsorCampaign))sponsorCampaign.value=saved.values.sponsorCampaign;
     sponsorStatus.textContent='';
    }catch{
     if(form.isConnected)sponsorStatus.textContent='Las imágenes de campañas no están disponibles.';
    }
   })();
  }
  for(const field of [kind,month,year,award,category,limit,sponsorName]){
   const savedValue=saved?.values[field.name];
   if(savedValue&&(!field.options||[...field.options].some(option=>option.value===savedValue))){
    field.value=savedValue;
   }
  }
  if(initialKind!==null&&[...kind.options].some(option=>option.value===initialKind))kind.value=initialKind;
  // Restore the draft scope before any network request can change the options.
  if(saved?.values.province){
   province.add(new Option(saved.values.province,saved.values.province));
   province.value=saved.values.province;
   updateMunicipalities(saved.values.municipality??'');
   void updateSectors(saved.values.sector??'');
  }
  form.addEventListener('input',event=>{
   if(event.target===pagePicker)return;
   request++;
   if(event.target===province)updateMunicipalities();
   if([province,municipality,kind].includes(event.target))void updateSectors();
   saveSocialDraft(form);
   resetPreview();
  });
  resetPreview();
  void (async()=>{
   locationStatus.textContent='Cargando ubicaciones…';
   locationStatus.hidden=false;
   try{
    const {data,error}=await client.rpc('swl_v59_backoffice_ranking_locations');
    if(error)throw error;
    if(!form.isConnected)return;
    const selectedProvince=province.value;
    const selectedMunicipality=municipality.value;
    locations=data;
    const names=new Set(locations.map(row=>row.province));
    names.add(selectedProvince);
    province.replaceChildren(new Option('Nacional',''));
    for(const name of names){
     if(name)province.add(new Option(name,name));
    }
    province.value=selectedProvince;
    updateMunicipalities(selectedMunicipality);
    void updateSectors(sector.value||saved?.values.sector||'');
    locationStatus.hidden=true;
   }catch{
    if(form.isConnected)locationStatus.textContent='No se pudo cargar el catálogo de ubicaciones.';
   }
  })();

  function pitchingDisplay(stats={}){
   const {outs,hitsAllowed,walks}=stats;
   const hasOuts=Number.isSafeInteger(outs)&&outs>=0;
   const validCount=value=>Number.isSafeInteger(value)&&value>=0;
   const whip=hasOuts&&outs>0&&validCount(hitsAllowed)&&validCount(walks)
    ? (hitsAllowed+walks)*3/outs : null;
   return {...stats,whip:stats.whip??whip,
    innings:hasOuts?`${Math.floor(outs/3)}.${outs%3}`:null};
  }
  function awardLine(row){
   const stats=award.value==='PITCHING'?pitchingDisplay(row.stats):row.stats;
   const metrics=award.value==='BATTING'
    ? [['hits','H'],['homeRuns','HR'],['rbi','CI'],['average','AVE',3]]
    : [['era','EFE',2],['whip','WHIP',2],['earnedRuns','CL'],['strikeouts','K']];
   return [`${Number(row.score).toFixed(1)} pts`,
    ...metrics.filter(([key])=>Number.isFinite(stats?.[key]))
     .map(([key,label,precision])=>`${stats[key].toFixed(precision??0)} ${label}`),
    ...(award.value==='PITCHING'?[`${stats.innings??'—'} IP`]:[]),
   ].join(' · ');
  }
  async function loadCardImage(value){
   const local=value instanceof File;
   let href;
   if(local){
    href=URL.createObjectURL(value);
   }else{
    try{
     const url=new URL(value);
     if(url.protocol!=='https:')return null;
     href=url.href;
    }catch{return null;}
   }
   return new Promise(resolve=>{
    const photo=new Image();
    const finish=result=>{
     clearTimeout(timer);
     photo.onload=null;
     photo.onerror=null;
     if(local)URL.revokeObjectURL(href);
     resolve(result);
    };
    const timer=setTimeout(()=>finish(null),3000);
    if(!local)photo.crossOrigin='anonymous';
    photo.onload=()=>finish(photo.naturalWidth?photo:null);
    photo.onerror=()=>finish(null);
    photo.src=href;
   });
  }
  function rankingLine(row,selected){
   const metrics=[['hits','H',0],['home_runs','HR',0],['rbi','CI',0],['average','AVE',3]];
   const ordered=[...metrics.filter(([key])=>key===selected),...metrics.filter(([key])=>key!==selected)];
   return ordered.map(([key,label,precision])=>{
    const raw=row[key];
    const value=typeof raw==='number'||typeof raw==='string'&&raw.trim()?Number(raw):NaN;
    return `${Number.isFinite(value)?value.toFixed(precision):'—'} ${label}`;
   }).join(' · ');
  }
  async function playerPhoto(row){
   // Both rankings and published awards carry an identity; resolve consent-filtered photos by exact ID.
   // Use the existing consent-filtered fan profile RPC; never query private player tables.
   const sportsPhoto=await resolveSportsPhoto(client,row.playerId);
   if(sportsPhoto){const image=await loadCardImage(sportsPhoto);if(image)return image;}
   if(row.photo)return loadCardImage(row.photo);
   if(!row.playerId)return null;
   let timer;
   try{
    const result=await Promise.race([
     client.rpc('swl_v59_fan_players',{p_player_id:row.playerId,p_limit:1}),
     new Promise(resolve=>{timer=setTimeout(()=>resolve(null),1500);}),
    ]);
    if(!result||result.error||!Array.isArray(result.data))return null;
    // swl_v59_fan_players RETURNS TABLE (id uuid, ..., photo_url text).
    const profile=result.data.find(profile=>profile?.id===row.playerId);
    return profile?.photo_url?loadCardImage(profile.photo_url):null;
   }catch{return null;}
   finally{clearTimeout(timer);}
  }
  async function draw(card,page){
   canvas.hidden=true;caption.hidden=true;download.hidden=true;
   const rows=card.rows.slice(page*5,page*5+5);
   const [photos,brand]=await Promise.all([
    Promise.all(rows.map(playerPhoto)),
    card.sponsor?.image?loadCardImage(card.sponsor.image):null,
   ]);
   if(ready!==card||Number(pagePicker.value)!==page||!form.isConnected)return;
   if(card.sponsor?.image instanceof File&&!brand){
    status.textContent='No se pudo abrir el archivo del patrocinador. Selecciona otra imagen.';
    return;
   }
   const logo=document.querySelector('.swl-logo');
   if(!logo?.naturalWidth){status.textContent='El logo oficial aún no está disponible.';return;}
   const context=canvas.getContext('2d');
   if(!context){status.textContent='Este navegador no puede generar la tarjeta.';return;}
   context.fillStyle='#111a27';context.fillRect(0,0,1080,1080);
   context.fillStyle='#ffcc24';context.fillRect(0,0,1080,16);
   const scale=100/Math.max(logo.naturalWidth,logo.naturalHeight);
   context.drawImage(logo,72,60,logo.naturalWidth*scale,logo.naturalHeight*scale);
   function line(value,x,y,size,color,weight='600',width=1008-x){
    context.fillStyle=color;context.font=`${weight} ${size}px sans-serif`;
    context.fillText(value,x,y,width);
   }
   line('Softball World Lineup',195,118,36,'#ffffff');
   line(card.title,72,235,62,'#ffcc24','800');
   line(card.subtitle,72,302,36,'#ffffff');
   if(card.sponsor){
    if(card.sponsor.name)line('Patrocinador · '+card.sponsor.name,72,343,24,'#c9d5e2');
    if(brand){
     const scale=Math.min(290/brand.naturalWidth,112/brand.naturalHeight);
     context.drawImage(brand,1008-brand.naturalWidth*scale,62,
       brand.naturalWidth*scale,brand.naturalHeight*scale);
    }
   }
   rows.forEach((row,index)=>{
    const y=399+index*132;
    {
     const photo=photos[index];
     if(photo){
      const side=Math.min(photo.naturalWidth,photo.naturalHeight);
      context.drawImage(photo,(photo.naturalWidth-side)/2,(photo.naturalHeight-side)/2,side,side,72,y-35,100,100);
     }else{
      context.fillStyle='#263447';context.fillRect(72,y-35,100,100);
      const initials=row.name.trim().split(/\s+/u).slice(0,2).map(word=>[...word][0]).join('').toUpperCase();
      line(initials,90,y+25,36,'#ffcc24','800',64);
     }
    }
    const x=195;
    line(`${row.place}. ${row.name}`,x,y,44,'#ffffff','800');
    line(row.stats,x,y+52,30,'#ffcc24');
   });
   if(card.footer)line(card.footer,72,1040,24,'#c9d5e2');
   caption.querySelector('textarea').value=[card.title+' · '+card.subtitle,
    ...rows.map(row=>`${row.place}. ${row.name} · ${row.stats}`),
    card.footer,card.sponsor?.name?'Patrocinador · '+card.sponsor.name:null,
    '#SoftballWorldLineup'].filter(Boolean).join('\n');
   canvas.hidden=false;caption.hidden=false;download.hidden=false;
  }
  function showComparison(rows,publishedRevision=null){
   const heading=document.createElement('h3');
   heading.textContent=publishedRevision===null?'Comparación de estadísticas registradas':`Comparación de pitchers · Revisión ${publishedRevision.revision}`;
   const note=document.createElement('p');
   note.textContent=award.value==='BATTING'
    ? '— indica que el dato está pendiente o no aplica.'
    : publishedRevision===null
      ? 'Créditos disponibles; EFE y CL pueden estar pendientes de cálculo. — no significa cero.'
      : 'Estadísticas de los pitchers clasificados en la revisión provisional. No designa un ganador oficial. — indica que el dato está pendiente.';
   const table=document.createElement('table');
   table.setAttribute('aria-label','Estadísticas para comparar peloteros');
   const columns=award.value==='BATTING'
    ? [['hits','H'],['homeRuns','HR'],['rbi','CI'],['average','AVE',3]]
    : [['games','J'],['innings','IP'],['era','EFE',2],['whip','WHIP',2],['earnedRuns','CL'],['strikeouts','K'],['hitsAllowed','H permitidos'],['walks','BB']];
   const header=table.createTHead().insertRow();
   for(const label of ['Pelotero',...columns.map(([,label])=>label)]){
    const cell=document.createElement('th');
    cell.scope='col';
    cell.textContent=label;
    header.append(cell);
   }
   const body=table.createTBody();
   for(const player of rows){
    const line=body.insertRow();
    const nameCell=document.createElement('th');
    nameCell.scope='row';
    nameCell.textContent=player.name;
    line.append(nameCell);
    const stats=award.value==='PITCHING'?pitchingDisplay(player.stats):player.stats;
    for(const [metric,,precision] of columns){
     const value=stats?.[metric];
     if(metric==='innings'){
      line.insertCell().textContent=value??'—';
      continue;
     }
     line.insertCell().textContent=typeof value==='number'
      ? (precision===undefined?String(value):value.toFixed(precision)) : '—';
    }
   }
   const scroll=document.createElement('div');
   scroll.style.overflowX='auto';
   scroll.tabIndex=0;
   scroll.setAttribute('aria-label','Desplazar tabla de estadísticas');
   scroll.append(table);
   comparison.replaceChildren(heading,note,scroll);
   comparison.hidden=false;
  }

  async function loadComparison(awardFilters,ticket){
    try{
     const result=await client.rpc('swl_v59_backoffice_award_comparison',awardFilters);
     if(ticket!==request||!form.isConnected)return;
     if(result.error)throw result.error;
     if(result.data.length)showComparison(result.data);
     else status.textContent+=' No hay estadísticas individuales disponibles para estos filtros.';
    }catch{
     if(ticket===request&&form.isConnected)status.textContent+=' La comparación no está disponible.';
    }
  }

  pagePicker.onchange=()=>{if(ready)void draw(ready,Number(pagePicker.value));};
  form.onsubmit=async event=>{
   event.preventDefault();
   if(view!=='social'||activePermissions?.sponsors!==true)return;
   resetPreview();
   const ticket=++request;
   const scope=[live()&&sector.value?sector.selectedOptions[0].textContent:'',municipality.value,province.value].filter(Boolean).join(', ')||'Nacional';
   const isLive=live();
   const awards=kind.value!=='top';
   const winners=['winner','year'].includes(kind.value);
   const sessionAtStart=sessionKey;
   const start=annual()?year.value.padStart(4,'0')+'-01-01':month.value+'-01';
   const date=new Date(start+'T12:00:00Z');
   if(Number.isNaN(date.getTime()))return;
   const period=annual()?year.value:new Intl.DateTimeFormat('es-DO',{
    month:'long',year:'numeric',timeZone:'America/Santo_Domingo',
   }).format(date);
   const periodHeading=period.charAt(0).toLocaleUpperCase('es-DO')+period.slice(1);
   const imageFile=sponsorImage.files[0]??null;
   if(imageFile&&(!['image/png','image/jpeg','image/webp'].includes(imageFile.type)||
      !imageFile.size||imageFile.size>5*1024*1024)){
    status.textContent='Selecciona una imagen PNG, JPEG o WebP de hasta 5 MB.';
    return;
   }
   const territory={p_province:province.value||null,p_municipality:municipality.value||null};
   status.textContent='Consultando resultados…';
   const awardFilters={p_start:start,p_period:annual()?'YEAR':'MONTH',p_award:award.value,...territory};
   let response;
   try{
    response=isLive
     ? {data:await readLiveRanking(client,{...awardFilters,p_sector:sector.value||null},Number(limit.value),{
         active:()=>ticket===request&&form.isConnected&&sessionKey===sessionAtStart&&view==='social'&&activePermissions?.sponsors===true
       })}
     : awards
     ? await client.rpc('swl_v59_award_standings',awardFilters)
     : await client.rpc('swl_v59_backoffice_monthly_batting',{
        p_month:start,p_category:category.value,...territory,
       });
    if(response.error)throw response.error;
   }catch(error){
    if(ticket===request&&form.isConnected)status.textContent=awards&&['PGRST202','42883'].includes(error?.code)
      ? 'El registro de premios aún no está disponible en este entorno.'
      : 'No se pudo consultar el resultado.';
    return;
   }
   if(ticket!==request||!form.isConnected)return;
   const data=response.data;
   const provisionalLeader=winners&&award.value==='BATTING'&&data?.state==='PROVISIONAL'
    && data.positions.some(row=>row.place===1);
   if(isLive&&!data?.positions?.length){status.textContent='Sin jugadores elegibles en este período.';return;}
   if(awards&&(!data||data.positions.length===0||winners&&data.state!=='OFFICIAL'&&!provisionalLeader)){
    status.textContent=winners?'Todavía no hay un ganador oficial para esta selección.'
      :'Todavía no hay un resultado publicado para esta selección.';
    if(winners&&data?.state==='PROVISIONAL'&&data.positions.length){
     status.textContent+=annual()
      ? ' La clasificación provisional está en Top 5 de Premios del Año.'
      : ' La clasificación provisional está en Top 5 de Premios del Mes.';
    }
    if(award.value==='PITCHING'&&data?.state==='PROVISIONAL'&&data.positions.length){
     // This is the exact published revision, not a join by name with older credits.
     showComparison(data.positions,data);
    }else{
     await loadComparison(awardFilters,ticket);
    }
    return;
   }
   const title=isLive?`Top ${limit.value} · ${award.value==='BATTING'?'Bateo':'Pitcheo'}`:provisionalLeader?'Liderato provisional de bateo':awards
    ? (winners?`${award.selectedOptions[0].textContent} del ${annual()?'Año':'Mes'}`
       :`Top 5 · ${award.selectedOptions[0].textContent}`)
    :'Top 5 · '+category.selectedOptions[0].textContent;
   const rows=awards
    ? data.positions.filter(row=>!winners||row.place===1).map(row=>({
       place:row.place,name:row.name,stats:awardLine(row),playerId:row.playerId,photo:row.photoUrl,
      }))
    : (data??[]).map(row=>({
       place:row.place,name:row.name,stats:rankingLine(row,category.value),
       playerId:row.player_id,photo:row.photo_url,
      }));
   if(!rows.length){status.textContent='No hay peloteros publicados para esta selección.';return;}
   const footer=isLive?'Acumulado de partidos oficiales':awards?`${data.state==='OFFICIAL'?'Oficial':'Provisional'} · Revisión ${data.revision}`:'';
   const selectedCampaign=campaigns.get(sponsorCampaign.value);
   const sponsorLabel=sponsorName.value.trim()||(!imageFile&&selectedCampaign?.name);
   const brandImage=imageFile??selectedCampaign?.image_url;
   ready={title,subtitle:periodHeading+' · '+scope,footer,rows,
    sponsor:sponsorLabel||brandImage?{name:sponsorLabel,image:brandImage}:null,
    filename:`swl-${provisionalLeader?'provisional':kind.value}-${awards?award.value.toLowerCase():category.value}-${start.slice(0,7)}`};
   const pageCount=Math.ceil(rows.length/5);
   pagePicker.replaceChildren(...Array.from({length:pageCount},(_,index)=>
    new Option(`${index+1} de ${pageCount}`,String(index))));
   pages.hidden=pageCount===1;
   status.textContent=isLive&&(data.pendingPlayers||data.pendingTeamGames)?'Hay estadísticas pendientes de confirmar que no se incluyeron.':provisionalLeader?'Liderato provisional. El ganador oficial sigue pendiente.':'';
   await draw(ready,0);
   if(provisionalLeader&&ticket===request&&form.isConnected)await loadComparison(awardFilters,ticket);
  };
  download.onclick=()=>{
   if(view!=='social'||activePermissions?.sponsors!==true||canvas.hidden||!ready)return;
   const link=document.createElement('a');
   link.href=canvas.toDataURL('image/png');
   link.download=`${ready.filename}-${Number(pagePicker.value)+1}.png`;
   link.click();
  };
  el('results').after(form);
  form.id='socialEditor';
 }
 function openEditorialShortcut(initialKind=null){
  if(busy||activePermissions?.sponsors!==true)return;
  rememberView();clearEditor();version++;
  el('newCampaign').hidden=true;el('results').replaceChildren();
  selectModule('social');openSocialEditor(initialKind);
 }
 socialButton.onclick=()=>openEditorialShortcut();
 awardButton.onclick=()=>openEditorialShortcut('winner');
 rankingButton.onclick=()=>openEditorialShortcut('live_month');

 const moduleTitles={sponsors:'Campañas publicitarias',carousel:'Carrusel',stadiums:'Revisión de estadios',
  photos:'Fotografías pendientes',archive:'Retiro administrativo',audit:'Mi actividad auditada',social:'Premios, rankings y contenido para redes',audience:'Audiencia y directorios'};
 function selectModule(scope){
  el('socialEditor')?.remove();el('audiencePanel')?.remove();
  view=scope;
  if(scope&&sessionKey){
   try{
    if(scope==='social')sessionStorage.setItem(socialSectionKey,sessionKey);
    else sessionStorage.removeItem(socialSectionKey);
   }catch{}
  }
  for(const id of Object.keys(moduleTitles)){
   if(id===scope)el(id).setAttribute('aria-current','page');
   else el(id).removeAttribute('aria-current');
  }
  el('moduleTitle').textContent=moduleTitles[scope]??'Módulos administrativos';
  el('moduleStatus').textContent=scope?'':'Selecciona un módulo.';
  if(scope){el('status').textContent=labels.ready;el('moduleTitle').focus();}
 }
 const labels={login:'Inicia sesión.',mfa:'Verifica tu autenticador.',enroll:'Inscríbete con tu aplicación autenticadora.',pending:'Hay una inscripción TOTP pendiente. Solicita al administrador que revise ese factor.',enrolling:'Agrega la cuenta a tu autenticador y verifica el primer código de seis dígitos.',ready:'Acceso autorizado.',denied:'Sin permisos administrativos.'};
 function resetPreview(){
  imageGeneration++;previewSignature=null;previewFile=null;
  if(imageUrl){URL.revokeObjectURL(imageUrl);imageUrl=null;}
  el('adFrame').replaceChildren();el('adPreview').hidden=true;el('publishCampaign').disabled=true;
  el('adDestination').removeAttribute('href');
 }
 function hide(preserve=false){audienceAccess.clear();if(!preserve){workspaces.clear();scrollPositions.clear();sessionKey=null;suspended=null;}clearEditor();el('totpManual').open=false;el('totpManual').hidden=true;el('totpSetupKey').textContent='';el('totpQr').removeAttribute('src');el('totpQr').hidden=true;activePermissions=null;el('mfa').reset();for(const id of ['login','mfa','enroll','logout','modules','sponsors','carousel','stadiums','photos','archive','audit','audience','social','awardsShortcut','rankingsShortcut','newCampaign','campaign'])el(id).hidden=true;editing=null;el('campaign').reset();el('coverageRows').replaceChildren();el('results').replaceChildren();selectModule(null);}
 function show(state,preserve=false){hide(preserve);if(document.hidden && state.stage==='ready'){restoreOnReturn=true;return;}sessionKey=state.sessionKey??null;activePermissions=state.stage==='ready'?state.capabilities:null;el('status').textContent=state.message??labels[state.stage];el('login').hidden=state.stage!=='login';el('enroll').hidden=state.stage!=='enroll';el('mfa').hidden=!['mfa','enrolling'].includes(state.stage);if(state.stage==='enrolling'){if(state.qr){el('totpQr').src=state.qr;el('totpQr').hidden=false;}if(state.setupKey){el('totpSetupKey').textContent=state.setupKey;el('totpManual').hidden=false;}}el('logout').hidden=state.stage==='login';el('modules').hidden=state.stage!=='ready';el('carousel').hidden=state.capabilities?.sponsors!==true;el('photos').hidden=state.capabilities?.stadiums!==true;el('audit').hidden=state.stage!=='ready';socialButton.hidden=state.stage!=='ready'||state.capabilities?.sponsors!==true;awardButton.hidden=socialButton.hidden;rankingButton.hidden=socialButton.hidden;for(const scope of ['sponsors','stadiums','archive'])el(scope).hidden=state.capabilities?.[scope]!==true;if(state.stage==='ready'&&state.capabilities?.sponsors===true){
 const permissions=activePermissions,key=sessionKey;
 void audienceAccess.audience().then(data=>{if(activePermissions===permissions&&sessionKey===key&&!document.hidden)el('audience').hidden=data.allowed!==true;}).catch(()=>{});
 }}
 function restoreSocialSection(){
  if(!sessionKey||activePermissions?.sponsors!==true)return;
  let savedSession;
  try{savedSession=sessionStorage.getItem(socialSectionKey);}catch{return;}
  if(savedSession===sessionKey)socialButton.click();
 }
 async function run(work){
  const stamp=++version;
  hide();
  try{
   const state=await work();
   if(stamp!==version)return;
   show(state);
   restoreSocialSection();
  }catch{
   if(stamp===version){hide();el('logout').hidden=false;el('status').textContent='Acceso no confirmado. Cierra sesión y vuelve a entrar.';}
  }
 }
 el('login').onsubmit=e=>{e.preventDefault();const data=new FormData(e.target);e.target.reset();void run(()=>access.login(data.get('email'),data.get('password')));};
 el('enroll').onclick=()=>void run(()=>access.enroll());
 el('mfa').onsubmit=e=>{e.preventDefault();const qr=el('totpQr').getAttribute('src');const setupKey=el('totpSetupKey').textContent;const code=new FormData(e.target).get('code');e.target.reset();void run(async()=>{
  try{return await access.verify(code);}catch{
   if(qr||setupKey)return {stage:'enrolling',qr,setupKey,message:'Código no confirmado. Inténtalo de nuevo.'};
   const state=await access.inspect();
   return state.stage==='mfa'?{...state,message:'Código no confirmado. Inténtalo de nuevo.'}:state;
  }
 });};
 el('logout').onclick=()=>{
  if(hasChanges()&&!confirmDiscard())return;
  clearStoredSocialDraft();
  void run(async()=>{await access.logout();return {stage:'login'};});
 };
 function addCoverage(zone={}){
  if(el('coverageRows').children.length>=20)return;
  const row=document.createElement('div');row.className='coverage-row';
  const type=document.createElement('select');type.name='level';type.setAttribute('aria-label','Tipo de zona');
  for(const [value,label] of Object.entries({province:'Provincia',municipality:'Municipio',sector:'Sector',radius:'Radio'})){
   type.add(new Option(label,value));
  }
  type.value=zone.level??'province';
  row.append(type);
  const fields={province:'Provincia',municipality:'Municipio',sector:'Sector',latitude:'Latitud',longitude:'Longitud',km:'Radio (km)'};
  const labels={};
  for(const [name,text] of Object.entries(fields)){
   const label=document.createElement('label');label.textContent=text;
   const input=document.createElement('input');input.name=name;input.value=zone[name]??'';
   label.append(input);row.append(label);labels[name]=label;
  }
  function toggle(){
   const keys={province:['province'],municipality:['province','municipality'],sector:['province','municipality','sector'],radius:['latitude','longitude','km']}[type.value];
   for(const [key,label] of Object.entries(labels))label.hidden=!keys.includes(key);
  }
  type.onchange=toggle;toggle();
  const remove=document.createElement('button');remove.type='button';remove.textContent='Quitar zona';
  remove.onclick=()=>{row.remove();dirty=true;resetPreview();};row.append(remove);
  el('coverageRows').append(row);
  resetPreview();
 }
 el('addCoverage').onclick=()=>{addCoverage();dirty=true;};
 function appendDraft(li){
  const badge=document.createElement('strong');badge.className='draft-badge';badge.textContent='Borrador pendiente';
  li.append(' ',badge);
 }
 function editCampaign(row=null,item=null){
  if(busy||(dirty&&!confirmDiscard()))return;
  workspaces.delete(editorialKind);
  openCampaign(row,item);
 }
 let commercialEnabled=false;
 let commercialReports=new Map();
 function commercialSummary(item){
  const report=commercialReports.get(item?.id);
  if(!report)return '';
  const count=Number(report.impressions);
  const goal=Number(report.goal);
  const progress=goal>0?' · '+(100*count/goal).toFixed(1)+' %':'';
  const packageText=report.package_code?' · Paquete '+report.package_code+
    ' ('+report.package_impressions+'/'+report.package_goal+')':'';
  return ' · Impresiones '+count+'/'+goal+' · Clics '+report.clicks+progress+packageText;
 }
 function openCampaign(row=null,item=null){
  dirty=false;
  resetPreview();draftItem=item;editing=row;const form=el('campaign');form.reset();for(const button of form.querySelectorAll('button'))button.disabled=button.id==='publishCampaign';el('campaignTitle').textContent=row?'Editar campaña':'Nueva campaña';
  for(const key of ['name','image_url','whatsapp','phone','website','contact_url'])form.elements[key].value=row?.[key]??'';
  for(const key of ['starts_at','ends_at'])form.elements[key].value=venueInput(row?.[key]);
  form.elements.enabled.checked=row?.enabled===true;
  el('commercialTerms').hidden=!commercialEnabled;
  const terms=row?.commercial;
  for(const [field,key] of Object.entries({package:'package_code',goal:'goal',interval:'interval_seconds',exposure:'exposure_seconds',priority:'priority'}))
   form.elements['commercial_'+field].value=terms?.[key]??'';
  if(!row)form.elements.starts_at.value=venueInput(new Date().toISOString());
  form.elements.category.value=row?.category??'Promoción';form.elements.position.value=row?.position??0;
  el('coverageRows').replaceChildren();
  for(const zone of row?.zones??[])addCoverage(zone);
  el('imageGuide').textContent=editorialKind==='carousel'
   ?'Imagen recomendada: 1500 × 500 px (3:1).':'Imagen recomendada: 1500 × 300 px (5:1).';
  el('carouselOptions').hidden=editorialKind!=='carousel';form.hidden=false;
 }
 function failStadium(){
  hide();el('logout').hidden=false;
  el('status').textContent='Operación no confirmada. Vuelve a consultar.';
 }
 async function reviewStadium(row,li,rows,scope){
  const stamp=++version;el('results').replaceChildren(li);
  const back=document.createElement('button');back.textContent='Volver al listado';
  back.onclick=()=>void load(scope);
  li.replaceChildren(back,document.createTextNode(String(row.name??'Estadio')+' · '+String(row.municipality??'')+' · '+String(row.address??'')));
  if(scope==='photos'){
   try{
    const photo=await access.stadiumPicture(row.id);
    if(stamp!==version)return;
    const img=document.createElement('img');
    img.alt='Fotografía del estadio';
    const publish=document.createElement('button');
    publish.textContent='Publicar foto';
    publish.disabled=true;
    const retain=document.createElement('button');
    const published=row.photo_status==='published';
    publish.hidden=published;
    retain.textContent=published?'Retirar foto publicada':'Mantener foto privada';
    async function decide(value){
     if(stamp!==version||!globalThis.confirm('¿Confirmar la decisión sobre esta foto?'))return;
     const operation=++version;
     publish.disabled=retain.disabled=true;
     try{
      await access.decideStadium(row.id,value);
      if(operation===version)await load(scope);
     }catch{if(operation===version){failStadium();}}
    }
    img.onload=()=>{if(stamp===version)publish.disabled=false;};
    img.onerror=()=>{if(stamp===version)li.append(' · Foto no verificada');};
    publish.onclick=()=>void decide(true);
    retain.onclick=()=>void decide(false);
    img.src='data:image/png;base64,'+photo;
    li.append(img,publish,retain);
   }catch{if(stamp===version)failStadium();}
   return;
  }
  const form=document.createElement('form');
  const fields=[
   ['name','Nombre',120],['address','Dirección',180],['municipality','Municipio',80],
   ['latitude','Latitud',90],['longitude','Longitud',180],
  ];
  for(const [key,label,limit] of fields){
   const wrapper=document.createElement('label');
   wrapper.textContent=label;
   const input=document.createElement('input');
   input.name=key;
   input.value=row[key]??'';
   input.required=key!=='address';
   if(key==='latitude'||key==='longitude'){
    input.type='number';input.min=-limit;input.max=limit;input.step='0.00001';
   }else input.maxLength=limit;
   wrapper.append(input);form.append(wrapper);
  }
  const save=document.createElement('button');save.textContent='Guardar cambios';
  form.append(save);
  form.onsubmit=async event=>{
   event.preventDefault();
   if(stamp!==version)return;
   const data=Object.fromEntries(new FormData(form));
   const operation=++version;
   save.disabled=true;
   try{
    await access.editStadium(row,data);
    if(operation===version)await load(scope);
   }catch(error){
    if(operation===version){
     await load(scope);
     if(version===operation+1)el('moduleStatus').textContent=error.message;
    }
   }
  };
  li.append(form);
  const targets=rows.filter(candidate=>candidate.id!==row.id);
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
     refreshAfterOperation(state);el('status').textContent='Unificación confirmada.';await load(scope);
    }catch{if(operation===version){hide();el('logout').hidden=false;el('status').textContent='Unificación no confirmada. Vuelve a consultar.';}}
   };
   li.append(label,merge);
  }
 }
 async function load(scope){
  rememberView();selectModule(scope);
  clearEditor();const stamp=++version;el('newCampaign').hidden=true;el('results').replaceChildren();
  try{
   const isEditorial=scope==='sponsors'||scope==='carousel';
   editorialKind=scope==='carousel'?'carousel':'campaign';
   const rows=scope==='carousel'?[]:await access.read(scope==='photos'?'stadiums':scope);
   if(stamp!==version)return;
   const items=isEditorial?await access.editorial('list',editorialKind):[];
   const commercial=isEditorial?await access.commercialReport():null;
   if(stamp!==version)return;
   commercialEnabled=commercial!==null;
   commercialReports=new Map((commercial??[]).map(row=>[row.id,row]));
   if(stamp!==version)return;
   el('newCampaign').hidden=!isEditorial;
   el('newCampaign').textContent=scope==='carousel'?'Nueva publicación':'Nueva campaña';
   const visibleRows=scope==='photos'?rows.filter(row=>row.has_photo===true):rows;
   for(const row of visibleRows){const li=document.createElement('li');li.textContent=String(row.name??'Sin nombre');
    if(scope==='sponsors'){
     const item=items.find(entry=>entry.campaign_id===row.id);
     const edit=document.createElement('button');
     edit.textContent='Editar';
     edit.onclick=()=>editCampaign(item?.draft??item?.live??row,item??null);
     li.append(' · ',campaignStatus(row),commercialSummary(item),' ',edit);
     if(item?.draft)appendDraft(li);
    }
    if(scope==='stadiums'||scope==='photos'){const review=document.createElement('button');review.textContent=scope==='photos'?'Revisar foto':'Editar estadio';review.onclick=()=>void reviewStadium(row,li,rows,scope);li.append(' · ',scope==='photos'?({private:'Privada',published:'Publicada'}[row.photo_status]??'Pendiente'):[row.municipality,row.province].filter(Boolean).join(', '),' ',review);}
    el('results').append(li);
   }
   for(const item of items.filter(i=>scope==='carousel'||!i.campaign_id)){
    const row=item.draft??item.live;if(!row)continue;
    const li=document.createElement('li');li.textContent=row.name+(item.live?' · '+campaignStatus(item.live):'');li.append(commercialSummary(item));if(item.draft)appendDraft(li);
    const edit=document.createElement('button');edit.textContent='Editar';edit.onclick=()=>editCampaign(row,item);
    li.append(' ',edit);el('results').append(li);
   }
   if(!el('results').children.length)el('moduleStatus').textContent='No hay registros para mostrar.';
   if(isEditorial)restoreEditor();
   restoreScroll(scope,stamp);
  }catch{if(stamp===version){hide();el('logout').hidden=false;el('status').textContent='Consulta no autorizada o no disponible.';}}
 }
 el('audience').onclick=()=>{
   if(busy||el('audience').hidden)return;
   rememberView();selectModule('audience');clearEditor();const stamp=++version;
   el('newCampaign').hidden=true;el('results').replaceChildren();
   mountAudience(el('results').parentElement,(...args)=>audienceAccess.audience(...args),()=>stamp===version&&view==='audience'&&Boolean(activePermissions));
  };
 for(const scope of ['sponsors','stadiums','photos','carousel'])el(scope).onclick=()=>{if(!busy)void load(scope);};
 el('archive').onclick=()=>{
  if(busy)return;
  rememberView();selectModule('archive');
  clearEditor();const stamp=++version;el('newCampaign').hidden=true;
  const item=document.createElement('li');
  const form=document.createElement('form');
  const label=document.createElement('label');label.textContent='Identificador del encuentro ';
  const identifier=document.createElement('input');identifier.required=true;identifier.maxLength=36;
  const search=document.createElement('button');search.textContent='Consultar';
  const detail=document.createElement('div');
  label.append(identifier);form.append(label,search);item.append(form,detail);el('results').replaceChildren(item);
  restoreScroll('archive',stamp);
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
 el('audit').onclick=async()=>{
  if(busy)return;
  rememberView();selectModule('audit');
  clearEditor();const stamp=++version;
  el('newCampaign').hidden=true;el('results').replaceChildren();
  try{
   const rows=await access.audit();
   if(stamp!==version)return;
   const when=new Intl.DateTimeFormat('es-DO',{dateStyle:'short',timeStyle:'short',timeZone:'America/Santo_Domingo'});
   const actions={sponsor_create:'Creación de campaña',sponsor_update:'Edición de campaña',
    editorial_publish:'Publicación editorial',stadium_approve:'Aprobación de estadio',
    stadium_private:'Estadio mantenido privado',stadium_edit:'Edición de estadio',stadium_merge:'Unificación de estadios',challenge_archive_request:'Solicitud de retiro',
    challenge_archive_approve:'Aprobación de retiro',challenge_archive_restore:'Restauración o cancelación'};
   for(const row of rows){
    const li=document.createElement('li');
    li.title=[row.target_id,row.destination_id].filter(Boolean).join(' → ');
    li.textContent=[actions[row.action],when.format(new Date(row.recorded_at)),row.object_name??row.target_id,row.destination_name??row.destination_id].filter(Boolean).join(' · ');
    el('results').append(li);
   }
   if(!rows.length)el('moduleStatus').textContent='No hay operaciones tuyas en los módulos autorizados.';
   restoreScroll('audit',stamp);
  }catch{if(stamp===version)el('moduleStatus').textContent='La consulta de auditoría no está disponible.';}
 };
 el('newCampaign').onclick=()=>editCampaign();
 el('cancelCampaign').onclick=()=>{
  if(busy||(dirty&&!confirmDiscard()))return;
  workspaces.delete(editorialKind);
  clearEditor();
 };
 function formContent(){
  const form=el('campaign');
  if(!form.reportValidity())throw Error('Revisa el formulario');
  const fields=Object.fromEntries(new FormData(form));
  const file=form.elements.image_file.files[0]??null;
  const raw=campaignInput({...fields,image_url:file?'https://preview.invalid/image':fields.image_url,
    enabled:form.elements.enabled.checked},editing);
  const validated=validateCampaign(raw);
  if(!validated.image_url)throw Error('Selecciona una imagen');
  const zones=coverage(coverageValues());
  const commercial=commercialEnabled?commercialTerms(fields):editing?.commercial??null;
  return {file,payload:{...(editorialKind==='carousel'?carouselContent(validated,fields):validated),zones,
    ...(commercial?{commercial}:{})}};
 }
 function preview(){
  resetPreview();
  let stamp=version;
  try{
   const {file,payload}=formContent();
   const size=profiles[el('adDevice').value];
   const carousel=editorialKind==='carousel';
   const box=el('adFrame');const generation=imageGeneration;
   const geo=carousel?carouselGeometry(size):bannerGeometry(size);
   box.style.width=geo.width+'px';
   box.style.aspectRatio=geo.width+'/'+geo.height;
   box.className=carousel?'carousel-preview':'banner-preview';
   const img=new Image();img.alt=payload.name;box.append(img);
   const destination=campaignClickDestination(payload);
   const link=el('adDestination');link.href=destination;
   el('adPreviewStatus').textContent='Cargando imagen…';el('adPreview').hidden=false;
   img.onload=()=>{
    if(generation!==imageGeneration)return;
    previewSignature=JSON.stringify(payload);previewFile=file;
    el('publishCampaign').disabled=false;
    el('adPreviewStatus').textContent='Imagen completa, sin recorte. Revisa tamaño, legibilidad y destino.';
   };
   img.onerror=()=>{if(generation===imageGeneration)el('adPreviewStatus').textContent='La imagen no se pudo cargar.';};
   if(file)imageUrl=URL.createObjectURL(file);
   img.src=imageUrl??payload.image_url;
  }catch(error){el('status').textContent=error.message;}
 }
 el('previewCampaign').onclick=preview;
 el('adDevice').onchange=preview;
 el('campaign').oninput=e=>{if(e.target.id!=='adDevice'){dirty=true;resetPreview();}};
 async function saveEditorial(publish){
  if(busy)return;
  let stamp=version;
  try{
   const {file,payload}=formContent();
   if(publish&&(previewSignature!==JSON.stringify(payload)||file!==previewFile))throw Error('Revisa la vista previa antes de publicar');
   if(publish&&!globalThis.confirm('¿Confirmar la publicación con el horario seleccionado?'))return;
   const kind=editorialKind, row=editing, item=draftItem;
   stamp=++version;busy=true;
   const form=el('campaign');
   const controls=[...form.querySelectorAll('button')];
   for(const button of controls)button.disabled=true;
   try{
    if(file)payload.image_url=await access.uploadAdImage(file);
    if(stamp!==version)return;
    draftItem=await access.editorial('draft',kind,item,{content:payload,
      campaign_id:kind==='campaign'?(item?.campaign_id??row?.id):null,
      base_revision:kind==='campaign'?(item?.base_revision??row?.revision):null});
    if(stamp!==version)return;
    if(publish)await access.editorial('publish',kind,draftItem);
    if(stamp===version){
     workspaces.delete(kind);dirty=false;
     form.hidden=true;
     await load(kind==='campaign'?'sponsors':'carousel');
     if(version===stamp+1)el('moduleStatus').textContent=publish?'Publicación confirmada.':'Borrador guardado.';
    }
   }finally{
    if(stamp===version){busy=false;controls.forEach(button=>button.disabled=false);resetPreview();}
   }
  }catch(error){if(stamp===version)el('status').textContent=error.message;}
 }
 el('saveDraft').onclick=()=>void saveEditorial(false);
 el('campaign').onsubmit=e=>{e.preventDefault();void saveEditorial(true);};
 function suspend(){
  if(!activePermissions)return;
  rememberView();
  suspended={key:sessionKey,permissions:activePermissions,scope:view};
  access.clear();version++;hide(true);
 }
 async function resume(){
  const previous=suspended;
  if(!previous||document.hidden)return;
  const stamp=++version;
  try{
   const state=await access.inspect();
   if(stamp!==version||document.hidden)return;
   const same=sameAuthorization(state,previous.key,previous.permissions);
   suspended=null;
   show(state,Boolean(same));
   if(same&&previous.scope&&!el(previous.scope).hidden)el(previous.scope).click();
  }catch{
   if(stamp===version){hide();el('logout').hidden=false;el('status').textContent='Acceso administrativo no confirmado.';}
  }
 }
 client.auth.onAuthStateChange((event,session)=>{
  if(!['SIGNED_IN','SIGNED_OUT','USER_UPDATED','TOKEN_REFRESHED','MFA_CHALLENGE_VERIFIED'].includes(event) ||
     access.keepEnrollment(event,session)) return;
  const incoming=enrollmentSessionKey(session);
  const previous=sessionKey??suspended?.key;
  if(event!=='SIGNED_OUT'&&incoming&&incoming===previous&&(activePermissions||suspended)){
   suspend();
   const stamp=version;
   setTimeout(()=>{if(stamp===version)void resume();},0);
   return;
  }
  if(event==='SIGNED_OUT'||(previous&&incoming!==previous))clearStoredSocialDraft();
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
    clearStoredSocialDraft();access.clear();version++;hide();el('logout').hidden=false;
    el('status').textContent='Acceso administrativo no confirmado.';
   }
  }finally{checking=false;}
 }
 globalThis.setInterval(()=>void recheck(),15000);
 document.addEventListener('visibilitychange',()=>{
  if(document.hidden){suspend();return;}
  if(suspended){void resume();return;}
  if(restoreOnReturn){restoreOnReturn=false;void run(()=>access.inspect());}
 });
 void run(()=>access.inspect());
}
