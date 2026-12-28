import 'dart:math';

/// Candidate gate: enable only after the exact server migration is approved,
/// installed and tested. Never emulate a double challenge with two client RPCs.
const swlDoubleAgendaEnabled = bool.fromEnvironment('SWL_DOUBLE_AGENDA_ENABLED');

DateTime swlDoubleSecondStart(DateTime first) =>
    first.toUtc().add(const Duration(hours: 3));

String swlDoubleRequestId() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0,8)}-${hex.substring(8,12)}-${hex.substring(12,16)}-${hex.substring(16,20)}-${hex.substring(20)}';
}

Map<String, dynamic> swlDoubleChallengeParams(Map<String, String> draft) {
  final request = draft['doubleRequestId'];
  final home = draft['homeId'];
  final away = draft['awayId'];
  final at = DateTime.tryParse(draft['scheduledAt'] ?? '');
  if (request == null || home == null || away == null || home == away || at == null) {
    throw ArgumentError('Borrador de doble jornada incompleto');
  }
  return {
    'p_request_id': request,
    'p_home_team_id': home,
    'p_away_team_id': away,
    'p_scheduled_at': at.toUtc().toIso8601String(),
    'p_stadium': draft['play'],
    'p_stadium_id': draft['stadiumId'],
  };
}

bool swlDoubleResponseComplete(Object? value) =>
    value is Map && value['first'] is String && value['second'] is String &&
    (value['first'] as String).isNotEmpty && (value['second'] as String).isNotEmpty &&
    value['first'] != value['second'];
