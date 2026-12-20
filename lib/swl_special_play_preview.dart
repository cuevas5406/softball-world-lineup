import 'swl_play_rules.dart';

/// Candidate only: the scorer records an appeal already upheld by the umpire.
/// The server must ultimately enforce game/version, eligibility, appeal window,
/// prior event identity, atomic score/stat adjustments and undo.
enum SwlBaseAppealKind { missedBase, earlyRetouch }

class SwlBaseAppeal {
  final int source, base;
  final SwlBaseAppealKind kind;
  /// A force at the missed base is an umpire ruling, not inferred from
  /// occupancy at the end of the play.
  final bool force;
  const SwlBaseAppeal(this.source, this.base, this.kind, {this.force = false});
}

class SwlAppealPreview {
  final int outsInHalf;
  final Set<int> scoringSources, removedRuns, appealedSources;
  final Map<int, int> remainingDestinations;
  SwlAppealPreview._(this.outsInHalf, Set<int> scoring, Set<int> removed,
      Set<int> appealed, Map<int, int> remaining)
      : scoringSources = Set.unmodifiable(scoring),
        removedRuns = Set.unmodifiable(removed),
        appealedSources = Set.unmodifiable(appealed),
        remainingDestinations = Map.unmodifiable(remaining);
}

/// Same-play appeal adjudication, WBSC Fast Pitch 1.2.5/1.2.6.
/// Inputs describe the previous play's surviving participants (0 batter,
/// 1..3 runners by original base; 4 destination = home) and already
/// credited runs. outsInHalf is NOT the reset outs of the next half.
/// Only upheld missed-base/early-retouch appeals; no lineup appeals.
SwlAppealPreview swlPreviewBaseAppeals({
  required int outsInHalf,
  required Map<int, int> survivingDestinations,
  required Set<int> creditedRuns,
  required List<SwlBaseAppeal> appeals,
  required bool caughtFly,
  required bool appealWindowOpen,
}) {
  if (!appealWindowOpen || appeals.isEmpty || outsInHalf < 0 ||
      outsInHalf > 3) throw StateError('Apelación fuera de alcance o plazo.');
  final scoring = <int>{};
  final occupied = <int>{};
  var previous = 0;
  for (final source in survivingDestinations.keys.toList()..sort()) {
    final dest = survivingDestinations[source]!;
    if (source < 0 || source > 3 || dest < 1 || dest < source ||
        dest > 4 || dest < previous || (dest != 4 && !occupied.add(dest))) {
      throw StateError('Participantes o destinos inválidos.');
    }
    if (dest == 4) scoring.add(source);
    previous = dest;
  }
  if (!scoring.containsAll(creditedRuns) ||
      (outsInHalf < 3 && scoring.length != creditedRuns.length)) {
    throw StateError('Carreras previas incompatibles.');
  }
  final runs = Set<int>.of(creditedRuns);
  final appealed = <int>{};
  final remaining = Map<int,int>.of(survivingDestinations);
  var outs = outsInHalf;
  for (final appeal in appeals) {
    final dest = remaining[appeal.source];
    if (dest == null || appeal.base < 1 || appeal.base > 4) {
      throw StateError('Corredor no elegible o ya apelado.');
    }
    if (appeal.kind == SwlBaseAppealKind.earlyRetouch) {
      if (!caughtFly || appeal.source == 0 || appeal.base != appeal.source ||
          appeal.force) throw StateError('Retoque incompatible con atrapada.');
    } else if (appeal.base <= appeal.source || appeal.base > dest ||
        (appeal.force && (caughtFly || appeal.source == 0 ||
            appeal.base != appeal.source + 1))) {
      throw StateError('Base omitida o fuerza incompatible.');
    }
    final before = runs.length;
    runs.remove(appeal.source);
    final terminal = outs >= 2;
    if (terminal) {
      if (appeal.force || (appeal.source == 0 && appeal.base == 1)) {
        runs.clear();
      } else {
        runs.removeWhere((source) => source <= appeal.source);
      }
    }
    // Extra appeals after the third out only belong here if they remove
    // a run; lineup restoration belongs to a separate operation.
    if (outs == 3 && runs.length == before) {
      throw StateError('La apelación adicional no elimina carreras.');
    }
    if (outs < 3) outs++;
    appealed.add(appeal.source);
    remaining.remove(appeal.source);
  }
  return SwlAppealPreview._(outs, runs, creditedRuns.difference(runs),
    appealed, outs == 3 ? <int,int>{} : remaining);
}

class SwlDroppedStrikePreview {
  final SwlPlayState state;
  SwlDroppedStrikePreview(this.state);
  int get plateAppearances => 1;
  int get atBats => 1;
  int get strikeouts => 1;
  int get hits => 0;
}

/// Fast Pitch 5.1.46: eligible batter-runner after an uncaught third strike.
/// This candidate does not credit WP/PB, errors or defensive PO/A; those
/// must be determined from the observed play, not from the fact of a K.
/// When first was occupied with fewer than two outs, the ordinary K
/// retires the batter and a separate live-runner movement is needed.
SwlDroppedStrikePreview swlPreviewDroppedThirdStrike(
  SwlPlayState prior, {
  required Map<int,int> safeDestinations,
  required List<SwlBattedRetirement> retirements,
  Set<int>? runsBeforeFinalOut,
}) {
  if (prior.strikes != 2 || (prior.first && prior.outs < 2)) {
    throw StateError('Bateador no elegible para correr tras tercer strike.');
  }
  // Force, tag and before-first are consistent with a live pitched ball;
  // a batted fly catch is not.
  if (retirements.any((out) => out.kind == SwlBattedOutKind.catchBall)) {
    throw StateError('No es una atrapada de batazo.');
  }
  if (retirements.isNotEmpty) {
    return SwlDroppedStrikePreview(prior.previewNoHitBattedBall(
      safeDestinations: safeDestinations, retirements: retirements,
      runsBeforeFinalOut: runsBeforeFinalOut));
  }
  // Batter safe, no outs: validate full advancement without inventing a hit.
  if (runsBeforeFinalOut != null || prior.outs < 0 || prior.outs > 2 ||
      prior.balls < 0 || prior.balls > 3 || prior.inning < 1 ||
      prior.homeRuns < 0 || prior.awayRuns < 0) {
    throw StateError('Estado o cronología inválidos.');
  }
  final sources = <int>{0, if (prior.first) 1, if (prior.second) 2, if (prior.third) 3};
  if (safeDestinations.length != sources.length ||
      !sources.containsAll(safeDestinations.keys)) {
    throw StateError('Indique todos los destinos.');
  }
  final occupied = <int>{};
  var previous = 0, runs = 0;
  for (final source in sources.toList()..sort()) {
    final dest = safeDestinations[source]!;
    if (dest < 1 || dest < source || dest > 4 || dest < previous ||
        (dest != 4 && !occupied.add(dest))) {
      throw StateError('Destino incompatible.');
    }
    if (dest == 4) runs++;
    previous = dest;
  }
  return SwlDroppedStrikePreview(prior.copy(balls:0, strikes:0,
    first:occupied.contains(1), second:occupied.contains(2),
    third:occupied.contains(3),
    awayRuns:prior.awayRuns+(prior.isTop?runs:0),
    homeRuns:prior.homeRuns+(prior.isTop?0:runs)));
}


/// Identified run/RBI correction for an already adjudicated same-play
/// appeal. This is a signed delta against the ORIGINAL credited play,
/// not a new plate appearance. A fourth-out appeal never adds IP.
/// It does not decide a revised hit classification, fielder credits or CL.
class SwlAppealStatDelta {
  final int outsAdded;
  final Set<String> removedScorerIds;
  final Set<String>? removedRbiScorerIds;
  SwlAppealStatDelta._(this.outsAdded, Set<String> scorers, Set<String>? rbi)
    : removedScorerIds = Set.unmodifiable(scorers),
      removedRbiScorerIds = rbi == null ? null : Set.unmodifiable(rbi);
  int get runsDelta => -removedScorerIds.length;
  int? get rbiDelta => removedRbiScorerIds == null ? null : -removedRbiScorerIds!.length;
  int get plateAppearancesDelta => 0;
}

SwlAppealStatDelta swlPreviewAppealStatDelta({
  required int outsInHalf,
  required Map<int, int> survivingDestinations,
  required Set<int> creditedRuns,
  required Map<int, String> participantIds,
  required Set<int>? creditedRbiSources,
  required List<SwlBaseAppeal> appeals,
  required bool caughtFly,
  required bool appealWindowOpen,
}) {
  // A missing source mapping or duplicate player identity must not be used
  // to remove another runner's statistics.
  if (participantIds.keys.any((s) => s < 0 || s > 3) ||
      participantIds.values.any((id) => id.trim().isEmpty) ||
      participantIds.values.toSet().length != participantIds.length ||
      !participantIds.keys.toSet().containsAll(survivingDestinations.keys) ||
      (creditedRbiSources != null && !creditedRuns.containsAll(creditedRbiSources))) {
    throw StateError('Identidades o impulsadas originales no conciliadas.');
  }
  final ruling = swlPreviewBaseAppeals(outsInHalf: outsInHalf,
    survivingDestinations: survivingDestinations, creditedRuns: creditedRuns,
    appeals: appeals, caughtFly: caughtFly, appealWindowOpen: appealWindowOpen);
  return SwlAppealStatDelta._(ruling.outsInHalf - outsInHalf,
    {for (final source in ruling.removedRuns) participantIds[source]!},
    creditedRbiSources == null ? null : {
      for (final source in ruling.removedRuns.intersection(creditedRbiSources))
        participantIds[source]!,
    });
}
