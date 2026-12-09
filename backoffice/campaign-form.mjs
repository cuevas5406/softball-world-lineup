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
