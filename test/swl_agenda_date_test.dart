import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_agenda_date.dart';

void main() {
  test('Muestra el día en español y respeta la hora local', () {
    final local = DateTime(2026, 12, 2, 9, 5);
    expect(swlAgendaDate(local.toUtc()), 'miércoles, 02/12/2026 · 09:05');
    expect(swlAgendaDate(local, withTime: false), 'miércoles, 02/12/2026');
  });
}
