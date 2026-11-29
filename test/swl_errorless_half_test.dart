import 'package:flutter_test/flutter_test.dart';
import '../lib/swl_errorless_half.dart';

void main() {
  test('bola pasada excluida y doble con destino alternativo confirmado', () {
    final half = SwlErrorlessHalf(outs: 0, runners: {'runner': 3});
    // La bola pasada hizo anotar en la jugada real. Aquí permanece en tercera.
    half.apply({'runner': 3});
    expect(half.result('runner'), SwlErrorlessRun.unknown);
    half.apply({'runner': 4, 'batter': 2}, batter: 'batter');
    expect(half.result('runner'), SwlErrorlessRun.scored);
  });

  test('reconstrucción distingue tercer out de fuerza y jugada de tiempo', () {
    for (final (force, expected) in [
      (true, SwlErrorlessRun.retired),
      (false, SwlErrorlessRun.scored),
      (null, SwlErrorlessRun.unknown),
    ]) {
      final half = SwlErrorlessHalf(outs: 1, runners: {'lead': 3, 'trail': 1});
      half.apply({'lead': 4, 'trail': 0, 'batter': 0},
        batter: 'batter', order: ['lead', 'trail', 'batter'],
        forceThirdOut: force);
      expect(half.result('lead'), expected);
    }
  });

  test('errores consecutivos, sustitución y tercer out antes del HR', () {
    final half = SwlErrorlessHalf(outs: 1, runners: {'old': 2});
    half.apply({'old': 2, 'error1': 0}, batter: 'error1');
    half.replace('old', 'new');
    half.apply({'new': 2, 'error2': 0}, batter: 'error2');
    half.homeRun('home-run');
    expect(half.result('new'), SwlErrorlessRun.retired);
  });

  test('el recorrido después de bola pasada admite un HR sin datos adicionales', () {
    final outcome = swlReplayPassedBallRun([
      {'event_type': 'RUNNER_MOVE', 'event_data': {'advance_cause': 'PASSED_BALL'}},
      {'event_type': 'HIT', 'event_data': {'batter_id': 'homer', 'batter_base': 4}},
    ], 0, 'runner', base: 3, outs: 2);
    expect(outcome, SwlErrorlessRun.scored);
  });

  test('la media entrada conserva al anotador real fuera de las bases reales', () {
    final timeline = <Map<String, dynamic>>[
      {'event_type': 'HIT', 'event_data': {'batter_id': 'scored', 'batter_base': 3}},
      {'event_type': 'RUNNER_MOVE', 'event_data': {'advance_cause': 'PASSED_BALL'}},
    ];
    expect(swlReplayErrorlessHalf(timeline).knownBases, {'scored': 3});
    final hit = {'event_type': 'HIT', 'event_data': {
      'batter_id': 'double', 'batter_base': 2,
      'cl_errorless': {'destinations': {'scored': 4, 'double': 2}},
    }};
    expect(
      swlReplayErrorlessHalf([...timeline, hit]).result('scored'),
      SwlErrorlessRun.scored,
    );
    expect(
      swlReplayErrorlessHalf([...timeline, {
        'event_type': 'HIT', 'event_data': {
          'batter_id': 'double', 'batter_base': 2,
          'cl_errorless': {'destinations': <String, int>{}},
        },
      }]).result('scored'),
      SwlErrorlessRun.unknown,
    );
  });

  test('el relevo se siembra con los corredores de la bitácora real', () {
    final plays = <Map<String, dynamic>>[
      {'version': 1, 'event_type': 'HIT', 'event_data': {'batter_id': 'r1', 'batter_base': 1}},
      {'version': 2, 'event_type': 'HIT', 'event_data': {'batter_id': 'r2', 'batter_base': 1, 'first_to': 3}},
      {'version': 3, 'event_type': 'OUT', 'event_data': {'batter_id': 'out'}},
    ];
    expect(swlRealBasesBefore(plays)[3], {'r1': 3, 'r2': 1});
    plays[1]['event_data'].remove('first_to');
    expect(swlRealBasesBefore(plays)[3], isNull);
  });

  test('una segunda aparición del mismo UUID no hereda el resultado anterior', () {
    final half = SwlErrorlessHalf(outs: 0, runners: {});
    half.homeRun('batter');
    expect(half.result('batter'), SwlErrorlessRun.scored);
    half.ordinaryOut('batter');
    expect(half.result('batter'), SwlErrorlessRun.unknown);
  });

  test('destinos contradictorios no cuentan como outs ni como carreras', () {
    final half = SwlErrorlessHalf(outs: 2, runners: {'a': 1, 'b': 2});
    half.apply({'a': 3, 'b': 3, 'new': 0}, batter: 'new');
    expect(half.result('a'), SwlErrorlessRun.unknown);
  });
}
