const metrics = {
  batting: [
    ['onBase', 30, 1], ['slugging', 30, 1], ['rbiPerAppearance', 20, 1],
    ['runsPerAppearance', 20, 1],
  ],
  pitching: [
    ['era', 35, -1], ['whip', 30, -1], ['strikeoutsPerInning', 20, 1],
    ['outs', 15, 1],
  ],
};

export function rankCandidates(award, candidates) {
  const rules = Object.hasOwn(metrics, award) ? metrics[award] : null;
  if (!rules) throw new RangeError('Premio desconocido');

  const eligible = candidates.filter(candidate => award === 'batting'
    ? candidate.games >= 3 && candidate.appearances >= 2.5 * candidate.games
    : candidate.games >= 3 && candidate.outs >= 27);
  const complete = eligible.filter(candidate =>
    rules.every(([key]) => Number.isFinite(candidate[key])));
  const pending = eligible.filter(candidate => !complete.includes(candidate));
  const rows = complete.map(candidate => {
    // Numerators share a denominator. Comparing integers preserves score ties.
    const scoreUnits = rules.reduce((sum, [key, weight, direction]) => {
      if (complete.length === 1) return sum + 2 * weight;
      const value = candidate[key] * direction;
      const units = complete.reduce((total, other) => {
        const otherValue = other[key] * direction;
        return total + (value > otherValue ? 2 : value === otherValue && other !== candidate ? 1 : 0);
      }, 0);
      return sum + weight * units;
    }, 0);
    return { candidate, scoreUnits };
  });
  const tiebreakers = award === 'batting'
    ? [['onBase', 1], ['slugging', 1], ['appearances', 1]]
    : [['era', -1], ['whip', -1], ['outs', 1]];
  const compare = (a, b) => {
    if (a.scoreUnits !== b.scoreUnits) return b.scoreUnits - a.scoreUnits;
    for (const [key, direction] of tiebreakers) {
      if (a.candidate[key] !== b.candidate[key]) {
        return (b.candidate[key] - a.candidate[key]) * direction;
      }
    }
    return 0;
  };
  rows.sort(compare);
  let place = 0;
  const denominator = 2 * Math.max(1, complete.length - 1);
  const ranked = rows.map((row, index) => {
    if (index === 0 || compare(rows[index - 1], row) !== 0) place = index + 1;
    return { candidate: row.candidate, place, score: row.scoreUnits / denominator };
  });
  return { ranked, pending };
}
