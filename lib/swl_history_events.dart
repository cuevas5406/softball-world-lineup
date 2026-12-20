/// The server stores an uncaught third strike as a compound event:
/// one K, with zero or one actual out.
bool swlIsDroppedStrike(Object? type, Map data) =>
    type == 'COMPOUND_OUT' && data['play_kind'] == 'DROPPED_THIRD_STRIKE';

/// Versions of visible PF105 events used to reconcile per-pitch totals.
Set<int> swlDroppedStrikeVersions(Iterable<Map<String, dynamic>> events) {
  final reverted = <int>{
    for (final event in events)
      if (event['event_type'] == 'UNDO_OUT' && event['event_data'] is Map)
        if (swlHistoryVersion(event['event_data']['reverts_version']) case final int v) v,
  };
  return {
    for (final event in events)
      if (event['event_data'] case final Map data)
        if (swlIsDroppedStrike(event['event_type'], data))
          if (swlHistoryVersion(event['version']) case final int v when !reverted.contains(v)) v,
  };
}

/// A mixed batted ball stores the credited hit separately from final bases.
bool swlIsMixedBatted(Map data) => data['play_kind'] == 'MIXED_BATTED';

int swlMixedHitBases(Map data) {
  final bases = data['batter_base'];
  return swlIsMixedBatted(data) && bases is int && bases >= 1 && bases <= 3
      ? bases : 0;
}

(String, String) swlMixedHistoryLabel(Map data) {
  final bases = swlMixedHitBases(data);
  final error = data['errors_added'] == 1;
  final (notation, name) = switch (bases) {
    1 => ('H1', 'Sencillo'),
    2 => ('H2', 'Doble'),
    3 => ('H3', 'Triple'),
    _ => ('E', 'Error defensivo'),
  };
  return (error && bases > 0 ? '$notation+E' : notation,
      error && bases > 0 ? '$name + error defensivo' : name);
}

/// Compound outs use the same defensive double-play participation rule,
/// but a triple play must not be mislabeled as a double.
bool swlIsDoublePlayEvent(Object? type, Map data) =>
    type == 'DOUBLE_PLAY' || (type == 'COMPOUND_OUT' &&
      data['play_kind'] == 'DOUBLE_PLAY' && data['outs_added'] == 2);

bool swlCompoundBatterReached(Map data) {
  final safe = data['safe_destinations'];
  if (safe is! Map) return false;
  final destination = safe['0'];
  return destination is int && destination >= 1 && destination <= 4;
}

bool swlCompoundAtBat(Map data) =>
    data['plate_appearance_completed'] == true && data['ab'] == 1 && data['sf'] == 0;

bool swlCompoundSacrifice(Map data) =>
    data['plate_appearance_completed'] == true && data['ab'] == 0 && data['sf'] == 1;

String swlCompoundRetirementDetail(Map data) {
  final retirements = data['retirements'];
  if (retirements is! List) return '';
  final details = <String>[];
  for (final retirement in retirements) {
    if (retirement is! Map) return '';
    final source = switch (retirement['source']) {
      0 => 'bateador', 1 => 'corredor de 1B', 2 => 'corredor de 2B',
      3 => 'corredor de 3B', _ => null,
    };
    final destination = switch (retirement['at_base']) {
      0 => 'atrapada', 1 => 'primera', 2 => 'segunda',
      3 => 'tercera', 4 => 'home', _ => null,
    };
    if (source == null || destination == null) return '';
    details.add('$source: out en $destination');
  }
  final safe = data['safe_destinations'];
  if (swlCompoundBatterReached(data) && safe is Map) {
    details.add(safe['0'] == 4 ? 'bateador anota' : 'bateador a ${safe['0']}B');
  }
  return details.join(' · ');
}

/// A pitch is shown only if the stored event completed the plate appearance.
/// All other event types, including actions by runners, keep their entries.
bool swlIsHistoryPlay(Map<String, dynamic> event) {
  final type = event['event_type']?.toString().trim().toUpperCase();
  if (type == 'FOUL') return false;
  if (type != 'BALL' && type != 'STRIKE') return true;
  final data = event['event_data'];
  return data is Map && data['plate_appearance_completed'] == true;
}

int? swlHistoryVersion(Object? value) => int.tryParse('$value');

String? _historyType(Object? value) => value?.toString().trim().toUpperCase();

(String, String) swlHistoryLabel(
  Object? action,
  Map<dynamic, dynamic> data,
) => switch (_historyType(action)) {
  'HIT' => switch (int.tryParse('${data['batter_base']}')) {
    1 => ('H1', 'Sencillo'),
    2 => ('H2', 'Doble'),
    3 => ('H3', 'Triple'),
    4 => ('HR', 'Jonrón'),
    _ => ('H', 'Hit'),
  },
  'BALL' => ('BB', 'Base por bolas'),
  'STRIKE' => ('K', 'Ponche'),
  'OUT' => ('O', 'Out'),
  'SUBSTITUTION' => ('SUST', 'Sustitución'),
  'GHOST_RUNNER' => ('CF', 'Corredor fantasma en segunda'),
  'RUNNER_MOVE' => ('AV', 'Movimiento de corredor'),
  'RUNNER_OUT' => ('O', int.tryParse('${data['destination']}') == 0
      ? 'Out en Home' : 'Out del corredor'),
  'DOUBLE_PLAY' => ('DP', 'Doble play'),
  'COMPOUND_OUT' => switch (data['play_kind']) {
    'MIXED_BATTED' => swlMixedHistoryLabel(data),
    'DROPPED_THIRD_STRIKE' => switch (data['advance_cause']) {
      'WILD_PITCH' => ('K+WP', 'Tercer strike no retenido · WP'),
      'PASSED_BALL' => ('K+PB', 'Tercer strike no retenido · PB'),
      _ => ('K', 'Tercer strike no retenido'),
    },
    'FIELDER_CHOICE' => ('FC', 'Selección del fildeador'),
    'DOUBLE_PLAY' => ('DP', 'Doble play'),
    'TRIPLE_PLAY' => ('TP', 'Triple play'),
    'BATTED_OUT' when swlCompoundSacrifice(data) => ('SF', 'Fly de sacrificio'),
    'BATTED_OUT' => ('O', 'Out'),
    _ => ('O', 'Jugada compuesta'),
  },
  'SACRIFICE_FLY' => ('SF', 'Fly de sacrificio'),
  'RUN' => ('CARRERA', 'Carrera registrada'),
  'ERROR' => ('E', 'Error registrado'),
  _ => ('JUGADA', 'Evento del partido'),
};

String swlHistoryUndoLabel(
  Map<dynamic, dynamic> data,
  Map<String, dynamic>? original,
) {
  final type = _historyType(original?['event_type'] ?? data['reverts_type']);
  final originalData = original?['event_data'];
  final (notation, label) = swlHistoryLabel(
    type, originalData is Map ? originalData : const {},
  );
  if (notation == 'JUGADA') return 'Jugada anulada';
  if (type == 'BALL') return '$label anulada';
  if (type == 'SUBSTITUTION') return '$label anulada';
  if (type == 'RUN') return 'Carrera anulada';
  if (originalData is Map && swlIsDroppedStrike(type, originalData)) return 'Ponche no retenido anulado';
  if (type == 'COMPOUND_OUT' && originalData is Map && swlIsMixedBatted(originalData)) return 'Jugada mixta anulada';
  if (type == 'COMPOUND_OUT' && notation == 'FC') return '$label anulada';
  return '$label anulado';
}

/// Ordinary hit reversal is advertised only when the server captured the prior state.
bool swlIsCapturedHitUndo(Map<String, dynamic>? event) {
  final data = event?['event_data'];
  return _historyType(event?['event_type']) == 'HIT' &&
      data is Map && data['hit_undo_available'] == true;
}

bool swlIsCapturedCompoundUndo(Map<String, dynamic>? event) {
  final data = event?['event_data'];
  return _historyType(event?['event_type']) == 'COMPOUND_OUT' &&
      data is Map && data['compound_undo_available'] == true;
}

/// Administrative cancellation decisions never identify the play to reverse.
/// The server validates any intervening versions before reversing a double play.
Map<String, dynamic>? swlLastUndoEvent(
  Iterable<Map<String, dynamic>> events,
  int gameVersion,
) {
  Map<String, dynamic>? last;
  var lastVersion = -1;
  for (final event in events) {
    final type = _historyType(event['event_type']);
    if (type == 'CANCEL_REQUEST' || type == 'CANCEL_REJECT') continue;
    final version = swlHistoryVersion(event['version']);
    if (version == null || version > gameVersion || version < lastVersion) {
      continue;
    }
    last = event;
    lastVersion = version;
  }
  if (last == null) return null;
  final type = _historyType(last['event_type']);
  final data = last['event_data'];
  if (((swlIsCapturedHitUndo(last) || swlIsCapturedCompoundUndo(last)) && lastVersion == gameVersion) ||
      type == 'DOUBLE_PLAY' ||
      (const {'HIT', 'ERROR', 'RUNNER_OUT', 'SACRIFICE_FLY', 'STRIKE'}.contains(type) &&
          data is Map && data['third_out_undo_available'] == true) ||
      (type == 'OUT' && data is Map && data['scope'] == 'basic_counters')) {
    return last;
  }
  return null;
}


/// Remove reverted versions from presentation while keeping the audit events
/// available to callers that reconcile official statistics or Undo.
List<Map<String, dynamic>> swlVisibleHistory(
  Iterable<Map<String, dynamic>> events,
  int officialVersion,
) {
  final rows = events.where((event) {
    final version = swlHistoryVersion(event['version']);
    return version == null || version <= officialVersion;
  }).toList();
  final reverted = <int>{
    for (final event in rows)
      if (_historyType(event['event_type']) == 'UNDO_OUT')
        if (event['event_data'] case final Map data)
          if (swlHistoryVersion(data['reverts_version']) case final int version)
            version,
  };
  return [
    for (final event in rows)
      if (_historyType(event['event_type']) != 'UNDO_OUT' &&
          !reverted.contains(swlHistoryVersion(event['version'])) &&
          swlIsHistoryPlay(event))
        event,
  ];
}


String? swlHistoryFieldingRoute(Object? value) {
  const positions = {
    'P': 1, 'C': 2, '1B': 3, '2B': 4, '3B': 5, 'SS': 6,
    'LF': 7, 'CF': 8, 'RF': 9, 'SF': 10,
  };
  if (value is! List || value.isEmpty || value.length > positions.length ||
      value.any((position) => !positions.containsKey(position))) return null;
  return value.map((position) => positions[position]).join('-');
}
