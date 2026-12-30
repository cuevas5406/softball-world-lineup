import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_accumulated_stats.dart';
import 'package:softball_world_lineup/swl_award_standings.dart';
import 'package:softball_world_lineup/swl_game_box_data.dart';
import 'package:softball_world_lineup/swl_player_hub.dart';
import 'package:softball_world_lineup/swl_sports_photo.dart';
import 'package:softball_world_lineup/swl_stats_profiles.dart';

const _memberships = <SwlRow>[
  {'id': 'home', 'name': 'Los Jodones', 'team_code': 'SWL-100001', 'refuerzo': false},
  {'id': 'away', 'name': 'Los 300', 'team_code': 'SWL-100002', 'refuerzo': true},
];

final _teams = {for (final team in _memberships) team['id'] as String: team};
SwlOfficialStatsGame _fixture(int day) => SwlOfficialStatsGame.fromJson({
  'game': {
    'id': 'game-$day', 'game_pin': 'SWL-1234$day', 'status': 'OFFICIAL',
    'created_at': DateTime(2026, 11, day, 17).toIso8601String(),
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

final _game = _fixture(28);

Future<void> _loadScreenshotFonts() async {
  final text = FontLoader('Roboto')
    ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'));
  await text.load();
  final math = FontLoader('SwlMath')
    ..addFont(rootBundle.load('assets/fonts/NotoSansMath-Report.ttf'));
  await math.load();

  // flutter_test replaces app fonts with Ahem. Load the same icon face used by
  // the app bundle before exporting any images.
  var directory = File(Platform.resolvedExecutable).parent;
  for (var level = 0; level < 7; level++, directory = directory.parent) {
    final icons = File('${directory.path}/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (await icons.exists()) {
      final material = FontLoader('MaterialIcons')
        ..addFont(icons.readAsBytes().then(ByteData.sublistView));
      await material.load();
      return;
    }
  }
  throw StateError('MaterialIcons-Regular.otf no se encontró en la caché de Flutter.');
}

void main() {
  testWidgets('Tarjeta deportiva usa el puesto nacional anual exacto y lo incorpora al PNG',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final batting = Completer<SwlPublishedAward?>();
    final reads = <(SwlAwardKind, int)>[];
    var place = 3, pitchingPlace = 101;
    var battingReads = 0;
    SwlPublishedAward award(int position) => SwlPublishedAward.fromJson({
      'state': 'LIVE', 'revision': 1, 'positions': [
        {'place': 1, 'playerId': 'other', 'name': 'Mismo nombre',
          'score': 100, 'stats': <String, dynamic>{}},
        {'place': position, 'playerId': 'player', 'name': 'Mismo nombre',
          'score': 50, 'stats': <String, dynamic>{}},
      ],
    });
    await tester.pumpWidget(MaterialApp(home: SwlPlayerHub(
      profile: const {'name': 'Mismo nombre', 'code': 'SWL-0019',
        'position': 'P', 'teams': _memberships},
      now: DateTime(2026, 12, 29, 12),
      loadStats: () async => SwlStatsProfile([_game], _teams, playerId: 'player'),
      loadTeams: () async => _memberships,
      loadSchedule: (_) async => (teams: _teams, games: <SwlRow>[]),
      openGame: (_, _, {required boxScore}) {},
      refreshProfile: () async {},
      changePhoto: () {},
      changeBio: () {},
      loadNationalTop: (kind, day) async {
        reads.add((kind, day.year));
        if (kind == SwlAwardKind.pitching) return award(pitchingPlace);
        if (++battingReads == 1) return batting.future;
        return award(place);
      },
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Perfil')));
    await tester.pumpAndSettle();
    final open = find.text('Tarjeta deportiva');
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(reads, [(SwlAwardKind.pitching, 2026)]);
    expect(find.textContaining('nacional · Top 100'), findsNothing);
    await tester.tap(find.text('Bateo'));
    await tester.pumpAndSettle();
    expect(find.text('Preparando tarjeta…'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Preparando tarjeta…')).onPressed, isNull);
    batting.complete(award(3));
    await tester.pumpAndSettle();
    final rank = find.text('#3 nacional · Top 100 · 2026');
    expect(rank, findsOneWidget);
    final boundaries = find.ancestor(of: find.text('Rendimiento oficial · 2026'),
        matching: find.byType(RepaintBoundary));
    expect(find.descendant(of: boundaries, matching: rank), findsOneWidget);
    expect(find.text('Compartir por WhatsApp'), findsOneWidget);
    await tester.tap(find.text('Defensa'));
    await tester.pumpAndSettle();
    expect(find.textContaining('nacional · Top 100'), findsNothing);
    await tester.tap(find.text('Pitcheo'));
    await tester.pumpAndSettle();
    expect(find.textContaining('nacional · Top 100'), findsNothing);
    expect(reads, [(SwlAwardKind.pitching, 2026), (SwlAwardKind.batting, 2026)]);
    await tester.pageBack();
    await tester.pumpAndSettle();
    place = 2;
    pitchingPlace = 5;
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.text('#5 nacional · Top 100 · 2026'), findsOneWidget);
    await tester.tap(find.text('Bateo'));
    await tester.pumpAndSettle();
    expect(find.text('#2 nacional · Top 100 · 2026'), findsOneWidget);
    expect(find.text('#3 nacional · Top 100 · 2026'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Pelotero reúne las cinco vistas, filtros, Box Score y tarjeta con una sola carga',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 875));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final boundary = GlobalKey();
    var statsReads = 0, rosterReads = 0, scheduleReads = 0, confirmedReads = 0;
    var photoChanges = 0;
    (String, bool)? opened;
    final samples = Platform.environment['SWL_EXPORT_SAMPLE_DIR'];
    if (samples != null) {
      await tester.runAsync(() async {
        await _loadScreenshotFonts().timeout(const Duration(seconds: 12));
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
          return SwlStatsProfile([_game, _fixture(26), _fixture(22)], _teams, playerId: 'player');
        },
        loadTeams: () async {
          rosterReads++;
          return _memberships;
        },
        loadSchedule: (_) async {
          scheduleReads++;
          return (teams: _teams, games: <SwlRow>[
            {..._game.game, 'status': 'IN_PROGRESS', 'id': 'live', 'game_pin': 'SWL-123123'},
          ]);
        },
        loadConfirmed: (_) async {
          if (++confirmedReads == 1) throw const SwlConfirmedScheduleUnavailable();
          return (teams: _teams, games: <SwlRow>[
            {..._game.game, 'status': 'SCHEDULED', 'id': 'scheduled', 'game_pin': 'SWL-654321'},
            {..._game.game, 'status': 'SCHEDULED', 'id': 'future', 'game_pin': 'SWL-654322', 'scheduled_at': '2026-12-02T17:00:00', 'stadium': 'La Altagracia', 'challenge_id': 'future', 'game_id': null},
            {..._game.game, 'status': 'SCHEDULED', 'id': 'past', 'game_pin': 'SWL-654323', 'scheduled_at': '2026-11-29T17:00:00'},
          ]);
        },
        openGame: (id, _, {required boxScore}) => opened = (id, boxScore),
        refreshProfile: () async {},
        changePhoto: () { photoChanges++; },
        changeSportsPhoto: swlSportsPhotoEnabled ? () {} : null,
        changeBio: () {},
      )),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-fixed-ad')), findsOneWidget);
    expect(find.text('Publicidad'), findsOneWidget);

    Future<void> capture(String name) async {
      if (samples == null) return;
      await tester.runAsync(() async {
        final area = boundary.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await area.toImage(pixelRatio: 1.5).timeout(const Duration(seconds: 10),
            onTimeout: () => throw StateError('Captura sin renderizar: $name'));
        try {
          final png = (await image.toByteData(format: ui.ImageByteFormat.png)
              .timeout(const Duration(seconds: 10),
                onTimeout: () => throw StateError('PNG sin codificar: $name')))!;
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

    Future<void> verifyCardLogo() async {
      final logo = find.byWidgetPredicate((widget) =>
          widget is Image && widget.image is AssetImage);
      expect(logo, findsOneWidget);
      // Asset decoding uses real asynchronous I/O even without screenshot export.
      final logoWidget = tester.widget<Image>(logo);
      final logoContext = tester.element(logo);
      await tester.runAsync(() async {
        Object? decodeError;
        await precacheImage(logoWidget.image, logoContext,
          onError: (error, _) => decodeError = error,
        ).timeout(const Duration(seconds: 10));
        expect(decodeError, isNull, reason: 'El logo SWL debe decodificarse');
      });
      await tester.pumpAndSettle();
      expect(tester.widget<RawImage>(
        find.descendant(of: logo, matching: find.byType(RawImage)),
      ).image, isNotNull);
    }

    Future<void> openGroup(String title) async {
      final header = find.text(title).first;
      await Scrollable.ensureVisible(tester.element(header));
      await tester.pumpAndSettle();
      await tester.tap(header);
      await tester.pumpAndSettle();
    }

    expect(find.text('#91 · SWL-0019'), findsOneWidget);
    expect(statsReads, 1);
    expect(rosterReads, 1); // La cabecera carga el equipo oficial y su logo al abrir.
    expect(scheduleReads, 0);
    await capture('inicio');

    await tester.dragFrom(const Offset(305, 215), const Offset(-280, 0));
    await tester.pumpAndSettle();
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 1);
    expect(find.text('Bateo'), findsOneWidget);
    expect(find.text('AVE por partido'), findsNothing);
    await openGroup('Evolución de AVE');
    expect(find.text('AVE por partido'), findsOneWidget);
    await capture('estadisticas-bateo');
    await tester.tap(find.text('Pitcheo'));
    await tester.pumpAndSettle();
    expect(find.text('ERA por partido'), findsNothing);
    await openGroup('Evolución de ERA');
    expect(find.text('ERA por partido'), findsOneWidget);
    await capture('estadisticas-pitcheo');
    await tester.tap(find.text('Defensa'));
    await tester.pumpAndSettle();
    expect(find.text('Asistencias'), findsNothing);
    await openGroup('Créditos individuales');
    expect(find.text('Asistencias'), findsOneWidget);
    await capture('estadisticas-defensa');
    await tester.tap(find.text('Bateo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Semana'));
    await tester.pumpAndSettle();
    await openGroup('Rendimiento al bate');
    expect(find.text('Sin datos suficientes para este filtro.'), findsOneWidget);
    await tester.tap(find.text('Histórico'));
    await tester.pumpAndSettle();
    await openGroup('Historial oficial');
    final boxScore = find.byIcon(Icons.table_chart_outlined).first;
    await Scrollable.ensureVisible(tester.element(boxScore), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(boxScore.hitTestable());
    expect(opened, ('game-28', true));

    await navigate('Agenda');
    expect(find.text(swlConfirmedScheduleUnavailable), findsOneWidget);
    expect(find.text('Resultados oficiales'), findsOneWidget);
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(confirmedReads, 2);
    expect(scheduleReads, 1);
    expect(find.text('En vivo'), findsOneWidget);
    expect(find.text('Próximos con fecha'), findsOneWidget);
    expect(find.text('Fecha por confirmar'), findsWidgets);
    expect(find.text('Programados con fecha vencida'), findsOneWidget);
    expect(find.text('CONFIRMADO'), findsNothing);
    for (final title in ['En vivo', 'Próximos con fecha', 'Fecha por confirmar', 'Programados con fecha vencida']) {
      await openGroup(title);
    }
    expect(find.text('CONFIRMADO'), findsNWidgets(3));
    expect(find.textContaining('La Altagracia'), findsOneWidget);
    expect(find.text('SWL-654322'), findsNothing);
    await capture('agenda');
    final liveLink = find.byIcon(Icons.chevron_right).first;
    await Scrollable.ensureVisible(tester.element(liveLink));
    await tester.pumpAndSettle();
    await tester.tap(liveLink.hitTestable());
    expect(opened, ('live', false));

    await navigate('Equipos');
    await openGroup('Equipo oficial');
    await openGroup('Refuerzos');
    expect(find.text('SWL-100001'), findsOneWidget);
    expect(find.text('SWL-100002'), findsOneWidget);
    await capture('equipos');
    await tester.tap(find.text('SWL-100002'));
    await tester.pumpAndSettle();
    await openGroup('Rendimiento al bate');
    expect(find.text('Sin datos suficientes para este filtro.'), findsOneWidget);
    await navigate('Equipos');
    expect(find.text('SWL-100001'), findsNothing);
    await openGroup('Equipo oficial');
    await tester.tap(find.widgetWithText(ListTile, 'SWL-100001'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 1);
    expect(find.text('Los Jodones'), findsWidgets);

    await navigate('Perfil');
    expect(find.text('Perfil de prueba'), findsOneWidget);
    expect(find.text('Cambiar foto'), findsOneWidget);
    expect(find.text('Foto deportiva pública'),
      swlSportsPhotoEnabled && !swlUnifiedPhotoEnabled ? findsOneWidget : findsNothing);
    await tester.tap(find.text('Cambiar foto'));
    expect(photoChanges, 1);
    await capture('perfil');
    await tester.tap(find.text('Tarjeta deportiva'));
    await tester.pumpAndSettle();
    expect(find.text('Rendimiento oficial · Histórico · Los Jodones'), findsOneWidget);
    expect(find.text('Compartir por WhatsApp'), findsOneWidget);
    await verifyCardLogo();
    await capture('tarjeta');
    await tester.tap(find.text('Defensa'));
    await tester.pumpAndSettle();
    expect(find.text('DEFENSA'), findsOneWidget);
    expect(find.text('PO'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.binding.setSurfaceSize(const Size(850, 1000));
    await tester.pumpAndSettle();
    await navigate('Inicio');
    await capture('inicio-tablet');
    await navigate('Estadísticas');
    for (final (tab, name) in const [('Bateo', 'bateo'), ('Pitcheo', 'pitcheo'), ('Defensa', 'defensa')]) {
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
      await capture('estadisticas-$name-tablet');
    }
    for (final (tab, name) in const [('Agenda', 'agenda'), ('Equipos', 'equipos'), ('Perfil', 'perfil')]) {
      await navigate(tab);
      await capture('$name-tablet');
    }
    await tester.tap(find.text('Tarjeta deportiva'));
    await tester.pumpAndSettle();
    await verifyCardLogo();
    await capture('tarjeta-tablet');
    expect(statsReads, 1);
    expect(rosterReads, 1);
    expect(scheduleReads, 1);
    expect(tester.takeException(), isNull);
  }, timeout: const Timeout(Duration(seconds: 80)));
}
