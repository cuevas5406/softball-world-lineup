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
}
