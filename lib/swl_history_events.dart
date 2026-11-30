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
