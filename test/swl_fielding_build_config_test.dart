import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_fielding_capture.dart';

void main() {
  test('la bandera de compilación controla la captura defensiva', () {
    const expected = bool.fromEnvironment('SWL_EXPECT_FIELDING_ENABLED');
    expect(swlFieldingCaptureEnabled, expected);
  });
}
