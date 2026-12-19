import 'swl_play_rules.dart';

/// Candidate state calculators for rulings actually made by an umpire.
/// Never infer an umpire's judgment from touches on the defensive diagram.
/// Does not submit events or assign defensive/earned-run credits.
void _check(SwlPlayState s) {
  if (s.outs < 0 || s.outs > 2 || s.balls < 0 || s.balls > 3 ||
      s.strikes < 0 || s.strikes > 2 || s.inning < 1 ||
      s.homeRuns < 0 || s.awayRuns < 0) {
    throw StateError('Estado de partido inválido');
  }
}
Set<int> _runners(SwlPlayState s) => {
  if (s.first) 1, if (s.second) 2, if (s.third) 3,
};

/// WBSC FP 5.1.26 / 5.5.2(a)(v). The batter is out even if the
/// ball falls untouched; no force on the remaining runners.
/// The internal catch-shaped retirement is only a state-transition
/// surrogate for removing the batter/force, never a recorded catch.
/// Actual catch, retouch, PO/A and possible SF must be recorded separately.
SwlPlayState swlPreviewInfieldFly(SwlPlayState prior, {
  required bool confirmedFairInfieldFly,
  required Map<int,int> runnerDestinations,
  List<SwlBattedRetirement> subsequentRetirements = const [],
  Set<int>? runsBeforeFinalOut,
}) {
  _check(prior);
  if (!confirmedFairInfieldFly || !prior.first || !prior.second || prior.outs >= 2 ||
      subsequentRetirements.any((r) => r.source == 0 || r.kind != SwlBattedOutKind.tag)) {
    throw StateError('Infield fly o retiros posteriores incompatibles');
  }
  return prior.previewNoHitBattedBall(
    safeDestinations: runnerDestinations,
    retirements: [
      const SwlBattedRetirement(0,0,SwlBattedOutKind.catchBall),
      ...subsequentRetirements,
    ], runsBeforeFinalOut: runsBeforeFinalOut,
  );
}

/// WBSC FP 5.5.1(d): enforced catcher obstruction, not a walk or hit.
/// Only forced runners advance. If all attained their next base on the
/// batted ball and the batter reached first, the award is canceled.
/// When the offense chooses actual play, that original action stands;
/// this function must not be called for that choice.
SwlPlayState swlPreviewCatcherObstructionAward(SwlPlayState prior, {
  required bool umpireConfirmed,
  required bool awardChosen,
  required bool batterReachedAndAllAdvanced,
}) {
  _check(prior);
  if (!umpireConfirmed || !awardChosen || batterReachedAndAllAdvanced) {
    throw StateError('La obstrucción no procede como concesión de bases');
  }
  final runs = prior.first && prior.second && prior.third ? 1 : 0;
  return prior.copy(balls:0,strikes:0,first:true,
    second:prior.first || prior.second,
    third:(prior.first && prior.second) || prior.third,
    awayRuns:prior.awayRuns+(prior.isTop?runs:0),
    homeRuns:prior.homeRuns+(prior.isTop?0:runs));
}

/// WBSC FP 5.10.2. Runner-only award (no PA completed, no valid outs
/// on other runners). Destinations come from the final umpire ruling.
/// Identifies protected runners and prevents a destination short of
/// their award. Out beyond protection/other live outs need another path.
SwlPlayState swlPreviewRunnerObstructionAward(SwlPlayState prior, {
  required Map<int,int> protectedThrough,
  required Map<int,int> finalDestinations,
  required bool umpireConfirmed,
}) {
  _check(prior);
  final runners = _runners(prior);
  if (!umpireConfirmed || protectedThrough.isEmpty ||
      !runners.containsAll(protectedThrough.keys) ||
      finalDestinations.length != runners.length ||
      !runners.containsAll(finalDestinations.keys)) {
    throw StateError('Adjudicación de obstrucción incompleta');
  }
  for (final e in protectedThrough.entries) {
    if (e.value < e.key || e.value > 4 || finalDestinations[e.key]! < e.value) {
      throw StateError('Destino inferior a la base protegida');
    }
  }
  int? move(int source) => finalDestinations[source] == 4 ? 0 : finalDestinations[source];
  // Our format uses 4 = home; the existing runner transition uses 0.
  if (finalDestinations.values.any((v) => v < 1 || v > 4)) {
    throw StateError('Destino inválido');
  }
  return prior.advanceRunners(firstTo:move(1),secondTo:move(2),thirdTo:move(3));
}

SwlPlayState _settleDeadBall(SwlPlayState prior, Set<int> occupied, int addedOuts) {
  final total = prior.outs + addedOuts;
  if (addedOuts < 1 || total > 3) throw StateError('Cantidad de outs inválida');
  final terminal = total == 3;
  return prior.copy(balls:0,strikes:0,outs:terminal?0:total,
    inning:terminal && !prior.isTop?prior.inning+1:prior.inning,
    isTop:terminal?!prior.isTop:prior.isTop,
    first:!terminal && occupied.contains(1),
    second:!terminal && occupied.contains(2),
    third:!terminal && occupied.contains(3));
}

/// WBSC FP 5.4.4(c), 5.10.3(b)(vi): batter interference on a dead
/// ball, no earlier completed runs. Ordinary cases return the runners
/// to the last legal base at the interference. For intentional
/// interference at home the advancing runner is out as well, and
/// surviving runners return to bases held at the pitch.
/// If the batter's retirement is the third out, no fourth out is credited.
SwlPlayState swlPreviewBatterInterference(SwlPlayState prior, {
  required bool umpireConfirmed,
  required Map<int,int> lastLegalBases,
  int? intentionalHomeRunner,
}) {
  _check(prior);
  final runners = _runners(prior);
  if (!umpireConfirmed ||
      (intentionalHomeRunner != null && !runners.contains(intentionalHomeRunner))) {
    throw StateError('Interferencia no adjudicada o corredor inexistente');
  }
  runners.remove(intentionalHomeRunner);
  if (lastLegalBases.length != runners.length ||
      !runners.containsAll(lastLegalBases.keys)) {
    throw StateError('Indique la base legal de cada corredor restante');
  }
  final occupied = <int>{};
  var previous = 0;
  for (final source in runners.toList()..sort()) {
    final dest = lastLegalBases[source]!;
    if (dest < source || dest > 3 || dest <= previous || !occupied.add(dest) ||
        (intentionalHomeRunner != null && dest != source)) {
      throw StateError('Retorno de corredor incompatible');
    }
    previous = dest;
  }
  return _settleDeadBall(prior, occupied,
    intentionalHomeRunner != null && prior.outs < 2 ? 2 : 1);
}

/// WBSC FP 5.10.3(c)(i)/(iii). Restricted immediate fair-ball
/// interference before any other advances: runner out, batter to 1B,
/// only the remaining contiguous runners behind the gap advance.
/// The official hit/error/FC ruling is NOT inferred here.
/// Other runner-interference variants require different penalties.
SwlPlayState swlPreviewImmediateFairBallInterference(SwlPlayState prior, {
  required bool umpireConfirmed,
  required int retiredRunner,
}) {
  _check(prior);
  final runners = _runners(prior);
  if (!umpireConfirmed || !runners.remove(retiredRunner)) {
    throw StateError('Interferencia no confirmada o corredor inexistente');
  }
  final occupied = <int>{1};
  for (final source in runners.toList()..sort()) {
    occupied.add(occupied.contains(source) ? source+1 : source);
  }
  return _settleDeadBall(prior,occupied,1);
}
