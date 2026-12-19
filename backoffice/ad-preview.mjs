export const profiles={Celular:360,Tablet:800,Horizontal:844};
export function bannerGeometry(width){
 return {width:Math.max(0,width),height:Math.max(52,Math.min(180,width/5))};
}
export function carouselGeometry(width){
 return {width:Math.max(0,width-32),height:Math.max(80,Math.min(240,(width-32)/3))};
}
export function campaignDestination(row){
 return row.contact_url||row.website||(row.whatsapp?'https://wa.me/'+row.whatsapp:
  row.phone?'tel:+'+row.phone:'');
}
export function campaignClickDestination(row){
 const destination=campaignDestination(row);
 try{
  const url=new URL(destination);
  if(url.protocol!=='https:'||url.username||url.password)return destination;
  if(!((url.hostname==='wa.me'&&/^\/[1-9]\d{7,14}\/?$/.test(url.pathname))||
      (url.hostname==='api.whatsapp.com'&&url.pathname==='/send'&&/^\+?[1-9]\d{7,14}$/.test(url.searchParams.get('phone')??''))))return destination;
  const previous=url.searchParams.get('text')??'';
  if(!previous.includes('Softball World Lineup (SWL)'))
   url.searchParams.set('text',previous.trim()?previous+'\nVi su publicidad en Softball World Lineup (SWL).':'¡Hola! Vi su publicidad en Softball World Lineup (SWL) y me gustaría conocer más sobre su oferta.');
  return url.toString();
 }catch{return destination;}
}
export function carouselContent(row,fields){
 const destination=campaignDestination(row);
 const position=Number(fields.position);
 if(!/^https:\/\//i.test(destination)||!Number.isInteger(position)||position<0||position>9999||
    !['Promoción','Novedad','Torneo','Comunicado'].includes(fields.category)) throw Error('Publicación inválida');
 return {...row,destination,position,category:fields.category};
}

export function campaignStatus(row,now=Date.now()){
 if(!row?.enabled)return 'Desactivada';
 if(Date.parse(row.ends_at)<=now)return 'Vencida';
 return Date.parse(row.starts_at)>now?'Programada':'Activa';
}
export function coverage(rows){
 if(rows.length>20)throw Error('Máximo 20 zonas');
 return rows.map(({level,province,municipality,sector,latitude,longitude,km})=>{
  if(level==='radius'){
   const inputs=[latitude,longitude,km];
   const [lat,lng,radius]=inputs.map(Number);
   if(inputs.some(value=>!String(value??'').trim())||!Number.isFinite(lat)||!Number.isFinite(lng)||
      !Number.isFinite(radius)||Math.abs(lat)>90||Math.abs(lng)>180||radius<=0||radius>500)
    throw Error('Revisa las coordenadas y el radio (hasta 500 km)');
   return {level,latitude:lat,longitude:lng,km:radius};
  }
  const labels={province:['province'],municipality:['province','municipality'],sector:['province','municipality','sector']};
  const values={province,municipality,sector};
  if(!Object.hasOwn(labels,level))throw Error('Tipo de zona inválido');
  const entries=labels[level].map(key=>[key,String(values[key]??'').trim()]);
  if(entries.some(([,value])=>!value||value.length>100))throw Error('Completa los nombres de la zona');
  return {level,...Object.fromEntries(entries)};
 });
}
