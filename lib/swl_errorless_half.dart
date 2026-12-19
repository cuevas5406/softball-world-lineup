/// A separate base/outs state for an errorless replay. A missing destination
/// suspends that replay; previously established outcomes remain valid.
enum SwlErrorlessRun { scored, retired, unknown }

class SwlErrorlessHalf {
  SwlErrorlessHalf({required int outs, required Map<String, int> runners})
    : _outs = outs,
      _runners = Map.of(runners);

  int _outs;
  final Map<String, int> _runners;
  final _scored = <String>{};
  final _retired = <String>{};
  final _pendingHitScore = <String>{};
  final _reusedIdentity = <String>{};
  bool _uncertain = false;

  Map<String, int>? get knownBases =>
      _uncertain || _outs >= 3 || _pendingHitScore.isNotEmpty
          ? null : Map.unmodifiable(_runners);

  void markUncertain() => _uncertain = true;

  bool hasAmbiguousIdentity(String id) => _reusedIdentity.contains(id);

  SwlErrorlessRun result(String id) {
    if (hasAmbiguousIdentity(id)) return SwlErrorlessRun.unknown;
    if (_scored.contains(id)) return SwlErrorlessRun.scored;
    if (_pendingHitScore.contains(id)) return SwlErrorlessRun.unknown;
    if (_retired.contains(id) || (_outs >= 3 && !_uncertain)) {
      return SwlErrorlessRun.retired;
    }
    return SwlErrorlessRun.unknown;
  }

  /// Applies a complete set of independently established destinations.
  /// 0 = out, 1–3 = base, 4 = scored. An ordered list is required to
  /// resolve a time play when the same play may end the half.
  void apply(
    Map<String, int> destinations, {
    String? batter,
    List<String>? order,
    bool? forceThirdOut,
  }) {
    if (batter != null && (_scored.contains(batter) || _retired.contains(batter) ||
        _pendingHitScore.contains(batter))) {
      _reusedIdentity.add(batter);
    }
    if (_uncertain || _outs >= 3) return;
    final expected = {..._runners.keys, if (batter != null) batter};
    final occupied = destinations.values.where((n) => n >= 1 && n <= 3);
    if ((batter != null && _runners.containsKey(batter)) ||
        destinations.length != expected.length ||
        !expected.every(destinations.containsKey) ||
        (order != null && (order.length != expected.length ||
          order.toSet().length != expected.length || !order.every(expected.contains))) ||
        destinations.values.any((n) => n < 0 || n > 4) ||
        occupied.toSet().length != occupied.length ||
        _runners.entries.any((e) =>
          destinations[e.key]! > 0 && destinations[e.key]! < e.value)) {
      markUncertain();
      return;
    }
    // The counterfactual must respect the original order of the runners.
    // A trailing runner cannot be credited home while a surviving runner
    // ahead of them remains on a base.
    final ranks = <String,int>{..._runners, if (batter != null) batter:0};
    var lastDestination = 0;
    for (final id in expected.toList()..sort((a,b)=>ranks[a]!.compareTo(ranks[b]!))) {
      final dest = destinations[id]!;
      if (dest == 0) continue;
      if (dest < lastDestination) {
        markUncertain();
        return;
      }
      lastDestination = dest;
    }
    final outs = destinations.values.where((n) => n == 0).length;
    final crosses = destinations.values.contains(4);
    final endsHalf = _outs + outs >= 3;
    if (crosses && endsHalf &&
        (forceThirdOut == null || (!forceThirdOut && order == null))) {
      markUncertain();
      return;
    }
    // In a terminal time play a runner behind the third-out runner
    // cannot score. Treat contradictory independent evidence as unknown.
    if (crosses && endsHalf && forceThirdOut == false && order != null) {
      var runningOuts = _outs;
      for (final (index, id) in order.indexed) {
        if (destinations[id] == 0 && ++runningOuts == 3) {
          if (order.take(index).any((scorer) => destinations[scorer] == 4 &&
              ranks[scorer]! <= ranks[id]!)) {
            markUncertain();
            return;
          }
          break;
        }
      }
    }
    _runners.clear();
    for (final id in order ?? destinations.keys) {
      if (_outs >= 3) break;
      switch (destinations[id]) {
        case 0:
          _outs++;
          _retired.add(id);
        case 4:
          if (!endsHalf || forceThirdOut == false) _scored.add(id);
        case final int base:
          _runners[id] = base;
      }
    }
  }

  void homeRun(String batter) {
    if (_pendingHitScore.contains(batter)) {
      _reusedIdentity.add(batter);
      markUncertain();
      return;
    }
    apply({for (final id in _runners.keys) id: 4, batter: 4}, batter: batter);
    if (!_uncertain && _outs < 3) {
      _scored.addAll(_pendingHitScore);
      _pendingHitScore.clear();
    }
  }

  // A clean single recorded a score after a passed-ball advance. Without
  // that advance the forced runner may still be on base or already home.
  // Keep the identity separate until a play proves the run without needing
  // the exact destination. Never put it back into the official run list.
  void deferHitScore(String runner, String batter) {
    if (_uncertain || _outs >= 3) return;
    _runners.remove(runner);
    _pendingHitScore.add(runner);
    apply({batter: 1}, batter: batter);
  }

  void walk(String batter) {
    final byBase = {for (final e in _runners.entries) e.value: e.key};
    final destinations = Map<String, int>.of(_runners);
    for (var base = 1; base <= 3; base++) {
      final id = byBase[base];
      if (id == null) break;
      destinations[id] = base + 1;
    }
    apply({...destinations, batter: 1}, batter: batter);
  }

  void replace(String outgoing, String incoming) {
    if (outgoing == incoming) return;
    if (_runners.containsKey(incoming) || _scored.contains(incoming) ||
        _retired.contains(incoming)) {
      markUncertain();
      return;
    }
    if (_runners.remove(outgoing) case final int base) _runners[incoming] = base;
    if (_scored.remove(outgoing)) _scored.add(incoming);
    if (_retired.remove(outgoing)) _retired.add(incoming);
  }

  void ordinaryOut([String? batter]) {
    if (batter != null && (_scored.contains(batter) || _retired.contains(batter) ||
        _pendingHitScore.contains(batter))) {
      _reusedIdentity.add(batter);
    }
    if (!_uncertain && _outs < 3) {
      _outs++;
      if (batter != null) _retired.add(batter);
    }
  }
}

/// Replays an explicitly identified passed-ball scorer as a virtual runner.
/// The seed is valid only when the prior half can be matched exactly, and
/// subsequent non-deterministic plays require independent destinations.
SwlErrorlessRun swlReplayPassedBallRun(
  List<Map<String, dynamic>> plays,
  int start,
  String scorer, {
  required int base,
  required int outs,
}) {
  final replay = swlReplayErrorlessHalf(
    plays.skip(start + 1), outs: outs, runners: {scorer: base},
  );
  return replay.result(scorer);
}

/// Replays all runners in the alternative state. Results already certified
/// survive the first incomplete or contradictory event.
SwlErrorlessHalf swlReplayErrorlessHalf(
  Iterable<Map<String, dynamic>> plays, {
  int outs = 0,
  Map<String, int> runners = const {},
}) {
  final replay = SwlErrorlessHalf(outs: outs, runners: runners);
  (String, int)? passedBall;
  for (final play in plays) {
    final data = play['event_data'];
    if (data is! Map) {
      replay.markUncertain();
      break;
    }
    final batter = data['batter_id'];
    final type = play['event_type'];
    if (replay._pendingHitScore.isNotEmpty &&
        !(type == 'HIT' && data['batter_base'] == 4 &&
          (data['outs_added'] ?? data['outs'] ?? 0) == 0 &&
          data['third_out'] != true) &&
        type != 'OUT' && type != 'PITCHER_CHANGE' && type != 'UNDO_OUT' &&
        !(type == 'STRIKE' && data['plate_appearance_completed'] == true) &&
        !(const {'BALL', 'STRIKE', 'FOUL'}.contains(type) &&
          data['plate_appearance_completed'] != true)) {
      replay.markUncertain();
      break;
    }
    if (data['cl_errorless'] case final Map facts) {
      final moves = facts['destinations'];
      if (moves is! Map || moves.entries.any((e) => e.key is! String || e.value is! int)) {
        replay.markUncertain();
        break;
      }
      final order = facts['order'];
      final force = facts['force_third_out'];
      replay.apply(
        Map<String, int>.from(moves),
        batter: batter is String ? batter : null,
        order: order is List && order.every((id) => id is String)
            ? order.cast<String>() : null,
        forceThirdOut: force is bool ? force : null,
      );
    } else if (type == 'HIT' && data['batter_base'] == 4 && batter is String) {
      replay.homeRun(batter);
    } else if (type == 'HIT' && batter is String && replay._runners.isEmpty &&
        data['batter_base'] is int) {
      replay.apply({batter: data['batter_base'] as int}, batter: batter);
    } else if (type == 'HIT' && data['batter_base'] == 1 &&
        batter is String && passedBall != null &&
        replay._runners.length == 1 && replay._runners[passedBall.$1] == 1 &&
        passedBall.$1 != batter &&
        (data['outs_added'] ?? data['outs'] ?? 0) == 0 &&
        data['third_out'] != true &&
        data['runs'] == 1 &&
        data['scoring_player_ids'] is List &&
        (data['scoring_player_ids'] as List).length == 1 &&
        (data['scoring_player_ids'] as List).single == passedBall.$1 &&
        data[passedBall.$2 == 2 ? 'second_to' : 'third_to'] == 0) {
      replay.deferHitScore(passedBall.$1, batter);
      passedBall = null;
    } else if (type == 'ERROR' && data['cl_evidence'] is Map) {
      final evidence = data['cl_evidence'] as Map;
      final facts = evidence['facts'];
      final sources = evidence['sources'];
      if (facts is! Map || sources is! Map || batter is! String ||
          sources['0'] != batter || replay._runners.entries.any((e) =>
              sources['${e.value}'] != e.key)) {
        replay.markUncertain();
        break;
      }
      const bases = {'OUT': 0, 'FIRST': 1, 'SECOND': 2, 'THIRD': 3, 'SCORED': 4};
      replay.apply({
        for (final id in [...replay._runners.keys, batter])
          for (final entry in sources.entries.where((e) => e.value == id))
            if (bases[facts[entry.key]] case final int destination) id: destination,
      }, batter: batter);
    } else if (type == 'BALL' && data['plate_appearance_completed'] == true && batter is String) {
      replay.walk(batter);
    } else if (type == 'OUT' ||
        (type == 'STRIKE' && data['plate_appearance_completed'] == true)) {
      replay.ordinaryOut(batter is String ? batter : null);
    } else if (const {'RUNNER_REPLACE', 'SUBSTITUTION'}.contains(type)) {
      final outgoing = data['outgoing_player_id'];
      final incoming = data['incoming_player_id'] ?? data['runner_id'];
      if (outgoing is! String || incoming is! String) {
        replay.markUncertain();
        break;
      }
      replay.replace(outgoing, incoming);

    } else if (type == 'UNDO_OUT' || type == 'PITCHER_CHANGE' ||
        (const {'BALL', 'STRIKE', 'FOUL'}.contains(type) &&
          data['plate_appearance_completed'] != true)) {
      continue;
    } else if (type == 'RUNNER_MOVE' &&
        (data['advance_cause'] == 'PASSED_BALL' ||
          (data['cl_evidence'] is Map && data['cl_evidence']['passed_ball'] == true))) {
      final runner = data['runner_id'];
      final destination = data['destination'];
      passedBall = runner is String && replay._runners[runner] == 1 &&
              data['source'] == 1 && (destination == 2 || destination == 3)
          ? (runner, destination as int) : null;
      continue;
    } else {
      replay.markUncertain();
      break;
    }
  }
  return replay;
}

/// Returns occupied bases before each play as long as the actual history
/// contains enough information to identify them. Used to seed relievers.
Map<Object?, Map<String, int>> swlRealBasesBefore(
  List<Map<String, dynamic>> plays,
) {
  final result = <Object?, Map<String, int>>{};
  var runners = <String, int>{};
  for (final play in plays) {
    result[play['version']] = Map.unmodifiable(runners);
    final data = play['event_data'];
    if (data is! Map) break;
    final type = play['event_type'];
    final batter = data['batter_id'];
    if (type == 'HIT' && data['batter_base'] == 4) {
      runners = {};
    } else if (type == 'HIT' || type == 'ERROR') {
      final batterBase = data['batter_base'];
      if (batter is! String || batterBase is! int || batterBase < 1 || batterBase > 3) break;
      final next = <String, int>{batter: batterBase};
      var complete = true;
      for (final entry in runners.entries) {
        final destination = data[const ['first_to','second_to','third_to'][entry.value - 1]];
        if (destination is! int || destination > 3) {
          complete = false;
          break;
        }
        if (destination > 0) next[entry.key] = destination;
      }
      if (!complete || next.values.toSet().length != next.length) break;
      runners = next;
    } else if (type == 'RUNNER_MOVE') {
      final runner = data['runner_id'];
      final destination = data['destination'];
      if (runner is! String || !runners.containsKey(runner) || destination is! int ||
          destination < 0 || destination > 3) break;
      runners.remove(runner);
      if (destination > 0) {
        if (runners.containsValue(destination)) break;
        runners[runner] = destination;
      }
    } else if (type == 'GHOST_RUNNER') {
      final runner = data['runner_id'] ?? data['player_id'];
      if (runner is! String || runners.containsKey(runner) || runners.containsValue(2)) break;
      runners[runner] = 2;
    } else if (const {'RUNNER_REPLACE','SUBSTITUTION'}.contains(type)) {
      final outgoing = data['outgoing_player_id'];
      final incoming = data['incoming_player_id'] ?? data['runner_id'];
      if (outgoing is! String || incoming is! String) break;
      if (runners.remove(outgoing) case final int base) {
        if (runners.containsKey(incoming)) break;
        runners[incoming] = base;
      }
    } else if (type == 'BALL' && data['plate_appearance_completed'] == true) {
      if (batter is! String) break;
      final next = SwlErrorlessHalf(outs: 0, runners: runners)..walk(batter);
      final bases = next.knownBases;
      if (bases == null) break;
      runners = Map.of(bases);
    } else if (type == 'COMPOUND_OUT') {
      // This is the real history, not the hypothetical errorless state.
      final safe = data['safe_destinations'];
      final retirements = data['retirements'];
      final retiredIds = data['out_runner_ids'];
      if (batter is! String || safe is! Map || retirements is! List ||
          retiredIds is! List || retirements.length != retiredIds.length ||
          runners.containsKey(batter)) break;
      final participants = {0: batter, for (final entry in runners.entries) entry.value: entry.key};
      final seen = <int>{};
      final next = <String, int>{};
      var valid = true;
      for (final (index, out) in retirements.indexed) {
        if (out is! Map || out['source'] is! int) { valid = false; break; }
        final source = out['source'] as int;
        if (!participants.containsKey(source) || participants[source] != retiredIds[index] || !seen.add(source)) {
          valid = false; break;
        }
      }
      for (final entry in safe.entries) {
        final source = int.tryParse('${entry.key}');
        final destination = entry.value;
        if (source == null || participants[source] == null || !seen.add(source) ||
            destination is! int || destination < 1 || destination > 4 ||
            (destination < 4 && next.containsValue(destination))) {
          valid = false; break;
        }
        if (destination < 4) next[participants[source]!] = destination;
      }
      if (!valid || seen.length != participants.length) break;
      runners = next;
    } else if (type == 'RUNNER_OUT' || type == 'DOUBLE_PLAY') {
      final runner = data['runner_id'];
      if (runner is! String || runners.remove(runner) == null) break;
      if (type == 'DOUBLE_PLAY' && data['advances'] is Map) {
        final advances = data['advances'] as Map;
        final next = <String, int>{};
        var complete = true;
        for (final e in runners.entries) {
          final to = advances['${e.value}'] ?? e.value;
          if (to is! int || to < 0 || to > 3) {
            complete = false;
            break;
          }
          if (to > 0) next[e.key] = to;
        }
        if (!complete || next.values.toSet().length != next.length) break;
        runners = next;
      }
    } else if (!const {'BALL','STRIKE','FOUL','OUT','UNDO_OUT','PITCHER_CHANGE'}.contains(type)) {
      break;
    }
  }
  return result;
}
