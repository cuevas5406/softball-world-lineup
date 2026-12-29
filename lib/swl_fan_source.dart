import 'package:supabase_flutter/supabase_flutter.dart';

import 'swl_official_box_score.dart' show swlRows;
import 'swl_sports_photo.dart';

Future<Map<String, dynamic>?> swlReadFanSource(
  SupabaseClient client, String gameId,
) async {
  try {
    final row = await client.rpc('swl_v59_fan_game', params: {
      'p_game_id': gameId,
    }).timeout(const Duration(seconds: 8));
    if (row is! Map || row['game'] is! Map) {
      throw StateError('Marcador público no disponible.');
    }
    return Map<String, dynamic>.from(row);
  } on PostgrestException catch (error) {
    if (error.code == 'PGRST202' || error.code == '42883') return null;
    rethrow;
  }
}

Map<String, Map<String, dynamic>> swlFanGamePlayers(Map<String, dynamic> source) => {
  for (final row in swlRows(source['players']))
    if (row['id'] case final String id) id: row,
};

List<String> swlFanPitcherOrder(Map<String, dynamic> source, String teamId) => {
  for (final change in swlRows(source['changes']).where((row) => row['team_id'] == teamId)) ...[
    if (change['old_pitcher_id'] case final String id) id,
    if (change['new_pitcher_id'] case final String id) id,
  ],
  for (final lineup in swlRows(source['lineups']).where((row) => row['team_id'] == teamId))
    if (lineup['pitcher_id'] case final String id) id,
}.toList();

String swlFanPlayerName(Map<String, dynamic>? player, String fallback) {
  final name = '${player?['first_name'] ?? ''} ${player?['last_name'] ?? ''}'.trim();
  return name.isEmpty ? fallback : name;
}

Future<List<Map<String, dynamic>>> swlFanDirectory(
  SupabaseClient client, {
  String? term, String? playerId, String? teamId, int? offset,
}) async {
  final params = <String, dynamic>{
    if (term != null) 'p_term': term,
    if (playerId != null) 'p_player_id': playerId,
  };
  try {
    final rows = await client.rpc('swl_v59_fan_players', params: {
      ...params,
      if (teamId != null) 'p_team_id': teamId,
      if (offset != null) 'p_offset': offset,
    }).timeout(const Duration(seconds: 10));
    final result = swlRows(rows);
    if (!swlSportsPhotoEnabled) return result;
    final photos = await swlSportsPhotoUrls(client, result.map((row) => row['id']).whereType<String>());
    return [
      for (final row in result)
        {...row, if (photos[row['id']] case final String url) 'photo_url': url},
    ];
  } on PostgrestException catch (error) {
    if (teamId != null || (error.code != 'PGRST202' && error.code != '42883')) rethrow;
    return swlRows(await client.rpc('swl_v59_public_players', params: params)
        .timeout(const Duration(seconds: 10)));
  }
}
