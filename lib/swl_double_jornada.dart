import 'dart:math';
import 'package:supabase_flutter/supabase_flutter.dart';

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

const swlDoubleFirstPendingMessage = 'Finaliza el partido 1 de 2 antes de abrir el segundo.';

class SwlDoubleFirstPending implements Exception {
  const SwlDoubleFirstPending();
  @override
  String toString() => swlDoubleFirstPendingMessage;
}

/// Same terminal condition as the installed server start guard. Never infer
/// release from the scheduled time, a PIN, or another game of the same teams.
bool swlDoubleFirstFinished(Map<String, dynamic> challenge,
    Iterable<Map<String, dynamic>> firstCandidates) {
  if (challenge['swl_double_number'] != 2) return true;
  final pair = challenge['swl_double_id'];
  if (pair is! String || pair.isEmpty) return false;
  final first = firstCandidates.where((row) =>
      row['swl_double_id'] == pair && row['swl_double_number'] == 1).toList();
  return first.length == 1 &&
      first.single['status'] == 'ACCEPTED' &&
      first.single['game_id'] is String &&
      (first.single['game_id'] as String).isNotEmpty &&
      const ['FINAL', 'OFFICIAL'].contains(first.single['linked_game_status']);
}

/// Re-read before navigating: a cached Agenda can be stale after undo.
Future<void> swlAssertDoubleChallengeReady(SupabaseClient client,
    Map<String, dynamic> challenge) async {
  if (!swlDoubleAgendaEnabled || challenge['swl_double_number'] != 2) return;
  final pair = challenge['swl_double_id'];
  if (pair is! String || pair.isEmpty) throw const SwlDoubleFirstPending();
  final first = await client.from('swl_v56_challenges')
      .select('swl_double_id,swl_double_number,status,game_id')
      .eq('swl_double_id', pair).eq('swl_double_number', 1)
      .maybeSingle().timeout(const Duration(seconds: 8));
  final id = first?['game_id'];
  if (first == null || first['status'] != 'ACCEPTED' || id is! String || id.isEmpty) {
    throw const SwlDoubleFirstPending();
  }
  final game = await client.from('swl_live_games').select('status')
      .eq('id', id).maybeSingle().timeout(const Duration(seconds: 8));
  if (!swlDoubleFirstFinished(challenge, [
    {...first, 'linked_game_status': game?['status']},
  ])) throw const SwlDoubleFirstPending();
}

/// Apply the same gate to manager access by PIN or saved game. A standalone
/// match has no linked second challenge and remains unaffected.
Future<void> swlAssertDoubleGameReady(SupabaseClient client, String gameId) async {
  if (!swlDoubleAgendaEnabled) return;
  final second = await client.from('swl_v56_challenges')
      .select('swl_double_id,swl_double_number,status,game_id')
      .eq('game_id', gameId).eq('swl_double_number', 2)
      .maybeSingle().timeout(const Duration(seconds: 8));
  if (second != null) await swlAssertDoubleChallengeReady(client, second);
}
