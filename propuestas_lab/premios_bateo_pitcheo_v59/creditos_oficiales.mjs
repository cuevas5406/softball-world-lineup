import { rankCandidates } from './puntaje.mjs';

const fields = {
  batting: ['ab', 'h', 'doubles', 'triples', 'hr', 'bb', 'sf', 'rbi', 'r'],
  pitching: ['outs', 'hits', 'walks', 'strikeouts', 'earnedRuns'],
};

function sumCredits(rows, key) {
  if (rows.some(row => !Number.isSafeInteger(row[key]) || row[key] < 0)) return null;
  return rows.reduce((total, row) => total + row[key], 0);
}

export function aggregateOfficialCredits(award, credits, { inningsForEra } = {}) {
  if (!Object.hasOwn(fields, award)) throw new RangeError('Premio desconocido');
  if (award === 'pitching' && (!Number.isSafeInteger(inningsForEra) || inningsForEra <= 0)) {
    throw new RangeError('Se requiere la base de entradas para efectividad');
  }

  const players = new Map();
  for (const row of credits) {
    if (row.status !== 'OFFICIAL') continue;
    if (!row.playerId || !row.gameId || !row.teamId) throw new TypeError('Crédito sin identidad');
    if (!players.has(row.playerId)) players.set(row.playerId, []);
    const rows = players.get(row.playerId);
    if (rows.some(saved => saved.gameId === row.gameId && saved.teamId === row.teamId)) {
      throw new RangeError('Crédito de partido y equipo duplicado');
    }
    rows.push(row);
  }

  const candidates = [];
  const comparison = [];
  const unverifiedParticipation = [];
  for (const [id, rows] of players) {
    const totals = Object.fromEntries(fields[award].map(key => [key, sumCredits(rows, key)]));
    if (award === 'batting') {
      const { ab, h, doubles, triples, hr, bb, sf, rbi, r } = totals;
      if ([ab, bb, sf].includes(null)) {
        unverifiedParticipation.push(id);
        continue;
      }
      const appearances = ab + bb + sf;
      const games = new Set(rows.filter(row => row.ab + row.bb + row.sf > 0).map(row => row.gameId)).size;
      candidates.push({ id, games, appearances, totals,
        onBase: h === null || !appearances ? null : (h + bb) / appearances,
        slugging: [h, doubles, triples, hr].includes(null) || !ab
          ? null : (h + doubles + 2 * triples + 3 * hr) / ab,
        rbiPerAppearance: rbi === null || !appearances ? null : rbi / appearances,
        runsPerAppearance: r === null || !appearances ? null : r / appearances,
      });
    } else {
      const { outs, earnedRuns, hits, walks, strikeouts } = totals;
      const games = new Set(rows.map(row => row.gameId)).size;
      const candidate = { id, games, outs, totals,
        era: earnedRuns === null || !outs ? null : earnedRuns * 3 * inningsForEra / outs,
        whip: hits === null || walks === null || !outs ? null : (hits + walks) * 3 / outs,
        strikeoutsPerInning: strikeouts === null || !outs ? null : strikeouts * 3 / outs,
      };
      comparison.push(candidate);
      if (outs === null) {
        unverifiedParticipation.push(id);
        continue;
      }
      candidates.push(candidate);
    }
  }
  return { candidates, comparison, unverifiedParticipation };
}

export function rankOfficialCredits(award, credits, options) {
  const { candidates, unverifiedParticipation } = aggregateOfficialCredits(award, credits, options);
  return { ...rankCandidates(award, candidates), unverifiedParticipation };
}
