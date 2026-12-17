import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_stadium_directory.dart';
import 'package:softball_world_lineup/swl_stadium_map_picker.dart';

void main() {
  testWidgets('Guardar estadio actualiza el directorio abierto', (tester) async {
    var reads = 0;
    var saved = false;
    final client = SupabaseClient('https://swl-test.invalid', 'test-only',
      httpClient: MockClient((request) async {
        final rpc = request.url.path.split('/').last;
        final Object? data;
        if (rpc == 'swl_pf_stadiums') {
          reads++;
          data = [if (saved) {'id': 'new', 'name': 'Estadio de prueba',
            'municipality': 'Santo Domingo', 'province': 'Distrito Nacional'}];
        } else {
          expect(rpc, 'swl_pf_stadium_submit');
          final body = jsonDecode(request.body) as Map;
          expect(body['p_team'], 'team-lab');
          expect(body['p_name'], 'Estadio de prueba');
          saved = true;
          data = true;
        }
        return http.Response(jsonEncode(data), 200,
          headers: {'content-type': 'application/json'});
      }),
    );
    addTearDown(client.dispose);
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => swlChooseStadium(context, client, 'team-lab', selectForGame: false),
        child: const Text('Abrir directorio'),
      ),
    ))));
    await tester.tap(find.text('Abrir directorio'));
    await tester.pumpAndSettle();
    expect(find.text('Sin coincidencias'), findsOneWidget);
    await tester.tap(find.text('Registrar'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    for (final (index, value) in [
      (0, 'Estadio de prueba'), (1, 'Distrito Nacional'), (2, 'Santo Domingo'),
      (5, '18.48'), (6, '-69.93'),
    ]) {
      await tester.enterText(fields.at(index), value);
    }
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Registrar estadio'), findsNothing);
    expect(find.text('Estadio de prueba'), findsOneWidget);
    expect(reads, 2);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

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
