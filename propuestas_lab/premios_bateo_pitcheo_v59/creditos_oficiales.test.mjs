import assert from 'node:assert/strict';
import { rankOfficialCredits } from './creditos_oficiales.mjs';

const batting = [1, 2, 3].map(gameId => ({
  playerId: 'bateador', gameId, teamId: 'equipo', status: 'OFFICIAL',
  ab: 3, h: 2, doubles: 0, triples: 0, hr: 1, bb: 1, sf: 0, rbi: 2, r: 1,
}));
const extra = { ...batting[0], gameId: 4, status: 'LIVE', hr: 100 };
const leader = rankOfficialCredits('batting', [...batting, extra]).ranked[0].candidate;
assert.equal(leader.games, 3);
assert.equal(leader.onBase, .75);
assert.equal(leader.slugging, 5 / 3);
assert.throws(() => rankOfficialCredits('batting', [...batting, batting[0]]), /duplicado/);
assert.equal(rankOfficialCredits('batting', batting.map(row => ({ ...row, rbi: null }))).pending.length, 1);
assert.deepEqual(rankOfficialCredits('batting', batting.map(row => ({ ...row, ab: null }))).unverifiedParticipation, ['bateador']);

const pitching = [1, 2, 3].map(gameId => ({
  playerId: 'pitcher', gameId, teamId: 'equipo', status: 'OFFICIAL',
  outs: 9, hits: 2, walks: 1, strikeouts: 3, earnedRuns: 1,
}));
const result = rankOfficialCredits('pitching', pitching, { inningsForEra: 7 }).ranked[0].candidate;
assert.equal(result.era, 7 / 3);
assert.equal(result.whip, 1);
assert.equal(rankOfficialCredits('pitching', pitching.map(row => ({ ...row, earnedRuns: null })), { inningsForEra: 7 }).pending.length, 1);
