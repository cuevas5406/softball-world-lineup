import 'dart:convert';
import 'dart:io';

import '../../lib/swl_game_box_data.dart';

List<SwlRow> _rows(SwlRow snapshot, String key) =>
    List<SwlRow>.from(snapshot[key] as List? ?? const []);

void main() {
  final snapshots = List<SwlRow>.from(
    jsonDecode(stdin.readLineSync() ?? '') as List,
  );
  final credits = <Map<String, Object?>>[];
  for (final snapshot in snapshots) {
    final game = snapshot['game'] as SwlRow;
    if (game['status'] != 'OFFICIAL') continue;
    final createdAt = game['created_at'];
    if (createdAt is! String || DateTime.tryParse(createdAt) == null ||
        game['id'] is! String || (game['id'] as String).isEmpty) {
      throw const FormatException('Partido oficial sin identidad o fecha');
    }
    final box = SwlGameBoxData(
      game,
      _rows(snapshot, 'events'),
      _rows(snapshot, 'pitches'),
      changes: _rows(snapshot, 'changes'),
      lineups: _rows(snapshot, 'lineups'),
    );
    for (final credit in box.awardPitchingCredits) {
      credits.add({
        'gameId': credit.gameId,
        'playerId': credit.playerId,
        'teamId': credit.teamId,
        'status': credit.status,
        'createdAt': createdAt,
        'outs': credit.outs,
        'hits': credit.hits,
        'walks': credit.walks,
        'strikeouts': credit.strikeouts,
        'earnedRuns': credit.earnedRuns,
      });
    }
  }
  stdout.writeln(jsonEncode({
    'inningsForEra': SwlGameBoxData.pitchingEraInnings,
    'credits': credits,
  }));
}
