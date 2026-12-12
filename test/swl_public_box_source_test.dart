import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:softball_world_lineup/swl_game_detail_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('Box Score público usa los créditos proyectados por V5.9', () async {
    final client = SupabaseClient('https://swl-test.invalid', 'test-only',
      httpClient: MockClient((request) async {
        expect(request.url.path, endsWith('/rpc/swl_v59_spectator_box_source'));
        return http.Response(
          '{"game":{"version":12},"events":[{"version":12,"event_data":'
          '{"fielding_credits":[{"position":"C","putouts":1}]}}]}',
          200, headers: {'content-type': 'application/json'}, request: request,
        );
      }),
    );
    addTearDown(client.dispose);
    final source = await swlReadPublicBoxSource(client, 'game');
    expect(source['events'].single['event_data']['fielding_credits'].single['putouts'], 1);
  });

  test('permiso denegado en V5.9 no se reintenta por una RPC anterior', () async {
    var requests = 0;
    final client = SupabaseClient('https://swl-test.invalid', 'test-only',
      httpClient: MockClient((request) async {
        requests++;
        return http.Response('{"code":"42501","message":"denied"}', 403,
          headers: {'content-type': 'application/json'}, request: request);
      }),
    );
    addTearDown(client.dispose);
    await expectLater(swlReadPublicBoxSource(client, 'game'), throwsA(isA<PostgrestException>()));
    expect(requests, 1);
  });
}
