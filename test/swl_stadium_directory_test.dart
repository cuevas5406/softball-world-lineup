import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_stadium_directory.dart';

void main() {
  test('la ubicación compartida usa las coordenadas y no incluye identidad', () {
    final map = swlStadiumMap(18.51, -69.82);
    expect(map.scheme, 'https');
    expect(map.host, 'www.google.com');
    expect(map.queryParameters, {'api': '1', 'query': '18.51,-69.82'});
  });
  test('Waze y Maps usan las mismas coordenadas de destino', () {
    final route = swlStadiumWaze(18.51, -69.82);
    expect(route.host, 'waze.com');
    expect(route.queryParameters, {'ll': '18.51,-69.82', 'navigate': 'yes'});
  });
}
