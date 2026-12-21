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
          (_unknownEarned[team] ??= {}).add(chargedPitcher);
          _unknownTeamEarned.add(team);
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
