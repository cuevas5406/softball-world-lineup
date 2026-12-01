import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_accumulated_stats.dart';
import 'package:softball_world_lineup/swl_game_box_data.dart';
import 'package:softball_world_lineup/swl_player_hub.dart';
import 'package:softball_world_lineup/swl_stats_profiles.dart';

const _memberships = <SwlRow>[
  {'id': 'home', 'name': 'Los Jodones', 'team_code': 'SWL-100001', 'refuerzo': false},
  {'id': 'away', 'name': 'Los 300', 'team_code': 'SWL-100002', 'refuerzo': true},
];

final _teams = {for (final team in _memberships) team['id'] as String: team};
final _game = SwlOfficialStatsGame.fromJson({
  'game': {
    'id': 'game', 'game_pin': 'SWL-123456', 'status': 'OFFICIAL',
    'created_at': DateTime(2026, 11, 28, 17).toIso8601String(),
    'home_team_id': 'home', 'away_team_id': 'away', 'home_runs': 1, 'away_runs': 0,
    'home_hits': 1, 'away_hits': 0, 'inning': 1,
  },
  'lineups': [{'team_id': 'home', 'pitcher_id': 'player'}],
  'events': [
    {'version': 1, 'batting_team_id': 'home', 'inning': 1, 'event_type': 'HIT',
      'event_data': {'batter_id': 'player', 'batter_base': 4, 'rbi': 1,
        'runs': 1, 'scoring_player_ids': ['player']}},
    {'version': 2, 'batting_team_id': 'away', 'inning': 1, 'event_type': 'OUT',
      'event_data': {'batter_id': 'rival', 'plate_appearance_completed': true}},
  ],
  'pitches': [
    {'version': 1, 'pitcher_id': 'rival', 'outs': 0, 'hits': 1, 'walks': 0},
    {'version': 2, 'pitcher_id': 'player', 'outs': 1, 'hits': 0, 'walks': 0},
  ],
});

void main() {
  testWidgets('Pelotero reúne las cinco vistas, filtros, Box Score y tarjeta con una sola carga',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 875));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final boundary = GlobalKey();
    var statsReads = 0, rosterReads = 0, scheduleReads = 0;
    (String, bool)? opened;
    final samples = Platform.environment['SWL_EXPORT_SAMPLE_DIR'];
    if (samples != null) {
      await tester.runAsync(() async {
        final fonts = FontLoader('Roboto')..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'));
        await fonts.load();
        await Directory(samples).create(recursive: true);
      });
    }
    await tester.pumpWidget(RepaintBoundary(
      key: boundary,
      child: MaterialApp(debugShowCheckedModeBanner: false, home: SwlPlayerHub(
        profile: {
          'name': 'Prueba Pitcher Jodones A', 'number': '91',
          'code': 'SWL-0019', 'position': 'P',
          'teams': _memberships, 'bio': 'Perfil de prueba',
        },
        now: DateTime(2026, 11, 30),
        loadStats: () async {
          statsReads++;
          return SwlStatsProfile([_game], _teams, playerId: 'player');
        },
        loadTeams: () async {
          rosterReads++;
          return _memberships;
        },
        loadSchedule: (_) async {
          scheduleReads++;
          return (teams: _teams, games: [
            {..._game.game, 'status': 'SCHEDULED', 'id': 'scheduled', 'game_pin': 'SWL-654321'},
            {..._game.game, 'status': 'IN_PROGRESS', 'id': 'live', 'game_pin': 'SWL-123123'},
          ]);
        },
        openGame: (id, _, {required boxScore}) => opened = (id, boxScore),
        refreshProfile: () async {},
        changePhoto: () {},
        changeBio: () {},
      )),
    ));
    await tester.pumpAndSettle();

    Future<void> capture(String name) async {
      if (samples == null) return;
      await tester.runAsync(() async {
        final area = boundary.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await area.toImage(pixelRatio: 1.5);
        try {
          final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
          await File('$samples/pelotero-$name.png').writeAsBytes(png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes));
        } finally {
          image.dispose();
        }
      });
    }

    Future<void> navigate(String title) async {
      await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(title)));
      await tester.pumpAndSettle();
    }

    expect(find.text('#91 · SWL-0019'), findsOneWidget);
    expect(statsReads, 1);
    expect(rosterReads, 0);
    expect(scheduleReads, 0);
    await capture('inicio');

    await navigate('Estadísticas');
    expect(find.text('Bateo'), findsOneWidget);
    await capture('estadisticas');
    await tester.tap(find.text('Semana'));
    await tester.pumpAndSettle();
    expect(find.text('Sin datos suficientes para este filtro.'), findsNWidgets(2));
    await tester.tap(find.text('Histórico'));
    await tester.pumpAndSettle();
    final boxScore = find.byIcon(Icons.table_chart_outlined).hitTestable();
    await tester.scrollUntilVisible(boxScore, 220, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(boxScore);
    expect(opened, ('game', true));

    await navigate('Agenda');
    expect(find.text('En vivo'), findsOneWidget);
    expect(find.textContaining('Fecha por confirmar'), findsOneWidget);
    await capture('agenda');
    await tester.tap(find.byIcon(Icons.chevron_right));
    expect(opened, ('live', false));

    await navigate('Equipos');
    expect(find.text('SWL-100001'), findsOneWidget);
    expect(find.text('SWL-100002'), findsOneWidget);
    await capture('equipos');
    await tester.tap(find.text('SWL-100002'));
    await tester.pumpAndSettle();
    expect(find.text('Sin datos suficientes para este filtro.'), findsNWidgets(2));
    await navigate('Equipos');
    await tester.tap(find.text('SWL-100001'));
    await tester.pumpAndSettle();

    await navigate('Perfil');
    expect(find.text('Perfil de prueba'), findsOneWidget);
    expect(find.text('Cambiar foto'), findsOneWidget);
    await capture('perfil');
    await tester.tap(find.text('Tarjeta deportiva'));
    await tester.pumpAndSettle();
    expect(find.text('Rendimiento oficial · Histórico · Los Jodones'), findsOneWidget);
    expect(find.text('Compartir por WhatsApp'), findsOneWidget);
    await capture('tarjeta');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.binding.setSurfaceSize(const Size(850, 1000));
    await tester.pumpAndSettle();
    await navigate('Inicio');
    await capture('inicio-tablet');
    expect(statsReads, 1);
    expect(rosterReads, 1);
    expect(scheduleReads, 1);
    expect(tester.takeException(), isNull);
  });
}
