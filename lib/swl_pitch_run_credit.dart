import 'swl_errorless_half.dart';
import 'swl_history_events.dart';

typedef _Runner = ({
  String? pitcher,
  int stint,
  bool reachedOnError,
  bool uncertainReach,
  bool ghost,
});
typedef _Play = Map<String, dynamic>;

enum _EarnedStatus { earned, unearned, unknown }

/// Optional server projection for a reviewed run, keyed by its scorer UUID.
({ _EarnedStatus pitcher, _EarnedStatus team })? _reviewForRun(
  Object? projection,
  String runnerId,
  String owner,
) {
  if (projection is! Map || projection['schema'] != 1) return null;
  final runs = projection['runs'];
  if (runs is! Map) return null;
  final run = runs[runnerId];
  if (run is! Map || run['pitcher_id'] != owner) return null;

  _EarnedStatus? parse(Object? value) => switch (value) {
    'EARNED' => _EarnedStatus.earned,
    'UNEARNED' => _EarnedStatus.unearned,
    'UNKNOWN' => _EarnedStatus.unknown,
    _ => null,
  };
  final pitcher = parse(run['pitcher']);
  final team = parse(run['team']);
  return pitcher == null || team == null ? null : (pitcher: pitcher, team: team);
}

// Validate the runner identities for the earlier compound plays in a retained
// appeal half. The last play has its own appeal-specific validation.
bool _replayPriorBases(Map data, Object? type, List<String?> bases) {
  final batter = data['batter_id'] as String;
  if (bases.contains(batter)) return false;
  if (type == 'OUT') return true;

  final next = List<String?>.filled(3, null);
  final scored = <String>[];
  if (type == 'HIT') {
    final batterBase = data['batter_base'] as int;
    if (batterBase == 4) {
      scored.add(batter);
    } else {
      next[batterBase - 1] = batter;
    }
    for (final (index, key) in const ['first_to', 'second_to', 'third_to'].indexed) {
      final runner = bases[index], destination = data[key];
      if (runner == null) {
        if (destination != null) return false;
        continue;
      }
      if (destination == 0) {
        scored.add(runner);
      } else {
        if (destination is! int || destination <= index || destination > 3 ||
            next[destination - 1] != null || batterBase == 4) return false;
        next[destination - 1] = runner;
      }
    }
    final reported = data['scoring_player_ids'] as List;
    if (scored.length != reported.length || !scored.every(reported.contains)) return false;
  } else {
    final ids = [batter, ...bases];
    final retired = <int>{};
    final retiredIds = <String>[];
    final retirements = data['retirements'] as List;
    final safe = data['safe_destinations'] as Map;
    for (final item in retirements) {
      final source = item is Map ? item['source'] : null;
      if (source is! int || source < 0 || source > 3 ||
          ids[source] == null || !retired.add(source)) return false;
      retiredIds.add(ids[source]!);
    }
    if (!_sameIds(retiredIds, data['out_runner_ids']) ||
        data['last_out_player_id'] != retiredIds.last ||
        safe.keys.any((key) => !const {'0', '1', '2', '3'}.contains(key))) return false;

    var previous = 0;
    for (final (source, runner) in ids.indexed) {
      final key = '$source';
      if (runner == null || retired.contains(source)) {
        if (safe.containsKey(key)) return false;
        continue;
      }
      final destination = safe[key];
      if (destination is! int || destination < 1 || destination > 4 ||
          destination < source || destination < previous ||
          (destination == previous && destination != 4)) return false;
      previous = destination;
      if (destination == 4) {
        scored.add(runner);
      } else {
        next[destination - 1] = runner;
      }
    }
    if (!_sameIds(scored, data['scoring_player_ids'])) return false;
  }
  bases.setAll(0, next);
  return true;
}

bool _sameIds(List<String> expected, Object? actual) {
  if (actual is! List || actual.length != expected.length) return false;
  return expected.asMap().entries.every((entry) => actual[entry.key] == entry.value);
}

/// Candidate plan for retained clean runs after an appeal. This deliberately
/// covers only a complete, closed, single-pitcher half with no error,
/// passed-ball, substitution, runner replacement or other uncertain facts.
/// It does NOT authorize an appeal or override the existing CL display.
Map<String,dynamic>? swlPlanRetainedCleanAppeal({
  required List<Map<String,dynamic>> half,
  required List<Map<String,dynamic>> pitches,
  required int officialRuns,
  required int officialErrors,
  required bool completeHalf,
}) {
  if(!completeHalf || officialErrors!=0 || officialRuns<1 || half.isEmpty || pitches.length!=half.length) return null;
  final rows=[...half];
  if(rows.any((e)=>e['version'] is! int || e['event_data'] is! Map ||
      e['inning'] is! int || e['is_top'] is! bool || e['batting_team_id'] is! String)) return null;
  rows.sort((a,b)=>(a['version'] as int).compareTo(b['version'] as int));
  final first=rows.first, last=rows.last;
  if(rows.any((e)=>e['inning']!=first['inning'] || e['is_top']!=first['is_top'] ||
      e['batting_team_id']!=first['batting_team_id']) ||
      rows.map((e)=>e['version']).toSet().length!=rows.length ||
      pitches.map((p)=>p['version']).toSet().length!=pitches.length) return null;
  final owner=pitches.first['pitcher_id'];
  if(owner is! String || owner.isEmpty || pitches.any((p)=>p['pitcher_id']!=owner || p['outs'] is! int)) return null;
  final reached=<String>{};
  final replayBases = rows.take(rows.length - 1).any((e) => e['event_type'] == 'COMPOUND_OUT');
  final bases = List<String?>.filled(3, null);
  final retained=<String,Map<String,String>>{};
  var outs=0,runs=0;
  for(final e in rows){
    final d=e['event_data'] as Map;
    final type=e['event_type'];
    final finalPlay=identical(e,last);
    final pitch=pitches.where((p)=>p['version']==e['version']).firstOrNull;
    if(pitch==null || d['pitcher_id']!=owner || d['plate_appearance_completed']!=true ||
       d['batter_id'] is! String || (d['batter_id'] as String).isEmpty ||
       d['runs'] is! int || d['runs']<0 ||
       d['scoring_player_ids'] is! List ||
       (d['errors_added']!=null && d['errors_added']!=0) ||
       ['cl_evidence','cl_errorless','cl_reconstruction','error_only_run_sources'].any((k)=>
         d[k]!=null && !(k=='error_only_run_sources' && d[k] is List && (d[k] as List).isEmpty))) return null;
    final scorers=d['scoring_player_ids'] as List;
    if(scorers.length!=d['runs'] || scorers.toSet().length!=scorers.length ||
       scorers.any((v)=>v is! String || v.isEmpty)) return null;
    if(finalPlay){
      if(type!='COMPOUND_OUT' || d['appeal_applied_version'] is! int ||
          (d['appeal_applied_version'] as int)<=(e['version'] as int) ||
          !const {'DOUBLE_PLAY','TRIPLE_PLAY','FIELDER_CHOICE'}.contains(d['play_kind']) ||
          d['outs_added'] is! int || d['outs_added']!=pitch['outs'] ||
          d['runs_before_final_out'] is! List ||
          (d['runs_before_final_out'] as List).length!=scorers.length ||
          d['safe_destinations'] is! Map ||
          (d['runs_before_final_out'] as List).toSet().length!=scorers.length ||
          (d['runs_before_final_out'] as List).any((v)=>v is! int || v<1 || v>3 || d['safe_destinations']['$v']!=4)) return null;
    }else if(d['appeal_applied_version']!=null || !const {'HIT','OUT','COMPOUND_OUT'}.contains(type)){
      return null;
    }else if(type=='COMPOUND_OUT'){
      final count = pitch['outs'] as int;
      if (d['scope']!='compound_out' ||
          !const {'BATTED_OUT','FIELDER_CHOICE','DOUBLE_PLAY'}.contains(d['play_kind']) ||
          (d['previous_version']!=null && d['previous_version']!=(e['version'] as int)-1) ||
          count<1 || count>2 || d['outs_added']!=count || outs+count>=3 ||
          d['runs_before_final_out'] is! List || (d['runs_before_final_out'] as List).isNotEmpty ||
          d['retirements'] is! List || (d['retirements'] as List).length!=count ||
          d['safe_destinations'] is! Map) return null;
    }
    final batter=d['batter_id'] as String;
    if(type=='HIT'){
      if(pitch['outs']!=0 || !const [1,2,3,4].contains(d['batter_base']) ||
          reached.contains(batter)) return null;
      if(d['batter_base']==4 && !scorers.contains(batter)) return null;
      reached.add(batter);
    }else if(type=='OUT'){
      if(pitch['outs']!=1 || scorers.isNotEmpty || reached.contains(batter)) return null;
    }
    if (type == 'HIT' && d['batter_base'] is! int) return null;
    if (replayBases && !finalPlay) {
      if (!_replayPriorBases(d, type, bases)) return null;
      if (type == 'COMPOUND_OUT' && swlCompoundBatterReached(d)) reached.add(batter);
    }
    if (replayBases && finalPlay) {
      final sources = d['runs_before_final_out'] as List;
      if (!_sameIds([for (final source in sources.cast<int>()) bases[source - 1] ?? ''], scorers)) return null;
    }
    for(final id in scorers.cast<String>()){
      if(!reached.remove(id) || retained.containsKey(id)) return null;
      retained[id]={'pitcher_id':owner,'pitcher':'EARNED','team':'EARNED'};
    }
    final retired=d['out_runner_ids'];
    if(retired is List) for(final id in retired) {reached.remove(id);}
    outs+=pitch['outs'] as int;
    runs+=scorers.length;
    if(outs>3 || (!finalPlay && outs>=3)) return null;
  }
  if(outs!=3 || runs!=officialRuns || retained.isEmpty) return null;
  return {'schema':1,'runs':retained};
}

/// Validate the server's active PF106-M ledger against every effective scoring
/// event, not just the final play. A partial stream or conflicting owner leaves
/// the whole half's CL unknown. The ledger is never used after Undo.
Map<String,dynamic>? _retainedAppealReview(
  _Play game, List<_Play> half, List<_Play> pitches, String offense,
) {
  if (game['swl_cl_capture_enabled'] != true || half.isEmpty) return null;
  final corrected=half.where((e)=>e['event_data'] is Map &&
      e['event_data']['appeal_applied_version']!=null).toList();
  if(corrected.length!=1) return null;
  final finalEvent=corrected.single;
  final data=finalEvent['event_data'] as Map;
  final proof=data['appeal_cl_review'];
  final inning=finalEvent['inning'], top=finalEvent['is_top'], version=finalEvent['version'];
  if(data['appeal_cl_scope']!='RETAINED_CLEAN_HALF' || proof is! Map ||
      proof['schema']!=1 || proof['scope']!='RETAINED_CLEAN_HALF' ||
      inning is! int || inning<1 || top is! bool || version is! int ||
      (top?game['away_team_id']:game['home_team_id'])!=offense ||
      proof['original_version']!=version || proof['inning']!=inning || proof['is_top']!=top ||
      proof['pitcher_id'] is! String || proof['retained_runs'] is! int ||
      proof['runs'] is! Map || data['appeal_applied_version']!=version+1 ||
      half.any((e)=>e['version'] is! int || e['is_top']!=top || e['event_data'] is! Map)) return null;
  final official=game[top?'away_innings':'home_innings'];
  if(official is! List || official.length<inning || official[inning-1] is! int ||
      official[inning-1]!=proof['retained_runs']) return null;
  final rows=[...half]..sort((a,b)=>(a['version'] as int).compareTo(b['version'] as int));
  if(rows.last['version']!=version || version-(rows.first['version'] as int)+1!=rows.length) return null;
  final versions=rows.map((e)=>e['version']).toSet();
  final rowsPitch=pitches.where((p)=>versions.contains(p['version'])).toList();
  if(rowsPitch.any((p)=>p['pitcher_id']!=proof['pitcher_id'] ||
      p['walks']!=0 || p['strikes_out']!=0)) return null;
  for(final e in rows){
    final matches=rowsPitch.where((p)=>p['version']==e['version']);
    if(matches.length!=1 || matches.single['hits']!=(e['event_type']=='HIT'?1:0)) return null;
  }
  // The archived HIT RPC may omit pitcher_id or the PA marker. Its matching
  // single hit pitching row establishes those facts; contradictory values do not.
  final normalized=<Map<String,dynamic>>[for(final e in rows) {...e,'event_data':{
    ...(e['event_data'] as Map),
    if(e['event_data']['pitcher_id']==null) 'pitcher_id':proof['pitcher_id'],
    if(e['event_type']=='HIT' && e['event_data']['plate_appearance_completed']==null)
      'plate_appearance_completed':true,
  }}];
  final candidate=swlPlanRetainedCleanAppeal(half:normalized,pitches:rowsPitch,
    officialRuns:official[inning-1] as int,officialErrors:0,completeHalf:true);
  if(candidate==null) return null;
  final expected=candidate['runs'] as Map, ledger=proof['runs'] as Map;
  if(ledger.length!=expected.length || ledger.length!=proof['retained_runs']) return null;
  for(final e in rows){
    final scorers=e['event_data']['scoring_player_ids'] as List;
    for(final id in scorers){
      final row=ledger[id], local=expected[id];
      if(row is! Map || local is! Map || row['version']!=e['version'] ||
          row['pitcher_id']!=local['pitcher_id'] || row['pitcher']!='EARNED' ||
          row['team']!='EARNED') return null;
    }
  }
  return Map<String,dynamic>.from(proof);
}

/// Replays each half with the UUIDs and versions recorded by the server.
class SwlPitchRunCredit {
  final firstPitchVersion = <String, int>{};
  final charged = <String, Map<String, int>>{};
  final earned = <String, Map<String, int>>{};
  final teamEarned = <String, int>{};
  final _unknownCharge = <String>{};
  final _unknownGhostCharge = <String>{};
  final _unknownEarned = <String, Set<String>>{};
  final _unknownTeamEarned = <String>{};

  int? runs(String team, String id) =>
      _unknownCharge.contains(team) || _unknownGhostCharge.contains(team)
      ? null : charged[team]?[id] ?? 0;

  int? cleanRuns(String team, String id) =>
      _unknownCharge.contains(team) ||
          (_unknownEarned[team]?.contains(id) ?? false)
      ? null
      : earned[team]?[id] ?? 0;

  int? cleanTotal(String team) =>
      _unknownTeamEarned.contains(team) ? null : teamEarned[team] ?? 0;

  String runsLabel(String team, String id) =>
      _label(runs(team, id), charged[team]?[id]);

  String cleanLabel(String team, String id) =>
      _label(cleanRuns(team, id), earned[team]?[id]);

  String cleanTotalLabel(String team) =>
      _label(cleanTotal(team), teamEarned[team]);

  static String _label(int? total, int? minimum) =>
      total?.toString() ?? ((minimum ?? 0) > 0 ? '≥$minimum' : '—');

  SwlPitchRunCredit(
    _Play game,
    List<_Play> events,
    List<_Play> pitches,
    Set<int?> undone, {
    Set<String> unresolvedOffense = const {},
    Set<String> appealedOffense = const {},
  }) {
    final home = game['home_team_id'];
    final away = game['away_team_id'];
    // A malformed/partial appeal projection cannot certify charged or clean runs.
    for (final (offense, defense) in [(home,away),(away,home)]) {
      if (offense is String && defense is String && unresolvedOffense.contains(offense)) {
        _unknownCharge.add(defense);
        _unknownTeamEarned.add(defense);
      }
    }
    for (final row in pitches) {
      if (row['pitcher_id'] case final String id) {
        if (row['version'] case final int version when !undone.contains(version)) {
          firstPitchVersion.update(
            id,
            (old) => old < version ? old : version,
            ifAbsent: () => version,
          );
        }
      }
    }
    final owners = {
      for (final p in pitches)
        if (p['pitcher_id'] case final String id) p['version']: id,
    };
    final creditedOuts = {
      for (final p in pitches)
        if (p['outs'] case final num outs) p['version']: outs.toInt(),
    };
    final half = <(Object?, String), List<_Play>>{};
    for (final e in events) {
      final team = e['batting_team_id'];
      if (!undone.contains(e['version']) &&
          team is String &&
          (team == home || team == away)) {
        (half[(e['inning'], team)] ??= []).add(e);
      }
    }
    final recorded = <String, int>{};
    for (final entry in half.entries) {
      final team = (entry.key.$2 == home ? away : home) as String;
      // A corrected half with no remaining runs has zero CL, even if the
      // original scoring contained an error or an uncertain reconstruction.
      // If any run remains, never count an unreviewed CL as a known minimum.
      final reviewAppeal = appealedOffense.contains(entry.key.$2) &&
          entry.value.any((play) => play['event_data'] is Map &&
              play['event_data']['appeal_applied_version'] != null);
      final runs = _replayHalf(
        team, entry.value, owners, creditedOuts,
        captureEnabled: game['swl_cl_capture_enabled'] == true,
        reviewAppeal: reviewAppeal,
        retainedReview: reviewAppeal && !unresolvedOffense.contains(entry.key.$2)
          ? _retainedAppealReview(game,entry.value,pitches,entry.key.$2) : null,
      );
      recorded.update(team, (total) => total + runs, ifAbsent: () => runs);
    }
    for (final (team, goal) in [
      (home, game['away_runs']),
      (away, game['home_runs']),
    ]) {
      if (team is String && goal is num && (recorded[team] ?? 0) != goal) {
        _unknownCharge.add(team);
        _unknownTeamEarned.add(team);
      }
    }
  }

  int _replayHalf(
    String team,
    List<_Play> plays,
    Map<Object?, String> owners,
    Map<Object?, int> creditedOuts, {
    required bool captureEnabled,
    required bool reviewAppeal,
    required Map<String,dynamic>? retainedReview,
  }) {
    plays.sort((a, b) => (a['version'] as num).compareTo(b['version'] as num));
    final hasEvidence = plays.any((play) =>
        play['event_data'] is Map &&
        (play['event_data']['cl_errorless'] is Map ||
          play['event_data']['cl_evidence'] is Map ||
          (play['event_type'] == 'RUNNER_MOVE' &&
           play['event_data']['advance_cause'] == 'PASSED_BALL' &&
           play['event_data']['source'] == 1 &&
           const {2, 3}.contains(play['event_data']['destination']))));
    final collectiveReplay = hasEvidence ? swlReplayErrorlessHalf(plays) : null;
    final actualBasesBefore = hasEvidence ? swlRealBasesBefore(plays) : const <Object?, Map<String, int>>{};
    final bases = <String, _Runner>{};
    final stintReplays = <int, SwlErrorlessHalf>{};
    final stintMisses = <int, int>{};
    final stintUnknownOuts = <int, int>{};
    var stint = 0;
    var actualOuts = 0;
    // An error may have already counted a theoretical out for a batter.
    // Retiring that same runner later cannot produce a second theoretical out.
    final retiredAfterError = <int, int>{};
    final ambiguousErrorOuts = <int, int>{};
    var missedOuts = 0;
    var unknownOuts = 0;
    var recorded = 0;
    var uncertainErrorAdvance = false;
    var unresolvedMixedError = false;
    var unresolvedDroppedStrike = false;
    final uncertainRunners = <String>{};
    var unidentifiedAdvance = false;
    String? activePitcher;
    for (final (playIndex, play) in plays.indexed) {
      final data = play['event_data'];
      if (data is! Map) continue;
      final type = play['event_type'];
      final pitcher = owners[play['version']];
      if (pitcher != null && pitcher != activePitcher) {
        activePitcher = pitcher;
        stintMisses[++stint] = missedOuts;
        stintUnknownOuts[stint] = unknownOuts;
        // A reliever starts from the real outs and occupied bases.
        final actualBases = actualBasesBefore[play['version']];
        if (actualBases != null) {
          stintReplays[stint] = swlReplayErrorlessHalf(
            plays.skip(playIndex), outs: actualOuts, runners: actualBases,
          );
        }
      }
      if (type == 'SUBSTITUTION') {
        final runner = bases.remove(data['outgoing_player_id']);
        final incoming = data['incoming_player_id'];
        if (runner != null && incoming is String) {
          bases[incoming] = runner;
          if (uncertainRunners.remove(data['outgoing_player_id'])) {
            uncertainRunners.add(incoming);
          }
        }
        continue;
      }
      if (type == 'RUNNER_REPLACE' && data['outgoing_player_id'] is String) {
        final runner = bases.remove(data['outgoing_player_id']);
        final incoming = data['incoming_player_id'] ?? data['runner_id'];
        if (runner != null && incoming is String) {
          bases[incoming] = runner;
          if (uncertainRunners.remove(data['outgoing_player_id'])) {
            uncertainRunners.add(incoming);
          }
        }
        continue;
      }
      if (type == 'GHOST_RUNNER') {
        final id = data['runner_id'] ?? data['player_id'];
        if (id is String) {
          bases[id] = (
            pitcher: pitcher,
            stint: stint,
            reachedOnError: false,
            uncertainReach: false,
            ghost: true,
          );
        }
      }

      final batter = data['batter_id'];
      final homer = type == 'HIT' && data['batter_base'] == 4;
      final completed = data['plate_appearance_completed'] == true;
      final error = type == 'ERROR';
      final compound = type == 'COMPOUND_OUT';
      final mixed = compound && swlIsMixedBatted(data);
      final mixedError = mixed && data['errors_added'] != 0;
      final droppedUncertain = swlIsDroppedStrike(type, data) &&
          data['advance_cause'] != 'WILD_PITCH';
      if (droppedUncertain) {
        // PB or unclassified uncaught K needs an errorless reconstruction.
        // It is not a fielding error and does not change actual outs.
        unresolvedDroppedStrike = true;
        uncertainErrorAdvance = true;
      }
      if (mixedError) {
        unresolvedMixedError = true;
        uncertainErrorAdvance = true;
        unknownOuts++;
      }
      final reached =
          type == 'HIT' || (compound && swlCompoundBatterReached(data)) ||
          (error && (data['batter_base'] as num? ?? 0) > 0) ||
          (type == 'BALL' && completed);
      final evidence = data['cl_evidence'];
      final sources = evidence is Map && evidence['sources'] is Map
          ? evidence['sources'] as Map : const {};
      final facts = evidence is Map && evidence['facts'] is Map
          ? evidence['facts'] as Map : const {};
      final priorUncertainty = {...uncertainRunners};
      final missesBeforePlay = missedOuts;
      final priorUnknownAdvance = uncertainErrorAdvance || unidentifiedAdvance;
      final alternate = <String, String>{
        for (final entry in sources.entries)
          if (entry.value is String && facts[entry.key] is String)
            entry.value as String: facts[entry.key] as String,
      };
      final batterFact = alternate[batter];
      final legacyError = !captureEnabled && sources.isEmpty;
      final wouldBeOut = legacyError || batterFact == 'OUT';
      final batterReachedWithoutError = error &&
          const {'FIRST', 'SECOND', 'THIRD'}.contains(batterFact);
      if (reached && batter is String) {
        uncertainRunners.remove(batter);
        // A compound play may replace an inherited runner. Do not assign a
        // run to the current pitcher until that responsibility is adjudicated.
        final retired = data['out_runner_ids'];
        final ambiguousOwner = compound && swlMixedHitBases(data) == 0 && (retired is! List ||
            retired.whereType<String>().where((id) => id != batter)
              .any((id) => bases[id]?.pitcher != pitcher));
        if (compound && (missedOuts > 0 || unknownOuts > 0 || priorUnknownAdvance)) {
          uncertainRunners.add(batter);
        }
        bases[batter] = (
          pitcher: ambiguousOwner ? null : pitcher,
          stint: stint,
          reachedOnError: error && wouldBeOut,
          uncertainReach: (error && !wouldBeOut && batterFact == null) ||
              (mixedError && swlMixedHitBases(data) == 0),
          ghost: false,
        );
      }
      if (error) {
        if (reached && !batterReachedWithoutError) {
          if (wouldBeOut) {
            missedOuts++;
          } else {
            unknownOuts++;
          }
        } else if (!reached) {
          unknownOuts++;
        }
        if (sources.isEmpty) {
          uncertainErrorAdvance = true;
        } else {
          const destination = {
            0: 'SCORED', 1: 'FIRST', 2: 'SECOND', 3: 'THIRD',
          };
          for (final (index, key) in const ['first_to','second_to','third_to'].indexed) {
            final runner = sources['${index + 1}'];
            final actual = data[key];
            if (runner is String &&
                alternate[runner] != (actual is num && actual < 0
                  ? 'OUT' : destination[actual])) {
              uncertainRunners.add(runner);
            }
          }
          if (batterReachedWithoutError &&
              destination[data['batter_base']] != batterFact && batter is String) {
            uncertainRunners.add(batter);
          }
        }
      }
      if (type == 'RUNNER_MOVE' &&
          ((evidence is Map && evidence['passed_ball'] == true) ||
           !const {'STEAL', 'WILD_PITCH'}.contains(data['advance_cause']))) {
        if (data['runner_id'] case final String id) {
          uncertainRunners.add(id);
        } else {
          unidentifiedAdvance = true;
        }
      }
      if (compound && (missedOuts > 0 || unknownOuts > 0 || priorUnknownAdvance ||
          priorUncertainty.isNotEmpty)) uncertainErrorAdvance = true;
      final scorers = data['scoring_player_ids'];
      final ids = scorers is List
          ? scorers.whereType<String>().toSet()
          : <String>{};
      final runs =
          (data['runs'] as num?)?.toInt() ?? (type == 'RUN' ? 1 : ids.length);
      recorded += runs;
      if (runs != ids.length) {
        _unknownCharge.add(team);
        _unknownTeamEarned.add(team);
      }
      for (final id in ids) {
        final runner = bases.remove(id);
        final uncertainAdvance =
            uncertainRunners.remove(id) ||
            unidentifiedAdvance ||
            uncertainErrorAdvance;
        final owner = runner?.pitcher;
        if (owner == null) {
          if (runner?.ghost == true) {
            _unknownGhostCharge.add(team);
          } else {
            _unknownCharge.add(team);
            _unknownTeamEarned.add(team);
          }
          continue;
        }
        final chargedPitcher = owner;
        (charged[team] ??= {}).update(chargedPitcher, (n) => n + 1, ifAbsent: () => 1);
        // The tiebreaker runner is an unearned run charged to the pitcher
        // credited at placement, even if a reliever inherits the runner.
        if (runner!.ghost) continue;
        // Retained runs in an appealed half need a fresh errorless review;
        // credit the responsible pitcher but do not reuse stale CL evidence.
        if (reviewAppeal) {
          final reviewed=_reviewForRun(retainedReview,id,chargedPitcher);
          if (reviewed?.pitcher==_EarnedStatus.earned &&
              reviewed?.team==_EarnedStatus.earned) {
            (earned[team] ??= {}).update(chargedPitcher,(n)=>n+1,ifAbsent:()=>1);
            teamEarned.update(team,(n)=>n+1,ifAbsent:()=>1);
          } else {
            (_unknownEarned[team] ??= {}).add(chargedPitcher);
            _unknownTeamEarned.add(team);
          }
          continue;
        }
        final ambiguousTeamOuts =
            ambiguousErrorOuts.values.fold<int>(0, (a, b) => a + b);
        final ambiguousPitcherOuts = ambiguousErrorOuts.entries
            .where((entry) => entry.key >= runner.stint)
            .fold<int>(0, (outs, entry) => outs + entry.value);
        final projected = actualOuts + missedOuts -
            retiredAfterError.values.fold<int>(0, (a, b) => a + b) -
            ambiguousTeamOuts;
        final pitcherOuts = actualOuts + missedOuts -
            (stintMisses[runner.stint] ?? 0) -
            retiredAfterError.entries
                .where((entry) => entry.key >= runner.stint)
                .fold<int>(0, (outs, entry) => outs + entry.value) -
            ambiguousPitcherOuts;
        _EarnedStatus infer(int certainOuts, int possibleOuts) {
          if (runner.reachedOnError || certainOuts >= 3) {
            return _EarnedStatus.unearned;
          }
          if (runner.uncertainReach || (uncertainAdvance && !homer) || possibleOuts >= 3) {
            return _EarnedStatus.unknown;
          }
          return _EarnedStatus.earned;
        }

        _EarnedStatus? onThisPlay(int certainOuts, int possibleOuts) {
          if (!error || sources.isEmpty) return null;
          final certainBeforePlay = certainOuts - (missedOuts - missesBeforePlay);
          if (certainBeforePlay >= 3) return _EarnedStatus.unearned;
          if (runner.uncertainReach || priorUnknownAdvance || priorUncertainty.contains(id)) {
            return _EarnedStatus.unknown;
          }
          if (alternate[id] == 'OUT') return _EarnedStatus.unearned;
          final extraPossibleOuts = sources.entries.where((entry) =>
            entry.key != '0' && entry.value != id &&
            (facts[entry.key] == null || facts[entry.key] == 'OUT')).length;
          if (alternate[id] == 'SCORED' && possibleOuts + extraPossibleOuts < 3) {
            return _EarnedStatus.earned;
          }
          // The evidence has no chronology for an out on this play.
          return _EarnedStatus.unknown;
        }

        final review = _reviewForRun(data['cl_reconstruction'], id, chargedPitcher);
        // The alternate errorless chronology of compound plays is not yet
        // certified. Preserve an unknown CL rather than inferring it.
        if (review == null && (unresolvedMixedError || unresolvedDroppedStrike || (compound &&
            (missedOuts > 0 || unknownOuts > 0 || priorUnknownAdvance ||
             priorUncertainty.contains(id)))) && !runner.reachedOnError) {
          (_unknownEarned[team] ??= {}).add(chargedPitcher);
          _unknownTeamEarned.add(team);
          continue;
        }
        _EarnedStatus? replayResult;
        // Only seed a trajectory when the official pre-play state is
        // errorless and the sole runner is identified by the saved evidence.
        if (type == 'RUNNER_MOVE' && evidence is Map &&
            evidence['passed_ball'] == true && sources.length == 1 &&
            sources.values.single == id && bases.isEmpty &&
            !runner.reachedOnError && !runner.uncertainReach &&
            !priorUnknownAdvance && priorUncertainty.isEmpty &&
            missesBeforePlay == 0 && unknownOuts == 0 &&
            ambiguousErrorOuts.isEmpty && retiredAfterError.isEmpty) {
          final base = int.tryParse('${sources.keys.single}');
          if (base != null && base >= 1 && base <= 3) {
            replayResult = switch (swlReplayPassedBallRun(
              plays, playIndex, id, base: base, outs: actualOuts,
            )) {
              SwlErrorlessRun.scored => _EarnedStatus.earned,
              SwlErrorlessRun.retired => _EarnedStatus.unearned,
              SwlErrorlessRun.unknown => null,
            };
          }
        }
        final teamReplayResult = switch (collectiveReplay?.result(id)) {
          SwlErrorlessRun.scored => _EarnedStatus.earned,
          SwlErrorlessRun.retired => _EarnedStatus.unearned,
          _ => null,
        };
        final pitcherReplayResult = switch (stintReplays[runner.stint]?.result(id)) {
          SwlErrorlessRun.scored => _EarnedStatus.earned,
          SwlErrorlessRun.retired => _EarnedStatus.unearned,
          _ => null,
        };
        final pitcherStatus = runner.reachedOnError
            ? _EarnedStatus.unearned
            : review?.pitcher ??
                (stintReplays[runner.stint]?.hasAmbiguousIdentity(id) == true
                    ? _EarnedStatus.unknown : null) ??
                pitcherReplayResult ?? replayResult ??
                onThisPlay(pitcherOuts, pitcherOuts + unknownOuts + ambiguousPitcherOuts -
                    (stintUnknownOuts[runner.stint] ?? 0)) ??
                infer(
                  pitcherOuts,
                  pitcherOuts + unknownOuts + ambiguousPitcherOuts -
                      (stintUnknownOuts[runner.stint] ?? 0),
                );
        final teamStatus = runner.reachedOnError
            ? _EarnedStatus.unearned
            : review?.team ??
                (collectiveReplay?.hasAmbiguousIdentity(id) == true
                    ? _EarnedStatus.unknown : null) ??
                teamReplayResult ?? replayResult ??
                onThisPlay(projected, projected + unknownOuts + ambiguousTeamOuts) ??
                infer(projected, projected + unknownOuts + ambiguousTeamOuts);
        if (pitcherStatus == _EarnedStatus.unknown) {
          (_unknownEarned[team] ??= {}).add(chargedPitcher);
        } else if (pitcherStatus == _EarnedStatus.earned) {
          (earned[team] ??= {}).update(chargedPitcher, (n) => n + 1, ifAbsent: () => 1);
        }
        if (teamStatus == _EarnedStatus.unknown) {
          _unknownTeamEarned.add(team);
        } else if (teamStatus == _EarnedStatus.earned) {
          teamEarned.update(team, (n) => n + 1, ifAbsent: () => 1);
        }
      }
      final retired = data['out_runner_ids'];
      final retiredIds = <String>{
        if (retired is List) ...retired.whereType<String>(),
        if (data['out_runner_id'] case final String id) id,
        if (const {'RUNNER_OUT', 'DOUBLE_PLAY', 'HIT'}.contains(type))
          if (data['runner_id'] case final String id) id,
      };
      var repeatedErrorOuts = 0;
      for (final id in retiredIds) {
        final runner = bases.remove(id);
        uncertainRunners.remove(id);
        if (runner != null && runner.reachedOnError) {
          repeatedErrorOuts++;
          retiredAfterError.update(runner.stint, (n) => n + 1, ifAbsent: () => 1);
        }
      }
      final playOuts =
          creditedOuts[play['version']] ??
          ((data['outs_added'] ?? data['outs']) as num?)?.toInt() ??
          (switch (type) {
            'DOUBLE_PLAY' => 2,
            'OUT' || 'SACRIFICE_FLY' || 'RUNNER_OUT' => 1,
            'STRIKE' when completed => 1,
            _ => 0,
          });
      actualOuts += playOuts;
      // An out on a play with an error may depend on the extra advance
      // created by that error. Preserve the possible out without treating
      // it as certain in the reconstruction.
      if (error && playOuts > repeatedErrorOuts) {
        ambiguousErrorOuts.update(stint, (n) => n + playOuts - repeatedErrorOuts,
            ifAbsent: () => playOuts - repeatedErrorOuts);
      }
    }
    return recorded;
  }
}
