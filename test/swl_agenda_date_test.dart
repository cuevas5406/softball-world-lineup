import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_agenda_date.dart';

void main() {
  test('Clasifica el horario externo sin convertir un registro en programación', () {
    final now = DateTime.utc(2026, 12, 10, 14);
    expect(swlExternalSchedule({'scheduled_at': '2026-12-10T10:01:00'}, now),
      SwlExternalSchedule.upcoming);
    expect(swlExternalSchedule({'scheduled_at': '2026-12-10T10:00:00-04:00'}, now),
      SwlExternalSchedule.elapsed);
    expect(swlExternalSchedule({'created_at': '2026-12-10T10:01:00'}, now),
      SwlExternalSchedule.unknown);
  });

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
  test('El horario dominicano conserva la fecha deportiva al cruzar medianoche UTC', () {
    final instant = swlVenueInstant(DateTime(2026, 12, 2), hour: 23, minute: 5);
    expect(instant, DateTime.utc(2026, 12, 3, 3, 5));
    expect(swlVenueDate(instant), 'miércoles, 02/12/2026 · 23:05');
    expect(swlParseGameInstant('2026-12-02T23:05:00'), instant);
    expect(swlParseGameInstant('2026-12-02T23:05:00-04:00'), instant);
  });

  test('Resultados usan la fecha deportiva y recurren a registro cuando no hay programación', () {
    final rows = <Map<String, dynamic>>[
      {'id': 'primero-creado', 'created_at': '2026-12-01T20:00:00Z',
        'scheduled_at': '2026-12-05T18:00:00-04:00'},
      {'id': 'directo', 'created_at': '2026-12-04T23:00:00Z'},
      {'id': 'viejo', 'created_at': '2026-12-07T10:00:00Z',
        'scheduled_at': '2026-12-03T19:00:00-04:00'},
      {'id': 'sin-fecha'},
    ]..sort(swlCompareRecentGames);
    expect(rows.map((row) => row['id']), ['primero-creado', 'directo', 'viejo', 'sin-fecha']);
  });
  test('Distingue fecha programada, registro y fecha ausente', () {
    expect(swlGameDateLabel({'scheduled_at': '2026-12-03T22:00:00Z',
      'created_at': '2026-12-01T22:00:00Z'}), 'jueves, 03/12/2026 · 18:00');
    expect(swlGameDateLabel({'created_at': '2026-12-01T22:00:00Z'}),
      'Registro: martes, 01/12/2026 · 18:00');
    expect(swlGameDateLabel({'scheduled_at': 'inválida'}), 'Fecha del partido no registrada');
  });
}
