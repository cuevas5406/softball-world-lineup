import { aggregateOfficialCredits } from './creditos_oficiales.mjs';
import { rankCandidates } from './puntaje.mjs';

const santoDomingoCalendar = new Intl.DateTimeFormat('en', {
  timeZone: 'America/Santo_Domingo',
  calendar: 'gregory',
  year: 'numeric',
  month: 'numeric',
});

function normalizeProvince(label) {
  const province = label?.trim().toLowerCase();
  return province === 'santo domingo oeste' ? 'santo domingo' : province;
}

// Entradas internas del piloto. El catálogo y las autorizaciones se obtienen
// del servidor antes de llamar a este cálculo; no provienen del formulario.
function validatePeriod(year, month) {
  if (!Number.isInteger(year) || year < 1 || year > 9999 ||
      (month !== null && (!Number.isInteger(month) || month < 1 || month > 12))) {
    throw new RangeError('Período inválido');
  }
}

function collectPitchingPeriod(projection, {
  year, month = null, province = null, municipality = null,
  teams, catalog, certifiedPlayerIds,
}) {
  validatePeriod(year, month);

  const provinceKey = normalizeProvince(province);
  if ((province !== null || municipality !== null) && !catalog.some(location =>
    normalizeProvince(location.province) === provinceKey &&
    (municipality === null || location.municipality === municipality))) {
    throw new RangeError('Ubicación inválida');
  }

  if (!Array.isArray(projection.pendingTeamGames)) throw new TypeError('Falta la cobertura de pitcheo');

  const inScope = row => {
    if (row.status !== 'OFFICIAL') return false;
    const team = teams.get(row.teamId);
    if (province !== null && normalizeProvince(team?.province) !== provinceKey) return false;
    if (municipality !== null && team?.municipality !== municipality) return false;

    if (typeof row.createdAt !== 'string' || !/(Z|[+-]\d{2}:\d{2})$/.test(row.createdAt)) {
      throw new TypeError('Fecha oficial sin zona horaria');
    }
    const date = new Date(row.createdAt);
    if (Number.isNaN(date.valueOf())) throw new TypeError('Fecha oficial inválida');
    const parts = santoDomingoCalendar.formatToParts(date);
    return Number(parts.find(part => part.type === 'year').value) === year &&
      (month === null || Number(parts.find(part => part.type === 'month').value) === month);
  };
  const credits = projection.credits.filter(row => certifiedPlayerIds.has(row.playerId) && inScope(row));
  const pendingTeamGames = new Set(projection.pendingTeamGames.filter(inScope)
    .map(row => JSON.stringify([row.gameId, row.teamId])));
  return {
    ...aggregateOfficialCredits('pitching', credits, { inningsForEra: projection.inningsForEra }),
    pendingTeamGames: pendingTeamGames.size,
  };
}

export function rankPitchingPeriod(projection, filters) {
  const { candidates, unverifiedParticipation, pendingTeamGames } = collectPitchingPeriod(projection, filters);
  return { ...rankCandidates('pitching', candidates), unverifiedParticipation, pendingTeamGames };
}

function pitchingStats(candidate) {
  return {
    games: candidate.games, era: candidate.era, whip: candidate.whip,
    outs: candidate.outs, hitsAllowed: candidate.totals.hits, walks: candidate.totals.walks,
    strikeouts: candidate.totals.strikeouts, earnedRuns: candidate.totals.earnedRuns,
  };
}

// Internal comparison: all certified pitchers in scope, even below the award
// threshold or with unknown participation. No publication or official winner.
export function preparePitchingComparison(projection, filters) {
  const { comparison, pendingTeamGames } = collectPitchingPeriod(projection, filters);
  return {
    pendingTeamGames,
    rows: comparison.map(candidate => ({ playerId: candidate.id, stats: pitchingStats(candidate) })),
  };
}

export function preparePitchingPublication(projection, filters, { publicationId, state, rulesVersion }) {
  const result = rankPitchingPeriod(projection, filters);
  return {
    p_publication_id: publicationId,
    ...pitchingPeriodParams(filters),
    p_award: 'PITCHING',
    p_province: filters.province ?? null,
    p_municipality: filters.municipality ?? null,
    p_state: state,
    p_rules_version: rulesVersion,
    p_pending_count: result.pending.length + result.unverifiedParticipation.length + result.pendingTeamGames,
    p_positions: result.ranked.map(({ candidate, place, score }) => ({
      playerId: candidate.id, place, score,
      stats: pitchingStats(candidate),
    })),
  };
}

function pitchingPeriodParams({ year, month = null }) {
  const calendarYear = String(year).padStart(4, '0');
  const calendarMonth = String(month ?? 1).padStart(2, '0');
  return {
    p_start: `${calendarYear}-${calendarMonth}-01`,
    p_period: month === null ? 'YEAR' : 'MONTH',
  };
}

// El proceso interno debe leer las páginas dentro de la misma transacción de
// lectura. Aquí se prepara el resultado completo para el publicador, sin escribir.
async function collectPitchingPages(readPage, projectPage, filters) {
  validatePeriod(filters.year, filters.month ?? null);
  const period = pitchingPeriodParams(filters);
  const seenGames = new Set();
  const seenCursors = new Set();
  const certifiedPlayerIds = new Set();
  const teams = new Map();
  const credits = [];
  const pendingTeamGames = [];
  let inningsForEra;
  let cursor = null;

  do {
    const page = await readPage({
      ...period,
      p_before_date: cursor?.date ?? null,
      p_before_id: cursor?.id ?? null,
    });
    if (!page || !Array.isArray(page.games) || !Array.isArray(page.teams) ||
        !Array.isArray(page.certifiedPlayerIds) || !Object.hasOwn(page, 'next') ||
        cursor !== null && page.games.length === 0) {
      throw new TypeError('Página de pitcheo incompleta');
    }

    const pageGames = new Map();
    for (const { game } of page.games) {
      if (!game?.id || game.status !== 'OFFICIAL' || seenGames.has(game.id)) {
        throw new RangeError('Partido repetido o ajeno a la fuente oficial');
      }
      seenGames.add(game.id);
      pageGames.set(game.id, game);
    }
    if (page.next !== null) {
      const finalGame = page.games.at(-1)?.game;
      const key = JSON.stringify([page.next?.date, page.next?.id]);
      if (!finalGame || page.next?.id !== finalGame.id ||
          page.next?.date !== finalGame.created_at || seenCursors.has(key)) {
        throw new RangeError('Cursor de pitcheo inválido');
      }
      seenCursors.add(key);
    }
    for (const { id, province, municipality } of page.teams) {
      const known = teams.get(id);
      if (!id || known && (known.province !== province || known.municipality !== municipality)) {
        throw new RangeError('Ubicación del equipo inconsistente');
      }
      teams.set(id, { province, municipality });
    }
    for (const id of page.certifiedPlayerIds) certifiedPlayerIds.add(id);

    const projection = await projectPage(page);
    inningsForEra ??= projection.inningsForEra;
    if (projection.inningsForEra !== inningsForEra || !Number.isSafeInteger(inningsForEra) ||
        inningsForEra <= 0 || !Array.isArray(projection.credits) || !Array.isArray(projection.pendingTeamGames)) {
      throw new RangeError('Proyección de pitcheo inconsistente');
    }
    for (const row of [...projection.credits, ...projection.pendingTeamGames]) {
      const game = pageGames.get(row.gameId);
      if (!game || row.createdAt !== game.created_at || row.status !== 'OFFICIAL' ||
          ![game.home_team_id, game.away_team_id].includes(row.teamId)) {
        throw new RangeError('Crédito ajeno al partido oficial');
      }
    }
    credits.push(...projection.credits);
    pendingTeamGames.push(...projection.pendingTeamGames);
    cursor = page.next;
  } while (cursor !== null);

  return {
    projection: { inningsForEra, credits, pendingTeamGames },
    filters: { ...filters, teams, certifiedPlayerIds },
  };
}

export async function preparePitchingPublicationFromPages(readPage, projectPage, filters, publication) {
  const data = await collectPitchingPages(readPage, projectPage, filters);
  return preparePitchingPublication(data.projection, data.filters, publication);
}

export async function preparePitchingComparisonFromPages(readPage, projectPage, filters) {
  const data = await collectPitchingPages(readPage, projectPage, filters);
  return preparePitchingComparison(data.projection, data.filters);
}

// Both payloads come from the exact same transaction and page set.
export async function preparePitchingBatchFromPages(readPage, projectPage, filters, publication) {
  const data = await collectPitchingPages(readPage, projectPage, filters);
  return {
    comparison: preparePitchingComparison(data.projection, data.filters),
    publication: preparePitchingPublication(data.projection, data.filters, publication),
  };
}
