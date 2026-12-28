import 'package:flutter_test/flutter_test.dart';
import '../lib/swl_double_jornada.dart';

void main() {
  test('Doble jornada suma tres horas reales incluso al cruzar medianoche', () {
    final first = DateTime.parse('2026-12-28T22:00:00-04:00');
    expect(swlDoubleSecondStart(first), DateTime.utc(2026, 12, 29, 5));
  });
  test('Borrador de doble jornada conserva identificador al reintentar y usa un único contrato', () {
    final id = swlDoubleRequestId();
    expect(id, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
    final draft = {'doubleRequestId': id, 'homeId': 'local', 'awayId': 'visitante',
      'scheduledAt': '2026-12-28T18:00:00-04:00', 'play': 'Estadio', 'stadiumId': 'estadio'};
    final args = swlDoubleChallengeParams(draft);
    expect(args['p_request_id'], id);
    expect(args['p_scheduled_at'], '2026-12-28T22:00:00.000Z');
    expect(swlDoubleChallengeParams(draft), args);
    expect(() => swlDoubleChallengeParams({...draft}..remove('awayId')), throwsArgumentError);
    expect(() => swlDoubleChallengeParams({...draft, 'awayId': 'local'}), throwsArgumentError);
  });
  test('No se confirma un envío con una sola identidad o identidades duplicadas', () {
    expect(swlDoubleResponseComplete({'first': 'one', 'second': 'two'}), isTrue);
    expect(swlDoubleResponseComplete({'first': 'one'}), isFalse);
    expect(swlDoubleResponseComplete({'first': 'one', 'second': 'one'}), isFalse);
    expect(swlDoubleResponseComplete(null), isFalse);
  });
}
