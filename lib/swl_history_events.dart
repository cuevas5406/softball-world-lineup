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
  return '$label anulado';
}

/// Ordinary hit reversal is advertised only when the server captured the prior state.
bool swlIsCapturedHitUndo(Map<String, dynamic>? event) {
  final data = event?['event_data'];
  return _historyType(event?['event_type']) == 'HIT' &&
      data is Map && data['hit_undo_available'] == true;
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
  if ((swlIsCapturedHitUndo(last) && lastVersion == gameVersion) ||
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
