import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_agenda_date.dart';

void main() {
  test('Muestra el día en español y respeta la hora local', () {
    final local = DateTime(2026, 12, 2, 9, 5);
    expect(swlAgendaDate(local.toUtc()), 'miércoles, 02/12/2026 · 09:05');
    expect(swlAgendaDate(local, withTime: false), 'miércoles, 02/12/2026');
  });
  test('Ordena por instante y deja al final las fechas ausentes o inválidas', () {
    final games = <Map<String, dynamic>>[
      {'id': 'z', 'scheduled_at': null},
      {'id': 'b', 'scheduled_at': '2026-12-02T09:00:00-04:00'},
      {'id': 'a', 'scheduled_at': '2026-12-02T13:00:00Z'},
      {'id': 'x', 'scheduled_at': '2026-12-02T12:59:00Z'},
      {'id': 'y', 'scheduled_at': 'pendiente'},
    ]..sort(swlCompareScheduled);
    expect(games.map((game) => game['id']), ['x', 'a', 'b', 'y', 'z']);
  });
}
