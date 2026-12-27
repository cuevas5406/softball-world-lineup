import 'dart:convert';
import 'dart:io';

import '../../lib/swl_accumulated_stats.dart';
import '../../lib/swl_game_box_data.dart';

Future<void> main() async {
  final input = jsonDecode(await stdin.transform(utf8.decoder).join());
  final snapshots = List<SwlRow>.from(
    (input is Map ? input['games'] : input) as List,
  );
  final credits = <Map<String, Object?>>[];
  final pendingTeamGames = <Map<String, Object?>>[];
  for (final snapshot in snapshots) {
    final game = snapshot['game'] as SwlRow;
    if (game['status'] != 'OFFICIAL') continue;
    final createdAt = game['created_at'];
    if (createdAt is! String || DateTime.tryParse(createdAt) == null ||
        game['id'] is! String || (game['id'] as String).isEmpty) {
      throw const FormatException('Partido oficial sin identidad o fecha');
    }
    final box = SwlOfficialStatsGame.fromJson(snapshot).box;
    for (final (team, offense) in [
      (game['home_team_id'], 'away'),
      (game['away_team_id'], 'home'),
    ]) {
      if (team is! String || team.isEmpty) {
        throw const FormatException('Partido oficial sin equipo');
      }
      final opponentRecordedOffense = swlStat(game['${offense}_runs']) > 0 ||
          swlStat(game['${offense}_hits']) > 0;
      final noPitchingRows = box.pitching[team]?.isEmpty ?? true;
      if (box.hasUnattributedAwardPitching(team) ||
          (noPitchingRows && opponentRecordedOffense)) {
        pendingTeamGames.add({
          'gameId': game['id'],
          'teamId': team,
          'status': 'OFFICIAL',
          'createdAt': createdAt,
        });
      }
    }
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
    'pendingTeamGames': pendingTeamGames,
  }));
}
