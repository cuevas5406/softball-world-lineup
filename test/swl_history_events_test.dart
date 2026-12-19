import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_history_events.dart';

void main() {
  test('las variantes solo permiten deshacer si el servidor guardó el estado', () {
    for (final kind in ['RUNNER_OUT', 'SACRIFICE_FLY', 'HIT', 'ERROR', 'STRIKE']) {
      final event = <String, dynamic>{'version': 2, 'event_type': kind, 'event_data': {}};
      expect(swlLastUndoEvent([event], 2), isNull);
      event['event_data'] = {'third_out_undo_available': true};
      expect(swlLastUndoEvent([event], 2), event);
    }
    expect(swlLastUndoEvent([{'version': 2, 'event_type': 'DOUBLE_PLAY'}], 2), isNotNull);
  });

  test('hit ordinario solo admite deshacer con marca booleana y versión vigente', () {
    for (final base in [1, 2, 3, 4]) {
      final hit = <String, dynamic>{'version': 3, 'event_type': 'HIT',
        'event_data': {'batter_base': base, 'hit_undo_available': true}};
      expect(swlIsCapturedHitUndo(hit), isTrue);
      expect(swlLastUndoEvent([hit], 3), hit);
      expect(swlLastUndoEvent([hit], 4), isNull);
      expect(swlLastUndoEvent([hit, {'version': 4, 'event_type': 'BALL'}], 4), isNull);
      expect(swlVisibleHistory([hit, {'version': 4, 'event_type': 'UNDO_OUT',
        'event_data': {'reverts_version': 3, 'reverts_type': 'HIT'}}], 4), isEmpty);
      hit['event_data'] = {'hit_undo_available': 'true'};
      expect(swlIsCapturedHitUndo(hit), isFalse);
      expect(swlLastUndoEvent([hit], 3), isNull);
    }
    expect(swlIsCapturedHitUndo({'event_type': 'OUT',
      'event_data': {'hit_undo_available': true}}), isFalse);
  });

  test('la notación conserva el orden registrado y descarta vías inválidas', () {
    expect(swlHistoryFieldingRoute(['SS', '2B', '1B']), '6-4-3');
    expect(swlHistoryFieldingRoute(['1B', '2B', '1B']), '3-4-3');
    expect(swlHistoryFieldingRoute(['1B', 'SS', 'P']), '3-6-1');
    expect(swlHistoryFieldingRoute(['1B', 'SS', '1B', 'SS', '1B']), '3-6-3-6-3');
    expect(swlHistoryFieldingRoute(['LF', 'C']), '7-2');
    expect(swlHistoryFieldingRoute(['SF']), '10');
    expect(swlHistoryFieldingRoute(['desconocido']), isNull);
    expect(swlHistoryFieldingRoute(null), isNull);
  });

  test('oculta la jugada anulada y su reversión desde la versión oficial', () {
    final events = <Map<String, dynamic>>[
      {'version': 8, 'event_type': 'HIT'},
      {'version': '9', 'event_type': 'OUT'},
      {'version': 10, 'event_type': 'UNDO_OUT',
        'event_data': {'reverts_version': '9'}},
      {'version': 11, 'event_type': 'OUT'},
    ];
    expect(swlVisibleHistory(events, 9), [events[0], events[1]]);
    expect(swlVisibleHistory(events, 10), [events[0]]);
    expect(swlVisibleHistory(events, 11), [events[0], events[3]]);
    expect(events.length, 4);
  });

  test('distingue doble play, out y out en home al anular', () {
    expect(
      swlHistoryUndoLabel({'reverts_type': 'DOUBLE_PLAY'}, null),
      'Doble play anulado',
    );
    expect(
      swlHistoryUndoLabel({}, {'event_type': 'DOUBLE_PLAY'}),
      'Doble play anulado',
    );
    expect(swlHistoryUndoLabel({}, {'event_type': 'OUT'}), 'Out anulado');
    expect(swlHistoryUndoLabel({}, {
      'event_type': 'RUNNER_OUT',
      'event_data': {'destination': 0},
    }), 'Out en Home anulado');
    expect(swlHistoryUndoLabel({}, null), 'Jugada anulada');
    expect(swlHistoryUndoLabel({}, {
      'event_type': 'HIT',
      'event_data': {'batter_base': 2},
    }), 'Doble anulado');
  });

  test('Out en Home solo identifica el retiro del corredor', () {
    expect(swlHistoryLabel('RUNNER_OUT', {'destination': '0'}), ('O', 'Out en Home'));
    expect(swlHistoryLabel('RUNNER_OUT', {'destination': 3}), ('O', 'Out del corredor'));
    expect(swlHistoryLabel('RUNNER_MOVE', {'destination': 0}), ('AV', 'Movimiento de corredor'));
  });

  test('oculta lanzamientos individuales y conserva boletos, ponches y correcciones', () {
    for (final type in ['BALL', 'STRIKE', 'FOUL']) {
      expect(swlIsHistoryPlay({'event_type': type}), isFalse);
    }
    for (final type in ['BALL', 'STRIKE']) {
      expect(swlIsHistoryPlay({
        'event_type': type,
        'event_data': {'plate_appearance_completed': true},
      }), isTrue);
    }
    expect(swlIsHistoryPlay({'event_type': 'UNDO_OUT'}), isTrue);
    expect(swlHistoryVersion('61'), swlHistoryVersion(61));
    expect(swlHistoryVersion(null), isNull);
  });
}
