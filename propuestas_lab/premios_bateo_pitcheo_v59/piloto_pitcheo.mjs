import { preparePitchingBatchFromPages } from './pitcheo_periodo.mjs';
import { createHash } from 'node:crypto';

// Internal runner protocol: the trusted adapter must bind an actually verified
// AAL2 operator and keep every callback inside a single repeatable-read transaction.
// No tokens, credentials, raw source pages, names or payloads are logged here.
export async function runPitchingPilot({
  transaction, projectPage, year, month = null, publicationId, rulesVersion,
  mode = 'preview', authorization = false,
}) {
  if (!['preview','publish-provisional'].includes(mode)) throw new RangeError('Modo inválido');
  if (mode === 'publish-provisional' && authorization !== true) {
    throw new Error('Publicación provisional no autorizada');
  }
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(publicationId ?? '') ||
      typeof rulesVersion !== 'string' || !rulesVersion.trim()) throw new TypeError('Identidad de publicación inválida');
  const write = mode === 'publish-provisional';
  return transaction({ readOnly: !write, isolation: 'repeatable read' }, async session => {
    const { comparison, publication } = await preparePitchingBatchFromPages(
      params => session.readPage(params), projectPage,
      { year, month, province: null, municipality: null, catalog: [] },
      { publicationId, state: 'PROVISIONAL', rulesVersion },
    );
    const summary = {
      mode, period: publication.p_start, periodKind: publication.p_period,
      playerCount: comparison.rows.length, classified: publication.p_positions.length,
      pendingCount: publication.p_pending_count, pendingTeamGames: comparison.pendingTeamGames,
      payloadSha256: createHash('sha256').update(JSON.stringify(publication)).digest('hex'),
      revision: null,
    };
    if (write) {
      const revision = await session.publishProvisional(publication);
      if (!Number.isSafeInteger(revision) || revision < 1) throw new Error('Revisión inválida');
      summary.revision = revision;
    }
    return summary;
  });
}
