import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_roster_repository.dart';

void main() {
  test('conserva UUID real y código universal', () {
    final player = SwlRosterPlayer.fromRows(
      {'player_id': 'p-1', 'is_refuerzo': true},
      {'id': 'p-1', 'universal_id': 'SWL-123', 'first_name': 'Ana',
       'last_name': 'Pérez', 'jersey_number': '8', 'primary_position': 'SS'});
    expect(player.playerId, 'p-1');
    expect(player.universalId, 'SWL-123');
    expect(player.name, 'Ana Pérez');
    expect(player.isRefuerzo, true);
  });

  test('rechaza emparejamiento de roster con otro jugador', () {
    expect(() => SwlRosterPlayer.fromRows({'player_id': 'p-2'}, {'id': 'p-1'}),
      throwsStateError);
  });

  test('roster oficial y exportación comparten fichajes autorizados', () async {
    final client = SupabaseClient('https://swl-test.invalid', 'test-only',
      httpClient: MockClient((request) async {
        expect(request.url.path, endsWith('/rpc/swl_v59_official_roster'));
        expect(jsonDecode(request.body), {'p_team_id': 'team'});
        return http.Response(jsonEncode([
          {'roster_id': 'fichaje', 'player_id': 'pelotero', 'first_name': 'Ana',
           'universal_id': 'SWL-123', 'primary_position': 'SS',
           'secondary_position': '2B', 'is_refuerzo': true},
        ]), 200, headers: {'content-type': 'application/json'}, request: request);
      }),
    );
    addTearDown(client.dispose);
    final repository = SwlRosterRepository(client);
    final row = (await repository.officialRows('team')).single;
    final player = (await repository.officialPlayers('team')).single;
    expect(player.playerId, row['player_id']);
    expect(player.universalId, 'SWL-123');
    expect(player.positionLabel, 'SS / 2B');
    expect(player.isRefuerzo, true);
  });

  test('reabrir la alineación vuelve a leer posiciones con permiso de roster', () async {
    var secondary = '2B';
    final client = SupabaseClient('https://swl-test.invalid', 'test-only',
      httpClient: MockClient((request) async {
        final table = request.url.path.split('/').last;
        Object body;
        switch (table) {
          case 'rosters':
            body = [{'player_id': '33', 'is_refuerzo': false}];
          case 'players':
            if (request.url.queryParameters['select']!.contains('secondary_position')) {
              return http.Response('{"code":"42501","message":"column denied"}', 403,
                headers: {'content-type': 'application/json'}, request: request);
            }
            body = [{'id': '33', 'first_name': 'Pelotero', 'primary_position': 'SS'}];
          case 'swl_v59_player_positions':
            expect(jsonDecode(request.body), {'p_team': 'team'});
            body = [{'player_id': '33', 'primary_position': 'SS',
              'secondary_position': secondary}];
          default:
            throw StateError('Solicitud inesperada: $table');
        }
        return http.Response(jsonEncode(body), 200,
          headers: {'content-type': 'application/json'}, request: request);
      }),
    );
    addTearDown(client.dispose);
    expect((await SwlRosterRepository(client).activePlayers('team')).single.positionLabel, 'SS / 2B');
    secondary = '3B';
    expect((await SwlRosterRepository(client).activePlayers('team')).single.positionLabel, 'SS / 3B');
  });
}
