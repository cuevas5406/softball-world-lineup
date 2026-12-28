import { test } from 'node:test';
import assert from 'node:assert/strict';
import { runPitchingPilot } from './piloto_pitcheo.mjs';

const date='2026-12-10T18:00:00Z';
const games=[1,2,3].map(n=>({game:{id:'g'+n,status:'OFFICIAL',created_at:date,home_team_id:'t',away_team_id:'v'}}));
const page={games,teams:[{id:'t',province:'Santiago',municipality:'Tamboril'}],certifiedPlayerIds:['A'],next:null};
const projectPage=page=>({inningsForEra:6,pendingTeamGames:[],credits:page.games.map(({game})=>({gameId:game.id,playerId:'A',teamId:'t',status:'OFFICIAL',createdAt:date,outs:9,hits:0,walks:0,strikeouts:3,earnedRuns:0}))});
const args={year:2026,month:12,publicationId:'12345678-1234-1234-1234-123456789abc',rulesVersion:'candidate-test',projectPage};
test('Preview reads one repeatable snapshot and never publishes',async()=>{
  const result=await runPitchingPilot({...args,transaction:async(opts,run)=>{
    assert.deepEqual(opts,{readOnly:true,isolation:'repeatable read'});
    return run({readPage:async()=>page,publishProvisional:()=>assert.fail('must not publish')});
  }});
  assert.equal(result.classified,1);assert.equal(result.playerCount,1);assert.equal(result.revision,null);
  assert.match(result.payloadSha256,/^[a-f0-9]{64}$/);
  assert.equal(Object.hasOwn(result,'positions'),false);
});
test('Publication is explicitly provisional and requires authorization',async()=>{
  await assert.rejects(runPitchingPilot({...args,mode:'publish-provisional',transaction:()=>assert.fail('no transaction')}),/no autorizada/);
  await assert.rejects(runPitchingPilot({...args,mode:'official',transaction:()=>assert.fail('no transaction')}),/Modo/);
  const result=await runPitchingPilot({...args,mode:'publish-provisional',authorization:true,transaction:async(opts,run)=>{
    assert.deepEqual(opts,{readOnly:false,isolation:'repeatable read'});
    return run({readPage:async()=>page,publishProvisional:async p=>{
      assert.equal(p.p_state,'PROVISIONAL');assert.equal(p.p_award,'PITCHING');assert.equal(p.p_province,null);assert.equal(p.p_positions[0].stats.earnedRuns,0);return 1;
    }});
  }});
  assert.equal(result.revision,1);
});
