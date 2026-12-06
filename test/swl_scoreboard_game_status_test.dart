import 'package:flutter_test/flutter_test.dart';
import '../lib/swl_scoreboard_game_status.dart';

void main() {
  test('Pizarra separa en vivo, programados, finalizados y oficiales', () {
    expect(SwlScoreboardGameStatus.fromValue('IN_PROGRESS').label, 'En juego');
    expect(SwlScoreboardGameStatus.fromValue('SCHEDULED').section, 'Partidos programados');
    expect(SwlScoreboardGameStatus.fromValue('FINAL').section, 'Finalizados');
    expect(SwlScoreboardGameStatus.fromValue('OFFICIAL').section, 'Resultados oficiales');
  });

  test('Pizarra traduce ambas variantes de cancelación y estados desconocidos', () {
    expect(SwlScoreboardGameStatus.fromValue('CANCELLED').section, 'Cancelados');
    expect(SwlScoreboardGameStatus.fromValue(' canceled ').section, 'Cancelados');
    expect(SwlScoreboardGameStatus.fromValue('EXTERNAL').label, 'Estado pendiente');
    expect(SwlScoreboardGameStatus.fromValue(null).label, 'Estado pendiente');
  });

  test('Pizarra ordena por programación antes que por creación', () {
    final games = <Map<String, dynamic>>[
      {'id': 'a', 'scheduled_at': '2026-12-06T20:00:00Z', 'created_at': '2026-11-01T00:00:00Z'},
      {'id': 'b', 'scheduled_at': '2026-12-05T20:00:00Z', 'created_at': '2026-11-02T00:00:00Z'},
      {'id': 'c', 'created_at': '2026-12-01T00:00:00Z'},
    ];
    games.sort(SwlScoreboardGameStatus.scheduled.compareGames);
    expect(games.map((game) => game['id']), ['b', 'a', 'c']);
    games.sort(SwlScoreboardGameStatus.official.compareGames);
    expect(games.map((game) => game['id']), ['a', 'b', 'c']);
  });
}
