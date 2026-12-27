import assert from 'node:assert/strict';
import { rankCandidates } from './puntaje.mjs';

const a = { id: 'A', games: 4, appearances: 10, onBase: .5, slugging: .65, rbiPerAppearance: .2, runsPerAppearance: .3 };
const tied = { ...a, id: 'B' };
const lower = { ...a, id: 'C', onBase: .39, slugging: .45, rbiPerAppearance: .1, runsPerAppearance: .15 };
const incomplete = { ...a, id: 'D', runsPerAppearance: null };
const ineligible = { ...a, id: 'E', appearances: 9 };
const batting = rankCandidates('batting', [lower, tied, incomplete, a, ineligible]);
assert.deepEqual(batting.ranked.map(row => [row.place, row.score]), [[1, 75], [1, 75], [3, 0]]);
assert.deepEqual(batting.pending.map(row => row.id), ['D']);

const p = { games: 3, outs: 30, era: 2.8, whip: 1.1, strikeoutsPerInning: .8 };
const q = { games: 3, outs: 27, era: 4.1, whip: 1.4, strikeoutsPerInning: .7 };
assert.deepEqual(rankCandidates('pitching', [q, p]).ranked.map(row => row.score), [100, 0]);
assert.equal(rankCandidates('pitching', [p]).ranked[0].score, 100);
assert.equal(rankCandidates('pitching', [{ ...p, era: null }]).pending.length, 1);
assert.deepEqual(rankCandidates('pitching', []).ranked, []);
assert.throws(() => rankCandidates('defense', []), RangeError);
