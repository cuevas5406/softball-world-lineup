import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_stadium_directory.dart';
import 'package:softball_world_lineup/swl_stadium_map_picker.dart';

void main() {
  test('la proyección del selector conserva la posición al cambiar zoom', () {
    const point = (latitude: 18.4861, longitude: -69.9312);
    for (final zoom in [5, 15, 19]) {
      final result = swlMapUnproject(swlMapProject(point, zoom), zoom);
      expect(result.latitude, closeTo(point.latitude, 0.000001));
      expect(result.longitude, closeTo(point.longitude, 0.000001));
    }
  });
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
