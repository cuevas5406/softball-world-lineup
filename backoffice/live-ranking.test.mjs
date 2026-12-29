import test from 'node:test';
import assert from 'node:assert/strict';
import {readLiveRanking} from './live-ranking.mjs';
const filters={p_start:'2026-01-01',p_period:'YEAR',p_award:'BATTING',p_province:'Santo Domingo',p_municipality:'Santo Domingo Este',p_sector:'sector a'};
test('bateo usa filtros y límite exactos, no una publicación',async()=>{
 const res=await readLiveRanking({rpc:async(name,p)=>{
  assert.equal(name,'swl_v59_live_batting_top');
  const {p_award,...scope}=filters;
  assert.deepEqual(p,{...scope,p_limit:20});
  return {data:{state:'LIVE',positions:[]}};
 }},filters,20);
 assert.equal(res.state,'LIVE');
});
test('pitcheo usa páginas consistentes y el acumulador común',async()=>{
 const pages=[];let calls=0;
 const res=await readLiveRanking({rpc:async(name,p)=>{
  assert.equal(name,'swl_v59_live_pitching_page');
  assert.equal(p.p_sector,'sector a');
  assert.equal(p.p_snapshot,calls===0?null:'snapshot');
  calls++;
  return {data:{snapshot:'snapshot',games:[{id:calls}],players:[],next:calls===1?{date:'2026-01-02',id:'a'}:null}};
 }},{...filters,p_award:'PITCHING'},50,{newAccumulator:async()=>raw=>{
  const cmd=JSON.parse(raw);if(cmd.page){pages.push(cmd.page);return 'OK';}
  assert.equal(cmd.limit,50);return JSON.stringify({state:'LIVE',positions:[]});
 }});
 assert.equal(pages.length,2);assert.equal(res.state,'LIVE');
});
test('rechaza cambio de instantánea y consulta cancelada',async()=>{
 let calls=0;
 const client={rpc:async()=>({data:{snapshot:String(++calls),games:[{}],players:[],next:{date:'d',id:'i'}}})};
 await assert.rejects(readLiveRanking(client,{...filters,p_award:'PITCHING'},5,{newAccumulator:async()=>()=> 'OK'}),/incompleta/);
 await assert.rejects(readLiveRanking(client,filters,5,{active:()=>false}),/cancelada/);
});
