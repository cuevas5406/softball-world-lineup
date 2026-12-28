import assert from 'node:assert/strict';
import { test } from 'node:test';
import { preparePitchingComparison, preparePitchingComparisonFromPages, preparePitchingPublication } from './pitcheo_periodo.mjs';

const date = '2026-12-10T18:00:00Z';
const teams = new Map([['t', {province:'Santiago', municipality:'Tamboril'}]]);
const filters = {year:2026, month:12, teams, catalog:[...teams.values()], certifiedPlayerIds:new Set(['A','B','C','D'])};
const row = (playerId, gameId, stats) => ({playerId,gameId,teamId:'t',status:'OFFICIAL',createdAt:date,outs:9,hits:2,walks:1,strikeouts:3,earnedRuns:0,...stats});
const projection = {inningsForEra:6, pendingTeamGames:[], credits:[
  ...[1,2,3].map(n=>row('A','a'+n,{})),
  row('B','b',{outs:17,earnedRuns:2}),
  row('C','c',{outs:null,earnedRuns:0}),
  row('D','d',{earnedRuns:null}),
  row('private','p',{}),
  row('A','live',{status:'LIVE',earnedRuns:99}),
]};
test('Comparison shares the award statistics, including noneligible and incomplete pitchers',()=>{
  const result=preparePitchingComparison(projection,filters);
  assert.deepEqual(result.rows.map(r=>r.playerId),['A','B','C','D']);
  const [a,b,c,d]=result.rows.map(r=>r.stats);
  assert.deepEqual(a,{games:3,era:0,whip:1,outs:27,hitsAllowed:6,walks:3,strikeouts:9,earnedRuns:0});
  assert.equal(b.era,36/17);assert.equal(b.whip,9/17);assert.equal(b.outs,17);
  assert.equal(c.era,null);assert.equal(c.whip,null);assert.equal(c.earnedRuns,0);
  assert.equal(d.era,null);assert.equal(d.earnedRuns,null);assert.equal(d.whip,1);
  const publication=preparePitchingPublication(projection,filters,{publicationId:'synthetic',state:'PROVISIONAL',rulesVersion:'test'});
  assert.deepEqual(publication.p_positions.map(r=>r.playerId),['A']);
  assert.deepEqual(publication.p_positions[0].stats,a);
});
test('Comparison uses the same strict paginated source, filters and coverage',async()=>{
  const credits=projection.credits.filter(r=>r.status==='OFFICIAL');
  const page={games:credits.map(r=>({game:{id:r.gameId,status:'OFFICIAL',created_at:date,home_team_id:'t',away_team_id:'other'}})),teams:[{id:'t',...teams.get('t')}],certifiedPlayerIds:[...filters.certifiedPlayerIds],next:null};
  const result=await preparePitchingComparisonFromPages(()=>page,()=>({...projection,credits}),filters);
  assert.deepEqual(result,preparePitchingComparison(projection,filters));
  await assert.rejects(preparePitchingComparisonFromPages(()=>({...page,next:{id:'bad',date}}),()=>projection,filters),/Cursor/);
  const pending={...projection,pendingTeamGames:[{gameId:'a1',teamId:'t',status:'OFFICIAL',createdAt:date}]};
  assert.equal(preparePitchingComparison(pending,filters).pendingTeamGames,1);
});
