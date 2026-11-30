import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_history_events.dart';

void main() {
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
