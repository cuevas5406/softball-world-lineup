let bridge;
function defaultAccumulator(){
 bridge??=new Promise((resolve,reject)=>{
  if(typeof globalThis.swlNewPitchingRanking==='function')return resolve(globalThis.swlNewPitchingRanking);
  const script=document.createElement('script');
  script.src=new URL('./live-ranking-bridge.js',import.meta.url).href;
  script.onload=()=>typeof globalThis.swlNewPitchingRanking==='function'
   ?resolve(globalThis.swlNewPitchingRanking):reject(Error('Proyección no disponible'));
  script.onerror=()=>reject(Error('Proyección no disponible'));
  document.head.append(script);
 }).catch(error=>{bridge=null;throw error;});
 return bridge.then(factory=>factory());
}
export async function readLiveRanking(client,filters,limit,{active=()=>true,newAccumulator=defaultAccumulator}={}){
 if(![5,10,20,50,100].includes(limit))throw Error('Límite inválido');
 const {p_award,...scope}=filters;
 const check=()=>{if(!active())throw Error('Consulta cancelada');};
 const rpc=async(name,params)=>{
  check();
  const result=await client.rpc(name,params);
  check();
  if(result.error)throw result.error;
  return result.data;
 };
 if(p_award==='BATTING'){
  const result=await rpc('swl_v59_live_batting_top',{...scope,p_limit:limit});
  if(result?.state!=='LIVE'||!Array.isArray(result.positions))throw Error('Clasificación inválida');
  return result;
 }
 if(p_award!=='PITCHING')throw Error('Disciplina inválida');
 const accumulator=await newAccumulator();
 let snapshot=null,beforeDate=null,beforeId=null;
 const cursors=new Set();
 while(true){
  const page=await rpc('swl_v59_live_pitching_page',{
   ...scope,p_before_date:beforeDate,p_before_id:beforeId,p_snapshot:snapshot
  });
  if(typeof page?.snapshot!=='string'||!page.snapshot||
   (snapshot!==null&&page.snapshot!==snapshot)||
   !Array.isArray(page.players)||!Array.isArray(page.games)||
   (beforeId!==null&&!page.games.length))throw Error('Proyección incompleta; actualiza');
  snapshot=page.snapshot;
  if(accumulator(JSON.stringify({page}))!=='OK')throw Error('Proyección inválida');
  if(page.next===null)break;
  if(!page.games.length||typeof page.next?.date!=='string'||typeof page.next?.id!=='string')
   throw Error('Cursor inválido');
  beforeDate=page.next.date;beforeId=page.next.id;
  const key=JSON.stringify([beforeDate,beforeId]);
  if(cursors.has(key))throw Error('Cursor repetido');
  cursors.add(key);
 }
 check();
 const result=JSON.parse(accumulator(JSON.stringify({limit})));
 if(result?.state!=='LIVE'||!Array.isArray(result.positions))throw Error('Clasificación inválida');
 return result;
}
