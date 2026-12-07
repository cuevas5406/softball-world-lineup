import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_stadium_directory.dart';

void main() {
  test('la ubicación compartida usa las coordenadas y no incluye identidad', () {
    final map = swlStadiumMap(18.51, -69.82);
    expect(map.scheme, 'https');
    expect(map.host, 'www.google.com');
    expect(map.queryParameters, {'api': '1', 'query': '18.51,-69.82'});
  });
}
