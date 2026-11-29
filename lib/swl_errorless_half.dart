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
  bool _uncertain = false;

  Map<String, int>? get knownBases =>
      _uncertain || _outs >= 3 ? null : Map.unmodifiable(_runners);

  void markUncertain() => _uncertain = true;

  SwlErrorlessRun result(String id) {
    if (_scored.contains(id)) return SwlErrorlessRun.scored;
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
    final outs = destinations.values.where((n) => n == 0).length;
    final crosses = destinations.values.contains(4);
    final endsHalf = _outs + outs >= 3;
    if (crosses && endsHalf &&
        (forceThirdOut == null || (!forceThirdOut && order == null))) {
      markUncertain();
      return;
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
    apply({for (final id in _runners.keys) id: 4, batter: 4}, batter: batter);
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

  void ordinaryOut() {
    if (!_uncertain && _outs < 3) _outs++;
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
  for (final play in plays) {
    final data = play['event_data'];
    if (data is! Map) {
      replay.markUncertain();
      break;
    }
    final batter = data['batter_id'];
    final type = play['event_type'];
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
      replay.ordinaryOut();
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
      continue;
    } else {
      replay.markUncertain();
      break;
    }
  }
  return replay;
}
