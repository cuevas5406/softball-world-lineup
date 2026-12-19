import 'swl_play_rules.dart';

/// Credit per actual out, not per distinct fielder for the entire play.
/// Null PO permits partial evidence; an assist is counted once per out,
/// including the same fielder on two separate outs.
class SwlMixedOutCredit {
  final String? putout;
  final Set<String> assists;
  SwlMixedOutCredit({this.putout, Set<String> assists = const {}})
      : assists = Set.unmodifiable(assists);
}

class SwlMixedBattedPreview {
  final SwlPlayState state;
  final int hitBases, rbi;
  final Map<String,int> putouts, assists, errors;
  SwlMixedBattedPreview._(this.state,this.hitBases,this.rbi,
    Map<String,int> po,Map<String,int> a,Map<String,int> e)
    : putouts=Map.unmodifiable(po),assists=Map.unmodifiable(a),
      errors=Map.unmodifiable(e);
  int get plateAppearances => 1;
  int get atBats => 1;
  int get hits => hitBases == 0 ? 0 : 1;
  int get doubles => hitBases == 2 ? 1 : 0;
  int get triples => hitBases == 3 ? 1 : 0;
}

/// Candidate for live ground/line/fair batted plays with hit and extra
/// error/outs, or no hit plus error. Official hit value is supplied by the
/// scorer independently of the final batter destination. Excludes HR,
/// catches/sacrifices, appeals and delayed umpire awards.
/// All credits are per event; no RPC and no implicit earned-run ruling.
SwlMixedBattedPreview swlPreviewMixedBattedPlay(SwlPlayState prior, {
  required int hitBases,
  required Map<int,int> safeDestinations,
  required List<SwlBattedRetirement> retirements,
  required Set<String> activeFielders,
  required List<SwlMixedOutCredit> outCredits,
  required Map<String,int> errors,
  required Set<int> rbiSources,
  required Set<int> errorOnlyRunSources,
  required bool wouldForceOutWithoutError,
  Set<int>? runsBeforeFinalOut,
}) {
  if (prior.outs < 0 || prior.outs > 2 || prior.balls < 0 ||
      prior.balls > 3 || prior.strikes < 0 || prior.strikes > 2 ||
      prior.inning < 1 || prior.homeRuns < 0 || prior.awayRuns < 0 ||
      hitBases < 0 || hitBases > 3 ||
      (errors.isEmpty && (hitBases == 0 || retirements.isEmpty)) ||
      outCredits.length != retirements.length ||
      errors.entries.any((e)=>!activeFielders.contains(e.key)||e.value<1) ||
      retirements.any((r)=>r.kind==SwlBattedOutKind.catchBall)) {
    throw StateError('Jugada mixta o créditos incompatibles');
  }
  if (hitBases > 0) {
    if (wouldForceOutWithoutError ||
        retirements.any((r)=>r.kind==SwlBattedOutKind.force ||
            r.kind==SwlBattedOutKind.batterBeforeFirst)) {
      throw StateError('Un retiro forzado impide acreditar hit');
    }
    final batterOut = retirements.where((r)=>r.source==0).firstOrNull;
    if (batterOut == null ? (safeDestinations[0]??0)<hitBases
        : batterOut.kind!=SwlBattedOutKind.tag || batterOut.atBase<hitBases) {
      throw StateError('El bateador no alcanzó la base acreditada por hit');
    }
  }
  final participants=<int>{0,if(prior.first)1,if(prior.second)2,if(prior.third)3};
  late SwlPlayState next;
  if (retirements.isNotEmpty) {
    next=prior.previewNoHitBattedBall(safeDestinations:safeDestinations,
      retirements:retirements,runsBeforeFinalOut:runsBeforeFinalOut);
  } else {
    if (runsBeforeFinalOut!=null || safeDestinations.length!=participants.length ||
        !participants.containsAll(safeDestinations.keys)) {
      throw StateError('Destinos incompletos');
    }
    var previous=0,runs=0;
    final occupied=<int>{};
    for(final source in participants.toList()..sort()) {
      final dest=safeDestinations[source]!;
      if(dest<1 || dest<source || dest>4 || dest<previous ||
          (dest!=4 && !occupied.add(dest))) throw StateError('Destinos incompatibles');
      previous=dest;
      if(dest==4) runs++;
    }
    next=prior.copy(balls:0,strikes:0,first:occupied.contains(1),
      second:occupied.contains(2),third:occupied.contains(3),
      awayRuns:prior.awayRuns+(prior.isTop?runs:0),
      homeRuns:prior.homeRuns+(prior.isTop?0:runs));
  }
  final scoring=<int>{for(final e in safeDestinations.entries) if(e.value==4)e.key};
  final terminal=prior.outs+retirements.length==3;
  if(terminal) {
    scoring.retainAll(runsBeforeFinalOut??const <int>{});
  }
  if (!scoring.containsAll(rbiSources) || !scoring.containsAll(errorOnlyRunSources) ||
      (errors.isEmpty && errorOnlyRunSources.isNotEmpty) ||
      rbiSources.intersection(errorOnlyRunSources).isNotEmpty ||
      scoring.length!=next.homeRuns+next.awayRuns-prior.homeRuns-prior.awayRuns ||
      (retirements.length>=2 && retirements.any((o)=>o.kind==SwlBattedOutKind.force) &&
       rbiSources.isNotEmpty)) {
    throw StateError('Impulsadas o carreras incompatibles con adjudicación');
  }
  final po=<String,int>{}, assists=<String,int>{};
  for(final credit in outCredits) {
    final id=credit.putout;
    if((id!=null && !activeFielders.contains(id)) ||
        !activeFielders.containsAll(credit.assists)) throw StateError('Defensor no activo');
    if(id!=null) po.update(id,(n)=>n+1,ifAbsent:()=>1);
    for(final f in credit.assists) {
      assists.update(f,(n)=>n+1,ifAbsent:()=>1);
    }
  }
  return SwlMixedBattedPreview._(next,hitBases,rbiSources.length,po,assists,errors);
}
