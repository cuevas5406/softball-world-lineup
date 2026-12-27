import { rankOfficialCredits } from './creditos_oficiales.mjs';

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
export function rankPitchingPeriod(projection, {
  year, month = null, province = null, municipality = null,
  teams, catalog, certifiedPlayerIds,
}) {
  if (!Number.isInteger(year) || year < 1 || year > 9999 ||
      (month !== null && (!Number.isInteger(month) || month < 1 || month > 12))) {
    throw new RangeError('Período inválido');
  }

  const provinceKey = normalizeProvince(province);
  if ((province !== null || municipality !== null) && !catalog.some(location =>
    normalizeProvince(location.province) === provinceKey &&
    (municipality === null || location.municipality === municipality))) {
    throw new RangeError('Ubicación inválida');
  }

  const credits = projection.credits.filter(row => {
    if (row.status !== 'OFFICIAL' || !certifiedPlayerIds.has(row.playerId)) return false;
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
  });
  return rankOfficialCredits('pitching', credits, { inningsForEra: projection.inningsForEra });
}

export function preparePitchingPublication(projection, filters, { publicationId, state, rulesVersion }) {
  const result = rankPitchingPeriod(projection, filters);
  const year = String(filters.year).padStart(4, '0');
  const month = String(filters.month ?? 1).padStart(2, '0');
  return {
    p_publication_id: publicationId,
    p_start: `${year}-${month}-01`,
    p_period: filters.month == null ? 'YEAR' : 'MONTH',
    p_award: 'PITCHING',
    p_province: filters.province ?? null,
    p_municipality: filters.municipality ?? null,
    p_state: state,
    p_rules_version: rulesVersion,
    p_pending_count: result.pending.length + result.unverifiedParticipation.length,
    p_positions: result.ranked.map(({ candidate, place, score }) => ({
      playerId: candidate.id, place, score,
      stats: {
        games: candidate.games, era: candidate.era, whip: candidate.whip,
        outs: candidate.outs, hitsAllowed: candidate.totals.hits, walks: candidate.totals.walks,
        strikeouts: candidate.totals.strikeouts, earnedRuns: candidate.totals.earnedRuns,
      },
    })),
  };
}
