import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_private_fielding.dart';

void main() {
  test('Solo se mezclan créditos de la proyección para la versión correspondiente', () {
    final raw = [
      <String, dynamic>{
        'version': 1,
        'event_data': {'outs_added': 1, 'fielding_credits': ['dato sin autorización']},
      },
      <String, dynamic>{'version': 2, 'event_data': {'outs_added': 2}},
    ];
    final projected = swlMergePrivateFielding(raw, {
      '1': [{'player_id': 'permitido', 'position': 'SS'}],
    });
    expect(projected[0]['event_data']['fielding_credits'], [
      {'player_id': 'permitido', 'position': 'SS'},
    ]);
    expect(projected[1]['event_data'], {'outs_added': 2});
    expect(raw[0]['event_data']['fielding_credits'], ['dato sin autorización']);
    expect(swlMergePrivateFielding(projected, {})[0]['event_data'], {'outs_added': 1});
  });
}
