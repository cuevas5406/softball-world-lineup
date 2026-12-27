import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import {
  preparePitchingPublication, preparePitchingPublicationFromPages, rankPitchingPeriod,
} from './pitcheo_periodo.mjs';

function snapshot(id, pitcher, team, createdAt, {
  homer = false, missingStrikeout = false, status = 'OFFICIAL',
} = {}) {
  const game = {
    id, status, created_at: createdAt, version: 10, inning: 3,
    home_team_id: team, away_team_id: 'visitante',
    home_runs: 0, away_runs: homer ? 1 : 0,
    home_innings: [0, 0, 0], away_innings: [homer ? 1 : 0, 0, 0],
  };
  const play = (version, inning, event_type, event_data) =>
    ({ version, inning, event_type, event_data, batting_team_id: 'visitante' });
  const pitch = (version, outs, hits, strikeouts) => ({
    version, pitcher_id: pitcher, outs, hits, walks: 0,
    ...(strikeouts == null ? {} : { strikes_out: strikeouts }),
  });
  const events = [];
  const pitches = [];
  if (homer) {
    events.push(play(1, 1, 'HIT', {
      batter_id: 'corredor', batter_base: 4, runs: 1, scoring_player_ids: ['corredor'],
    }));
    pitches.push(pitch(1, 0, 1, 0));
  }
  for (let i = 0; i < 9; i++) {
    const version = i + 2;
    const strikeout = !homer && i < 3;
    events.push(play(version, 1 + Math.floor(i / 3), strikeout ? 'STRIKE' : 'OUT', {
      batter_id: 'b' + i, plate_appearance_completed: true,
    }));
    pitches.push(pitch(version, 1, 0, strikeout ? (missingStrikeout ? null : 1) : 0));
  }
  return { game, events, pitches };
}

const march = ['2026-03-01T04:00:00Z', '2026-03-15T08:00:00Z', '2026-04-01T03:59:59Z'];
const april = '2026-04-01T04:00:00Z';
const snapshots = march.flatMap((date, i) => [
  snapshot('a' + i, 'A', 'tamboril', date),
  snapshot('b' + i, 'B', 'licey', date, { homer: true }),
  snapshot('c' + i, 'C', 'tamboril', date, { missingStrikeout: i === 0 }),
  snapshot('hidden' + i, 'privado', 'tamboril', date),
]);
snapshots.push(snapshot('a4', 'A', 'sdo', april));
snapshots.push(snapshot('live', 'A', 'tamboril', march[0], { status: 'IN_PROGRESS' }));

const script = fileURLToPath(new URL('./proyectar_pitcheo.dart', import.meta.url));
function project(games) {
  const page = { games, teams: [], certifiedPlayerIds: [], next: null };
  return JSON.parse(execFileSync('dart', [script], {
    input: JSON.stringify(page, null, 2), encoding: 'utf8', timeout: 30000,
  }));
}
const projection = project(snapshots);
const teams = new Map([
  ['tamboril', { province: 'Santiago', municipality: 'Tamboril' }],
  ['licey', { province: 'Santiago', municipality: 'Licey' }],
  ['sdo', { province: 'Santo Domingo Oeste', municipality: 'Santo Domingo Oeste' }],
]);
const filters = {
  year: 2026, month: 3, teams,
  catalog: [...teams.values(), { province: 'Santo Domingo', municipality: 'Santo Domingo Oeste' }],
  certifiedPlayerIds: new Set(['A', 'B', 'C']),
};

test('Box Score oficial alimenta el puntaje de marzo en hora dominicana', () => {
  assert.equal(projection.inningsForEra, 6);
  assert.ok(projection.credits.every(row => row.status === 'OFFICIAL'));
  const national = rankPitchingPeriod(projection, filters);
  assert.deepEqual(national.ranked.map(row => [row.candidate.id, row.score]), [['A', 92.5], ['B', 7.5]]);
  assert.equal(national.ranked[1].candidate.era, 2);
  assert.deepEqual(national.pending.map(row => row.id), ['C']);
});

test('El municipio es opcional y el año acumula créditos de varias zonas', () => {
  const province = rankPitchingPeriod(projection, { ...filters, province: 'Santiago' });
  const municipality = rankPitchingPeriod(projection, {
    ...filters, province: 'Santiago', municipality: 'Tamboril',
  });
  assert.equal(province.ranked.length, 2);
  assert.deepEqual(municipality.ranked.map(row => row.candidate.id), ['A']);
  assert.equal(municipality.ranked[0].candidate.outs, 27);
  const annual = rankPitchingPeriod(projection, { ...filters, month: null });
  assert.equal(annual.ranked[0].candidate.outs, 36);
  const other = rankPitchingPeriod(projection, {
    ...filters, month: 4, province: 'Santo Domingo', municipality: 'Santo Domingo Oeste',
  });
  assert.deepEqual(other.ranked, []);
  assert.equal(projection.credits.find(row => row.gameId === 'a4').outs, 9);
  assert.throws(() => rankPitchingPeriod(projection, {
    ...filters, province: 'Santiago', municipality: 'Santo Domingo Oeste',
  }), /Ubicación inválida/);
});

test('La página de partidos aporta evidencia separada al cálculo de limpias', () => {
  const fixture = snapshot('evidencia', 'A', 'tamboril', march[0]);
  fixture.game.away_runs = 2;
  fixture.game.away_innings = [2, 0, 0];
  fixture.game.swl_cl_capture_enabled = true;
  const base = {
    batting_team_id: 'visitante', inning: 1, is_top: true,
  };
  fixture.events = [
    { ...base, version: 1, event_type: 'OUT', event_data: { batter_id: 'b1', outs_added: 1 } },
    { ...base, version: 2, event_type: 'OUT', event_data: { batter_id: 'b2', outs_added: 1 } },
    { ...base, version: 3, event_type: 'ERROR',
      event_data: { batter_id: 'r1', batter_base: 1, outs_added: 0 } },
    { ...base, version: 4, event_type: 'HIT', event_data: {
      batter_id: 'homer', batter_base: 4, runs: 2, scoring_player_ids: ['r1', 'homer'],
    } },
    { ...base, version: 5, event_type: 'OUT', event_data: { batter_id: 'b3', outs_added: 1 } },
  ];
  fixture.pitches = [1, 2, 3, 4, 5].map(version => ({
    version, pitcher_id: 'A', outs: [3, 4].includes(version) ? 0 : 1,
    hits: version === 4 ? 1 : 0, walks: 0, strikes_out: 0,
  }));
  fixture.evidence = [{ version: 3, sources: { 0: 'r1' }, facts: { 0: 'OUT' } }];
  const [record] = project([fixture]).credits;
  assert.equal(record.outs, 3);
  assert.equal(record.earnedRuns, 0);
});

test('La publicación de pitcheo conserva el período, los créditos y la cobertura', () => {
  const publication = preparePitchingPublication(projection, {
    ...filters, month: null, province: 'Santiago', municipality: 'Tamboril',
  }, { publicationId: 'synthetic-publication', state: 'PROVISIONAL', rulesVersion: 'sintetica-1' });
  assert.equal(publication.p_period, 'YEAR');
  assert.equal(publication.p_start, '2026-01-01');
  assert.equal(publication.p_municipality, 'Tamboril');
  assert.equal(publication.p_pending_count, 1);
  assert.equal(publication.p_positions.length, 1);
  assert.deepEqual(publication.p_positions[0], {
    playerId: 'A', place: 1, score: 100,
    stats: { games: 3, era: 0, whip: 0, outs: 27, hitsAllowed: 0, walks: 0, strikeouts: 9, earnedRuns: 0 },
  });
});

const batchPublication = { publicationId: 'synthetic-pages', state: 'PROVISIONAL', rulesVersion: 'sintetica-1' };
const official = snapshots.filter(snapshot =>
  snapshot.game.status === 'OFFICIAL' && march.includes(snapshot.game.created_at));
official.sort((left, right) =>
  right.game.created_at.localeCompare(left.game.created_at) || right.game.id.localeCompare(left.game.id));

function pageAt(start) {
  const games = official.slice(start, start + 5);
  const last = games.at(-1)?.game;
  return {
    games, teams: [...teams].map(([id, location]) => ({ id, ...location })),
    certifiedPlayerIds: ['A', 'B', 'C'],
    next: start + 5 < official.length ? { id: last.id, date: last.created_at } : null,
  };
}

test('La publicación calcula los puestos después de reunir todas las páginas', async () => {
  const requests = [];
  const fromPages = await preparePitchingPublicationFromPages(
    params => {
      const index = requests.length * 5;
      requests.push(params);
      return pageAt(index);
    },
    page => project(page.games),
    filters, batchPublication,
  );
  assert.deepEqual(fromPages, preparePitchingPublication(projection, filters, batchPublication));
  assert.equal(requests.length, 3);
  assert.deepEqual(requests[0], {
    p_start: '2026-03-01', p_period: 'MONTH', p_before_date: null, p_before_id: null,
  });
  assert.equal(requests[1].p_before_id, official[4].game.id);
  assert.equal(requests[2].p_before_date, official[9].game.created_at);
});

test('Una página incompleta o repetida impide preparar la publicación', async () => {
  const incomplete = { ...pageAt(0) };
  delete incomplete.next;
  const projector = () => ({ inningsForEra: 6, credits: [], pendingTeamGames: [] });
  await assert.rejects(
    preparePitchingPublicationFromPages(() => incomplete, projector, filters, batchPublication),
    /Página de pitcheo incompleta/,
  );

  await assert.rejects(
    preparePitchingPublicationFromPages(
      params => params.p_before_id ? { ...pageAt(0), games: [], next: null } : pageAt(0),
      projector, filters, batchPublication,
    ), /Página de pitcheo incompleta/,
  );

  const repeated = pageAt(0);
  await assert.rejects(
    preparePitchingPublicationFromPages(() => repeated, projector, filters, batchPublication),
    /Partido repetido/,
  );

  const incorrectCursor = { ...pageAt(0), next: { id: 'ghost', date: official[0].game.created_at } };
  await assert.rejects(
    preparePitchingPublicationFromPages(() => incorrectCursor, projector, filters, batchPublication),
    /Cursor de pitcheo inválido/,
  );
});

test('Las jugadas sin lanzador identificado siguen pendientes dentro de su zona', async () => {
  const missing = snapshot('sin-atribucion', 'B', 'licey', march[0]);
  missing.pitches = [];
  const projected = project([missing]);
  assert.deepEqual(projected.credits, []);
  assert.deepEqual(projected.pendingTeamGames, [
    { gameId: 'sin-atribucion', teamId: 'licey', status: 'OFFICIAL', createdAt: march[0] },
  ]);

  const batch = opts => preparePitchingPublicationFromPages(
    () => ({
      games: [missing], teams: [{ id: 'licey', ...teams.get('licey') }],
      certifiedPlayerIds: ['B'], next: null,
    }),
    page => project(page.games), opts, batchPublication,
  );
  const province = await batch({ ...filters, province: 'Santiago' });
  assert.equal(province.p_pending_count, 1);
  assert.deepEqual(province.p_positions, []);
  const other = await batch({ ...filters, province: 'Santiago', municipality: 'Tamboril' });
  assert.equal(other.p_pending_count, 0);
});
