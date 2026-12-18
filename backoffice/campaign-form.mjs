// All campaign editing uses Dominican venue time (UTC-04:00), not browser time.
export function venueInput(value){
 if(!value)return '';
 const timestamp=Date.parse(value);
 return Number.isFinite(timestamp)?new Date(timestamp-4*3600000).toISOString().slice(0,16):'';
}
export function campaignInput(fields,row=null){
 const instant=value=>{
  if(!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(value))throw Error('Fecha inválida');
  const parsed=new Date(value+'-04:00');
  if(!Number.isFinite(+parsed)||venueInput(parsed.toISOString())!==value)throw Error('Fecha inválida');
  return parsed.toISOString();
 };
 return {...fields,starts_at:instant(fields.starts_at),ends_at:instant(fields.ends_at),team_id:row?.team_id??null};
}

export function commercialTerms(fields) {
 const values=[fields.commercial_package,fields.commercial_goal,fields.commercial_interval,
  fields.commercial_exposure,fields.commercial_priority];
 if(values.every(value=>!String(value??'').trim()))return null;
 const integer=(value,min,max,label)=>{
  if(!/^\d+$/.test(String(value??''))||Number(value)<min||Number(value)>max)
   throw Error(label+' fuera de rango');
  return Number(value);
 };
 const packageCode=String(fields.commercial_package??'').trim().toUpperCase();
 if(packageCode&&!/^[A-Z0-9-]{1,32}$/.test(packageCode))throw Error('Código de paquete inválido');
 return {
  package_code:packageCode,
  goal:integer(fields.commercial_goal,1,100000000,'Apariciones contratadas'),
  interval_seconds:integer(fields.commercial_interval,1,86400,'Intervalo por sesión'),
  exposure_seconds:integer(fields.commercial_exposure,2,30,'Exposición'),
  priority:integer(fields.commercial_priority,0,100,'Prioridad'),
 };
}
