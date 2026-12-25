import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:softball_world_lineup/main.dart' show MainAppMasterHub, MasterTeamTab, MasterScheduleTab, SoftballWorldApp, SwlPlayersLabPanel, SwlTeamLabPanel;
import 'package:softball_world_lineup/swl_advanced_scoreboard.dart';
import 'package:softball_world_lineup/swl_game_detail_page.dart';
import 'package:softball_world_lineup/swl_live_scoreboard_snapshot.dart';
import 'package:softball_world_lineup/swl_team_settings.dart';
import 'package:softball_world_lineup/swl_stadium_directory.dart';
import 'package:softball_world_lineup/swl_role_screens.dart';
// The async preferences plugin exposes its in-memory test backend here.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final methods = <String>[];
  Future<http.Response> Function(http.Request)? respond;
  http.Response jsonResponse(Object? body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );
  tearDown(() => respond = null);
  setUpAll(() async {
    await Supabase.initialize(
      url: 'https://swl-test.invalid',
      publishableKey: 'test-only',
      realtimeClientOptions: const RealtimeClientOptions(
        disconnectOnEmptyChannelsAfter: Duration.zero,
      ),
      authOptions: const FlutterAuthClientOptions(
        detectSessionInUri: false,
        persistSession: false,
        pkceAsyncStorage: _TestAuthStorage(),
        autoRefreshToken: false,
      ),
      httpClient: MockClient((request) async {
        final rpc = request.url.path.split('/').last;
        if (rpc == 'swl_pf_ad_placement') {
          expect(jsonDecode(request.body)['p_placement'], anyOf('banner', 'carousel'));
        } else if (rpc != 'swl_v59_sponsor_campaigns') {
          methods.add(request.method);
        }
        final response =
            await (respond?.call(request) ?? Future.value(jsonResponse([])));
        return http.Response.bytes(
          response.bodyBytes,
          response.statusCode,
          headers: response.headers,
          request: request,
        );
      }),
    );
  });
  tearDownAll(() => Supabase.instance.dispose());

  testWidgets('Crear equipo borra el municipio al cambiar de provincia', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 875));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final auth = Supabase.instance.client.auth;
    final expiry = DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000;
    final payload = base64Url.encode(utf8.encode(jsonEncode({'exp': expiry})));
    await auth.recoverSession(jsonEncode({
      'access_token': 'e30.$payload.signature',
      'refresh_token': 'test-token',
      'token_type': 'bearer',
      'user': {'id': 'manager', 'aud': 'authenticated', 'created_at': '2026-11-29T00:00:00Z'},
    }));
    addTearDown(() => auth.signOut(scope: SignOutScope.local));

    final saved = <Map<String, dynamic>>[];
    final requested = <String>[];
    respond = (request) async {
      switch (request.url.path.split('/').last) {
        case 'swl_v59_team_municipalities':
          final province = jsonDecode(request.body)['p_province'] as String;
          requested.add(province);
          return jsonResponse([{'municipality': province == 'Santiago' ? 'Baitoa' : 'Santo Domingo Oeste'}]);
        case 'swl_v59_create_team_with_municipality':
          saved.add(jsonDecode(request.body) as Map<String, dynamic>);
          return jsonResponse('equipo-creado');
        default:
          return jsonResponse([]);
      }
    };

    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: SwlTeamLabPanel())),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Equipo sintético');

    Future<void> choose(int field, String label) async {
      await tester.tap(find.byType(DropdownButtonFormField<String>).at(field));
      await tester.pumpAndSettle();
      final option = find.text(label).hitTestable().last;
      await tester.ensureVisible(option);
      await tester.tap(option);
      await tester.pumpAndSettle();
    }

    await choose(0, 'Santo Domingo');
    await choose(1, 'Santo Domingo Oeste');
    await choose(0, 'Santiago');
    expect(find.text('Santo Domingo Oeste'), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Crear equipo'));
    await tester.pumpAndSettle();
    expect(find.text('Selecciona el municipio del equipo.'), findsOneWidget);
    expect(saved, isEmpty);

    await choose(1, 'Baitoa');
    await tester.tap(find.widgetWithText(FilledButton, 'Crear equipo'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Santiago · Baitoa'), findsOneWidget);
    await tester.tap(find.descendant(
      of: find.byType(AlertDialog),
      matching: find.widgetWithText(FilledButton, 'Crear equipo'),
    ));
    await tester.pumpAndSettle();
    expect(requested, ['Santo Domingo', 'Santiago']);
    expect(saved, [{
      'p_name': 'Equipo sintético',
      'p_province': 'Santiago',
      'p_municipality': 'Baitoa',
    }]);
  }, skip: !const bool.fromEnvironment('SWL_TEAM_MUNICIPALITY_ENABLED'));

  testWidgets('Banner único debajo del historial en la pizarra oficial', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 875));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final frame = GlobalKey();
    final folder = Platform.environment['SWL_EXPORT_SAMPLE_DIR'];
    if (folder != null) {
      await tester.runAsync(() async {
        final fonts = FontLoader('Roboto')
          ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'));
        await fonts.load();
        final executable = File(Platform.resolvedExecutable);
        final iconFont = File('${executable.parent.parent.parent.path}/material_fonts/MaterialIcons-Regular.otf');
        if (await iconFont.exists()) {
          final icons = FontLoader('MaterialIcons')
            ..addFont(iconFont.readAsBytes().then(ByteData.sublistView));
          await icons.load();
        }
      });
    }
    await tester.pumpWidget(RepaintBoundary(key: frame, child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorScheme: const ColorScheme.dark(
        primary: Colors.tealAccent, surface: Color(0xFF16202C),
        secondaryContainer: Color(0xff00695c),
      )),
      home: SwlAdvancedScoreboard(
        gamePin: 'SWL-PRUEBA', homeTeam: 'Los Jodones', awayTeam: 'Los 300',
        liveSnapshot: SwlLiveScoreboardSnapshot.fromGame({
          'id': 'prueba-publicidad', 'home_team_id': 'local',
          'away_team_id': 'visitante', 'status': 'OFFICIAL',
          'inning': 6, 'version': 1, 'home_runs': 7, 'away_runs': 4,
        }),
        spectator: SwlSpectatorView(publicGame: const {}, detailed: false,
          isFavorite: (_) => false, toggleFavorite: null),
      ),
    )));
    await tester.pumpAndSettle();
    final ad = find.text('Publicidad');
    expect(ad, findsOneWidget);
    final firstInning = find.descendant(
      of: find.byType(Table), matching: find.text('1'),
    ).first;
    final firstInningX = tester.getTopLeft(firstInning).dx;
    final runsX = tester.getTopLeft(find.text('C')).dx;
    final hitsX = tester.getTopLeft(find.text('H')).dx;
    final errorsX = tester.getTopLeft(find.text('E')).dx;
    expect(runsX, greaterThan(firstInningX));
    expect(hitsX, greaterThan(runsX));
    expect(errorsX, greaterThan(hitsX));
    expect(tester.getTopLeft(ad).dy,
      greaterThan(tester.getBottomLeft(find.text('Esperando primera jugada...')).dy));
    if (folder != null) {
      await tester.runAsync(() async {
        await Directory(folder).create(recursive: true);
        final boundary = frame.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 1.5);
        try {
          final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
          await File('$folder/pizarra-publicidad.png').writeAsBytes(
            png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes));
        } finally {
          image.dispose();
        }
      });
    }
    await tester.tap(find.text('Alineaciones'));
    await tester.pumpAndSettle();
    expect(ad, findsOneWidget);
    await tester.tap(find.text('Estadísticas'));
    await tester.pumpAndSettle();
    expect(ad, findsOneWidget);
  });

  for (final size in [const Size(360, 800), const Size(1024, 900)]) {
    testWidgets('Agenda Fanático conserva la navegación en ${size.width} dp', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final auth = Supabase.instance.client.auth;
      final expiry = DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000;
      final payload = base64Url.encode(utf8.encode(jsonEncode({'exp': expiry})));
      await auth.recoverSession(jsonEncode({
        'access_token': 'e30.$payload.signature',
        'refresh_token': 'test-token',
        'token_type': 'bearer',
        'user': {'id': 'fan-fixture', 'aud': 'authenticated', 'created_at': '2026-11-29T00:00:00Z'},
      }));
      addTearDown(() => auth.signOut(scope: SignOutScope.local));
      final previous = SharedPreferencesAsyncPlatform.instance;
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.withData({
        'swl.favorites.fan-fixture': ['team:favorite', 'Favoritos'],
        'swl.favorites.fan-fixture.noticeImported': true,
        'swl.favorites.null': ['team:home', 'Sin cuenta'],
        'swl.favorites.other-fixture': ['team:home', 'Otra cuenta'],
      });
      addTearDown(() => SharedPreferencesAsyncPlatform.instance = previous);
      final folder = Platform.environment['SWL_EXPORT_SAMPLE_DIR'];
      final baseline = Platform.environment['SWL_CAPTURE_BASELINE'] == '1';
      final frame = GlobalKey();
      if (folder != null) {
        await tester.runAsync(() async {
          final fontDir = File(Platform.resolvedExecutable).parent.parent.parent.path;
          for (final (family, filename) in [
            ('Roboto', 'Roboto-Regular.ttf'), ('MaterialIcons', 'MaterialIcons-Regular.otf'),
          ]) {
            final file = File('$fontDir/material_fonts/$filename');
            await (FontLoader(family)
              ..addFont(file.readAsBytes().then(ByteData.sublistView))).load();
          }
        });
      }
      respond = (request) async {
        final table = request.url.path.split('/').last;
        final status = (request.url.queryParameters['status'] ?? 'eq.IN_PROGRESS').substring(3);
        return switch (table) {
          'teams' => jsonResponse([
            {'id': 'away', 'name': 'Visitantes'},
            {'id': 'home', 'name': 'Locales'},
            {'id': 'favorite', 'name': 'Favoritos de prueba'},
          ]),
          'swl_live_games' => jsonResponse([
            for (var i = 1; i <= 3; i++)
              {'id': 'game-$i', 'game_pin': 'SWL-ENSAYO-$i', 'status': status,
                'away_team_id': 'away', 'home_team_id': 'home', 'home_runs': 4 + i,
                'away_runs': 3, 'inning': 4, 'is_top': false},
          ]),
          'swl_v58_confirmed_schedule' => jsonResponse([
            {'challenge_id': 'far', 'scheduled_at': '2026-12-03T22:00:00Z',
              'home_team_id': 'favorite', 'away_team_id': 'away', 'stadium': 'Estadio favorito tarde'},
            {'challenge_id': 'nearest', 'scheduled_at': '2026-12-02T21:00:00Z',
              'home_team_id': 'home', 'away_team_id': 'away', 'stadium': 'Estadio general'},
            {'challenge_id': 'near', 'scheduled_at': '2026-12-03T20:00:00Z',
              'home_team_id': 'favorite', 'away_team_id': 'away', 'stadium': 'Estadio favorito temprano'},
          ]),
          'swl_v59_fan_team_search' => jsonResponse([
            {'id': 'home', 'name': 'Locales', 'team_code': 'SWL-EQUIPO'},
          ]),
          _ => jsonResponse([]),
        };
      };

      await tester.pumpWidget(RepaintBoundary(key: frame, child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark().copyWith(
          scaffoldBackgroundColor: const Color(0xff080d14),
          colorScheme: const ColorScheme.dark(primary: Colors.amber, surface: Color(0xff16202c)),
        ),
        home: const Scaffold(body: SwlFanScreen()),
      )));
      await tester.pumpAndSettle();
      if (folder != null && !baseline) {
        await tester.runAsync(() => precacheImage(
          const AssetImage('android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png'),
          frame.currentContext!,
        ));
        await tester.pumpAndSettle();
      }
      Future<void> capture(String state) async {
        if (folder == null) return;
        await tester.runAsync(() async {
          final boundary = frame.currentContext!.findRenderObject() as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 1.5);
          try {
            final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
            await Directory(folder).create(recursive: true);
            await File('$folder/fanatico-${size.width.toInt()}-$state.png').writeAsBytes(
              png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes));
          } finally {
            image.dispose();
          }
        });
      }

      if (baseline) {
        await capture('antes');
      } else {
        final partial = find.text('Más partidos en vivo');
        final featured = find.text('SWL-ENSAYO-1');
        final second = find.text('SWL-ENSAYO-2');
        final third = find.text('SWL-ENSAYO-3');
        final ad = find.text('Publicidad');
        expect(find.byType(NavigationDestination), findsNWidgets(5));
        expect(featured, findsOneWidget);
        expect(second, findsNothing);
        expect(tester.getTopLeft(ad).dy, greaterThan(tester.getTopLeft(featured).dy));
        await capture('despues');
        final scrollable = find.descendant(
          of: find.byKey(const PageStorageKey('fan-IN_PROGRESS')),
          matching: find.byWidgetPredicate(
            (widget) => widget is Scrollable && widget.axisDirection == AxisDirection.down,
          ),
        );
        await tester.scrollUntilVisible(partial.hitTestable(), 120, scrollable: scrollable);
        await tester.tap(partial);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(third, 180, scrollable: scrollable);
        if (size.width >= 680) {
          expect(tester.getTopLeft(second).dy, tester.getTopLeft(third).dy);
          expect(tester.getTopLeft(third).dx, greaterThan(tester.getTopLeft(second).dx));
          await capture('tarjetas');
        }
        await tester.pump(const Duration(seconds: 20));
        await tester.pumpAndSettle();
        expect(third, findsOneWidget);

        Future<void> navigate(String label) async {
          await tester.tap(find.byWidgetPredicate((widget) => widget is NavigationDestination && widget.label == label));
          await tester.pumpAndSettle();
        }
        await tester.fling(find.byType(ListView).first, const Offset(-260, 0), 900);
        await tester.pumpAndSettle();
        expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 1);
        expect(ad, findsOneWidget);
        await tester.tap(find.text('Próximos confirmados'));
        await tester.pumpAndSettle();
        final order = find.byWidgetPredicate((widget) => widget is Text &&
          widget.data?.contains('Estadio ') == true).evaluate()
          .map((element) => (element.widget as Text).data!).toList();
        expect(order.map((date) => date.split(' · ').last), [
          'Estadio favorito temprano', 'Estadio favorito tarde', 'Estadio general',
        ]);
        await navigate('En vivo');
        expect(second, findsNothing);
        await navigate('Resultados');
        await tester.tap(find.text('Ver partidos cancelados'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Partidos cancelados'));
        await tester.pumpAndSettle();
        expect(find.text('CANCELADO'), findsWidgets);
        await navigate('Favoritos');
        expect(find.text('Mis peloteros favoritos'), findsOneWidget);
        expect(find.text('Marca la estrella de un pelotero para seguirlo.'), findsNothing);
        await navigate('Buscar');
        await tester.enterText(find.byType(TextField), 'Locales');
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pumpAndSettle();
        expect(find.byType(NavigationBar), findsOneWidget);
        expect(find.text('SWL-EQUIPO'), findsOneWidget);
        await tester.tap(find.widgetWithText(ChoiceChip, 'Peloteros'));
        await tester.pumpAndSettle();
        expect(find.text('SWL-EQUIPO'), findsNothing);
        await tester.tap(find.widgetWithText(ChoiceChip, 'Equipos'));
        await tester.pumpAndSettle();
        expect(find.text('SWL-EQUIPO'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 8));
      methods.clear();
    });
  }

  for (final size in [const Size(360, 800), const Size(1024, 900)]) {
    testWidgets('Agenda Mánager ordena y conserva los grupos en ${size.width} dp', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final folder = Platform.environment['SWL_EXPORT_SAMPLE_DIR'];
      final frame = GlobalKey();
      if (folder != null) {
        await tester.runAsync(() async {
          final fontDir = File(Platform.resolvedExecutable).parent.parent.parent.path;
          for (final (family, filename) in [
            ('Roboto', 'Roboto-Regular.ttf'), ('MaterialIcons', 'MaterialIcons-Regular.otf'),
          ]) {
            final file = File('$fontDir/material_fonts/$filename');
            await (FontLoader(family)
              ..addFont(file.readAsBytes().then(ByteData.sublistView))).load();
          }
        });
      }
      var gameReads = 0;
      http.Response gamePage(int _, List<Map<String, Object?>> rows) => jsonResponse(rows);
      respond = (request) async => switch (request.url.path.split('/').last) {
        'swl_v56_challenges' => jsonResponse([
          for (final (id, scheduled, game) in [
            ('far', '2026-12-12T18:00:00-04:00', null),
            ('near', '2026-12-08T20:00:00-04:00', null),
            ('first', '2026-12-08T18:00:00-04:00', null),
            ('older', '2026-12-02T18:00:00-04:00', 'older-game'),
            ('newer', '2026-12-03T18:00:00-04:00', 'newer-game'),
            ('playing', '2026-12-03T18:00:00-04:00', 'playing-game'),
            ('cancelled', '2026-12-03T18:00:00-04:00', 'cancelled-game'),
          ])
            {'id': id, 'scheduled_at': scheduled, 'game_id': game,
              'status': 'ACCEPTED', 'home_team_id': 'home', 'away_team_id': id},
        ]),
        'swl_live_games' => gamePage(gameReads++, [
          {'id': 'older-game', 'status': 'OFFICIAL', 'created_at': '2026-12-03T20:00:00Z'},
          {'id': 'newer-game', 'status': 'OFFICIAL', 'created_at': '2026-12-01T20:00:00Z'},
          {'id': 'playing-game', 'status': 'IN_PROGRESS', 'game_pin': '010101', 'home_runs': 2, 'away_runs': 1},
          {'id': 'cancelled-game', 'status': 'CANCELLED', 'game_pin': '020202'},

        ]),
        'teams' => jsonResponse([
          for (final (id, name) in [
            ('home', 'Locales'), ('far', 'Lejanos'), ('near', 'Cercanos'),
            ('first', 'Primeros'), ('older', 'Anteriores'), ('newer', 'Recientes'),
            ('playing', 'En cancha'), ('cancelled', 'Cancelado'),
          ]) {'id': id, 'name': name},
        ]),
        _ => jsonResponse([]),
      };
      await tester.pumpWidget(RepaintBoundary(key: frame, child: SoftballWorldApp(
        home: MasterScheduleTab(myTeamName: 'Locales', teamId: 'home',
          onActivateMatch: (_, _, _) {}, onOpenLinkedGame: (_) {}),
      )));
      await tester.pumpAndSettle();
      expect(gameReads, 1, reason: 'Los partidos vinculados se reutilizan de la consulta del equipo.');
      final first = find.text('Locales vs Primeros');
      final near = find.text('Locales vs Cercanos');
      final far = find.text('Locales vs Lejanos');
      expect(first, findsNothing);
      expect(find.text('Locales vs En cancha'), findsOneWidget);
      expect(find.textContaining('SWL-010101'), findsOneWidget);
      expect(find.text('Locales vs Cancelado'), findsNothing);
      await tester.tap(find.text('Próximos partidos'));
      await tester.pumpAndSettle();
      void expectBefore(Finder earlier, Finder later) {
        final a = tester.getTopLeft(earlier);
        final b = tester.getTopLeft(later);
        expect(a.dy < b.dy || (a.dy == b.dy && a.dx < b.dx), isTrue);
      }
      expectBefore(first, near);
      expectBefore(near, far);
      if (size.width >= 700) {
        expect(tester.getTopLeft(first).dy, tester.getTopLeft(near).dy);
      }
      expect(find.textContaining('martes, 08/12/2026 · 18:00'), findsOneWidget);
      await tester.pump(const Duration(seconds: 15));
      await tester.pumpAndSettle();
      expect(first, findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      final upcoming = find.text('Próximos partidos');
      await tester.ensureVisible(upcoming);
      await tester.tap(upcoming.hitTestable());
      await tester.pumpAndSettle();
      final results = find.text('Resultados oficiales');
      await tester.ensureVisible(results);
      await tester.tap(results.hitTestable());
      await tester.pumpAndSettle();
      expectBefore(find.text('Locales vs Recientes'), find.text('Locales vs Anteriores'));
      expect(tester.takeException(), isNull);
      if (folder != null) {
        await tester.runAsync(() async {
          final boundary = frame.currentContext!.findRenderObject() as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 1.5);
          try {
            final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
            await Directory(folder).create(recursive: true);
            await File('$folder/manager-${size.width.toInt()}-agenda.png').writeAsBytes(
              png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes));
          } finally {
            image.dispose();
          }
        });
      }
      await tester.pumpWidget(const SizedBox.shrink());
      methods.clear();
    });
  }

  testWidgets('Mi Equipo abre y renderiza el roster autorizado de Los Jodones', (tester) async {
    const teamId = '10000000-0000-4000-8000-000000000001';
    var reads = 0;
    respond = (request) async {
      switch (request.url.path.split('/').last) {
        case 'swl_can_manage_roster':
          return jsonResponse(true);
        case 'swl_v59_official_roster':
          expect(jsonDecode(request.body), {'p_team_id': teamId});
          reads++;
          return jsonResponse([
            {'player_id': 'p1', 'first_name': 'Ana', 'last_name': 'Pérez',
              'universal_id': 'SWL-0033', 'jersey_number': '23',
              'primary_position': 'SS', 'secondary_position': '2B'},
            if (reads > 1)
              {'player_id': 'p2', 'first_name': 'Luis', 'last_name': 'Díaz',
                'universal_id': 'SWL-0034', 'primary_position': 'P'},
          ]);
        default:
          return jsonResponse([]);
      }
    };
    await tester.pumpWidget(const SoftballWorldApp(home: MainAppMasterHub(
      userRole: 'manager', userName: 'Mánager LAB', teamName: 'Los Jodones',
      teamProvince: 'Santo Domingo',
      authorizedTeams: [{'id': teamId, 'name': 'Los Jodones', 'team_code': 'SWL-100000'}],
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mi Equipo'));
    await tester.pumpAndSettle();
    final entry = find.text('Roster oficial');
    await tester.scrollUntilVisible(entry, 150, scrollable: find.descendant(
      of: find.byType(MasterTeamTab), matching: find.byType(Scrollable),
    ));
    await tester.tap(entry);
    await tester.pumpAndSettle();

    expect(find.text('Roster oficial · Los Jodones'), findsOneWidget);
    expect(find.text('Ana Pérez'), findsOneWidget);
    expect(find.textContaining('SWL-0033'), findsOneWidget);
    expect(reads, 1);

    await tester.tap(find.byTooltip('Actualizar roster'));
    await tester.pumpAndSettle();
    expect(find.text('Ana Pérez'), findsOneWidget);
    expect(find.text('Luis Díaz'), findsOneWidget);
    expect(reads, 2);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Roster oficial'));
    await tester.pumpAndSettle();
    expect(find.text('Ana Pérez'), findsOneWidget);
    expect(reads, 3);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 11));
    methods.clear();
  });

  testWidgets('Guardar estadio actualiza el directorio abierto', (tester) async {
    var reads = 0;
    var saved = false;
    final client = Supabase.instance.client;
    respond = (request) async {
      switch (request.url.path.split('/').last) {
        case 'swl_pf_stadiums':
          reads++;
          return jsonResponse([if (saved) {'id': 'new', 'name': 'Estadio de prueba',
            'municipality': 'Santo Domingo', 'province': 'Distrito Nacional'}]);
        case 'swl_pf_stadium_submit':
          final body = jsonDecode(request.body) as Map;
          expect(body['p_team'], 'team-lab');
          expect(body['p_name'], 'Estadio de prueba');
          saved = true;
          return jsonResponse(true);
        default:
          return jsonResponse([]);
      }
    };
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
    for (final (label, value) in [
      ('Nombre', 'Estadio de prueba'), ('Provincia', 'Distrito Nacional'),
      ('Municipio', 'Santo Domingo'), ('Latitud', '18.48'), ('Longitud', '-69.93'),
    ]) {
      final field = find.byWidgetPredicate(
        (widget) => widget is TextField && widget.decoration?.labelText == label,
      );
      await tester.ensureVisible(field);
      await tester.enterText(field, value);
    }
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Registrar estadio'), findsNothing);
    expect(find.text('Estadio de prueba'), findsOneWidget);
    expect(reads, 2);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    methods.clear();
  });

  testWidgets('Registrar exige ambos nombres y cierra la ruta con los datos deportivos vacíos', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 875));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final auth = Supabase.instance.client.auth;
    final expiry = DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000;
    final payload = base64Url.encode(utf8.encode(jsonEncode({'exp': expiry})));
    await auth.recoverSession(jsonEncode({
      'access_token': 'e30.$payload.signature',
      'refresh_token': 'test-token',
      'token_type': 'bearer',
      'user': {'id': 'manager', 'aud': 'authenticated', 'created_at': '2026-11-29T00:00:00Z'},
    }));
    addTearDown(() => auth.signOut(scope: SignOutScope.local));
    final previous = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.withData({});
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = previous);
    final registrationRequests = <String>[];
    var signings = 0;
    respond = (request) async {
      switch (request.url.path.split('/').last) {
        case 'teams':
          return jsonResponse([{'id': 'home', 'name': 'Locales'}]);
        case 'swl_can_manage_roster':
          return jsonResponse(true);
        case 'swl_pf_register_and_sign':
          final params = jsonDecode(request.body) as Map;
          registrationRequests.add(params['p_request_id'] as String);
          expect(params['p_first_name'], 'Ana');
          expect(params['p_last_name'], 'Cuevas');
          expect(params['p_jersey_number'], isEmpty);
          expect(params['p_photo_url'], isEmpty);
          expect(params['p_secondary_position'], isEmpty);
          expect(params['p_primary_position'], 'EP');
          if (registrationRequests.length == 1) {
            return jsonResponse({'code':'XX000','message':'Sin respuesta'}, 500);
          }
          return jsonResponse({'player_id': '11111111-1111-4111-8111-111111111111',
            'universal_id': 'SWL-0099'});
        case 'swl_sign_player':
          signings++;
          return jsonResponse(null);
        default:
          return jsonResponse([]);
      }
    };
    String? notice;
    await tester.pumpWidget(SoftballWorldApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(onPressed: () async {
        notice = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (page) =>
          Scaffold(body: SingleChildScrollView(child: SwlPlayersLabPanel(
            registerMode: true, initialTeamId: 'home',
            onRegistered: (value) => Navigator.pop(page, value),
          )))));
      }, child: const Text('Abrir registro')),
    ))));
    await tester.tap(find.text('Abrir registro'));
    await tester.pumpAndSettle();
    final submit = find.widgetWithText(FilledButton, 'Registrar pelotero');
    Future<void> register() async {
      await tester.ensureVisible(submit);
      await tester.pumpAndSettle();
      await tester.tap(submit);
      await tester.pumpAndSettle();
    }
    await register();
    expect(find.textContaining('Nombre y apellido obligatorios'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Nombre *'), 'Ana');
    await register();
    expect(registrationRequests, isEmpty);
    await tester.enterText(find.widgetWithText(TextField, 'Apellido *'), 'Cuevas');
    await register();
    expect(find.textContaining('Reintenta con los mismos datos'), findsOneWidget);
    await register();
    expect(registrationRequests, hasLength(2));
    expect(registrationRequests.toSet(), hasLength(1));
    expect(signings, 0);
    expect(notice, contains('SWL-0099'));
    expect(notice, isNot(contains('11111111')));
    expect(find.text('Abrir registro'), findsOneWidget);
    methods.clear();
  });

  testWidgets('Box Score mantiene nombres y encabezado al desplazar', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 460));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    respond = (request) async {
      final table = request.url.path.split('/').last;
      return switch (table) {
        'swl_live_games' => jsonResponse({
          'id': 'game',
          'version': 1,
          'game_pin': 'SWL-378859',
          'home_team_id': 'home',
          'away_team_id': 'away',
          'status': 'IN_PROGRESS',
          'inning': 2,
          'is_top': true,
          'home_runs': 0,
          'away_runs': 0,
          'home_hits': 0,
          'away_hits': 0,
        }),
        'swl_game_lineups' => jsonResponse([
          {
            'team_id': 'away',
            'lineup': [
              for (var i = 1; i <= 12; i++) {'order': i, 'player_id': 'p$i'},
            ],
          },
        ]),
        'players' => jsonResponse([
          for (var i = 1; i <= 12; i++)
            {'id': 'p$i', 'first_name': 'Jugador $i'},
        ]),
        _ => jsonResponse([]),
      };
    };
    await tester.pumpWidget(
      MaterialApp(
        home: SwlGameDetailPage(
          gameId: 'game',
          boxScore: true,
          teamName: (id) => id,
          teamLogo: (_) => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('6'), findsWidgets);
    expect(find.text('Turno'), findsOneWidget);
    expect(find.text('·'), findsWidgets);
    expect(find.text('0*'), findsOneWidget);

    final name = find.text('Jugador 1');
    final header = find.text('Bateo · Pelotero');
    final pa = find.text('PA');
    final original = tester.getTopLeft(name);
    final originalPa = tester.getTopLeft(pa).dx;
    await tester.dragFrom(
      tester.getCenter(pa) + const Offset(100, 0),
      const Offset(-90, 0),
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(name), original);
    expect(tester.getTopLeft(pa).dx, lessThan(originalPa));

    final headerY = tester.getTopLeft(header).dy;
    await tester.dragFrom(tester.getCenter(name), const Offset(0, -90));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(header).dy, headerY);
    await tester.tap(find.widgetWithText(Tab, 'home'));
    await tester.pumpAndSettle();
    await tester.binding.setSurfaceSize(const Size(800, 440));
    await tester.pumpAndSettle();
    expect(find.text('Pitcheo · Pelotero'), findsOneWidget);
    expect(find.text('Box Score · SWL-378859'), findsOneWidget);
    expect(find.text('Jugador 1'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets(
    'El historial identifica saliente, entrante, equipo y turno o posición',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      respond = (request) async {
        if (request.url.path.endsWith('/swl_game_events')) {
          return jsonResponse([
            {
              'id': 'dp',
              'version': 2,
              'inning': 2,
              'is_top': true,
              'batting_team_id': 'visitante',
              'event_type': 'DOUBLE_PLAY',
              'event_data': {
                'batter_id': 'in',
                'runner_id': 'out',
                'outs_added': 2,
              },
            },
            {
              'id': 'sust',
              'version': 3,
              'inning': 2,
              'is_top': true,
              'batting_team_id': 'visitante',
              'event_type': 'SUBSTITUTION',
              'event_data': {
                'outgoing_player_id': 'out',
                'incoming_player_id': 'in',
                'batting_order': 6,
              },
            },
          ]);
        }
        if (request.url.path.endsWith('/swl_v56_pitching_events')) {
          return jsonResponse([
            {'version': 2, 'pitcher_id': 'p1'},
          ]);
        }
        if (request.url.path.endsWith('/swl_v56_pitcher_changes')) {
          return jsonResponse([
            {
              'team_id': 'local',
              'version': 4,
              'innings_number': 2,
              'old_pitcher_id': 'p1',
              'new_pitcher_id': 'p2',
            },
          ]);
        }
        if (request.url.path.endsWith('/players')) {
          return jsonResponse([
            {'id': 'out', 'first_name': 'Saliente'},
            {'id': 'in', 'first_name': 'Entrante'},
            {'id': 'p1', 'first_name': 'Lanzador A'},
            {'id': 'p2', 'first_name': 'Lanzador B'},
          ]);
        }
        return jsonResponse([]);
      };
      await tester.pumpWidget(
        MaterialApp(
          home: SwlAdvancedScoreboard(
            gamePin: 'SWL-TEST',
            homeTeam: 'Locales',
            awayTeam: 'Visitantes',
            liveSnapshot: SwlLiveScoreboardSnapshot.fromGame({
              'id': 'test',
              'version': 4,
              'inning': 2,
              'is_top': true,
              'home_team_id': 'local',
              'away_team_id': 'visitante',
              'status': 'IN_PROGRESS',
            }),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          'Visitantes: Sustitución · turno 6 · sale Saliente · entra Entrante',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'Locales: Cambio de pitcher · posición P · sale Lanzador A · entra Lanzador B',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'Doble play · bateador: Entrante · pitcher: Lanzador A',
        ),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 8));
    },
  );

  testWidgets(
    'Fan consulta la pizarra, equipos separados y jugadas de favoritos',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 740));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      methods.clear();
      respond = (request) async {
        if (request.url.path.endsWith('/rpc/swl_v59_spectator_box_source')) {
          return jsonResponse({
            'game': {
              'game_pin': 'SWL-TEST',
              'status': 'OFFICIAL',
              'version': 2,
              'inning': 1,
              'is_top': false,
              'away_team_id': 'away',
              'home_team_id': 'home',
              'away_runs': 0,
              'home_runs': 0,
              'away_hits': 1,
            },
            'events': [
              {
                'event_type': 'HIT',
                'batting_team_id': 'away',
                'inning': 1,
                'version': 1,
                'event_data': {'batter_id': 'away-player', 'batter_base': 2},
              },
            ],
            'pitches': [
              {'version': 1, 'pitcher_id': 'home-player', 'hits': 1, 'outs': 0},
            ],
            'players': [
              {
                'id': 'away-player',
                'first_name': 'Visitante',
                'last_name': 'Uno',
                'jersey_number': 12,
              },
            ],
          });
        }
        if (request.url.path.endsWith('/swl_game_lineups')) {
          return jsonResponse([
            {
              'team_id': 'away',
              'lineup': [
                {'order': 1, 'player_id': 'away-player'},
              ],
              'defensive_positions': {'away-player': '1B'},
            },
          ]);
        }
        if (request.url.path.endsWith('/players')) {
          return jsonResponse([
            {
              'id': 'away-player',
              'first_name': 'Visitante',
              'last_name': 'Uno',
              'jersey_number': 12,
            },
          ]);
        }
        if (request.url.path.endsWith('/swl_game_events')) {
          return jsonResponse([
            {
              'id': 'play',
              'event_type': 'HIT',
              'inning': 1,
              'is_top': true,
              'version': 1,
              'event_data': {'batter_id': 'away-player', 'batter_base': 2},
            },
          ]);
        }
        return jsonResponse([]);
      };
      final favorites = <String>{'player:away-player'};
      var scoringCalls = 0;
      Widget game(int version, bool isTop) => MaterialApp(
        home: SwlAdvancedScoreboard(
          gamePin: 'SWL-TEST',
          awayTeam: 'Visitantes',
          homeTeam: 'Locales',
          liveSnapshot: SwlLiveScoreboardSnapshot.fromGame({
            'id': 'spectator-test',
            'status': 'IN_PROGRESS',
            'version': version,
            'is_top': isTop,
            'inning': 1,
            'away_team_id': 'away',
            'home_team_id': 'home',
            'away_runs': version - 1,
          }),
          onLiveAction: (_, _, _) async {
            scoringCalls++;
          },
          spectator: SwlSpectatorView(
            detailed: true,
            isFavorite: favorites.contains,
            toggleFavorite: (id, _) async {
              favorites.remove(id);
            },
            publicGame: const {
              'lineups': [
                {
                  'team_id': 'away',
                  'id': 'away-player',
                  'order': 1,
                  'name': 'Visitante Uno',
                  'number': 12,
                  'position': '1B',
                },
                {
                  'team_id': 'home',
                  'id': 'home-player',
                  'order': 1,
                  'name': 'Local Uno',
                  'number': 8,
                  'position': 'P',
                },
              ],
            },
          ),
        ),
      );

      await tester.pumpWidget(game(1, true));
      await tester.pumpAndSettle();
      expect(find.textContaining('Última jugada:'), findsNothing);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Icon &&
              widget.semanticLabel == 'Pelotero favorito al bate',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Doble'), findsWidgets);
      for (final label in ['BOLA', 'STRIKE', 'OUT', 'BATAZO / HIT']) {
        expect(find.widgetWithText(ElevatedButton, label), findsNothing);
      }
      expect(find.byTooltip('Cambios de jugadores'), findsNothing);
      expect(find.byTooltip('Actualizar pizarra'), findsNothing);

      await tester.tap(find.text('Alineaciones'));
      await tester.pumpAndSettle();
      expect(find.text('1. Visitante Uno'), findsNothing);
      await tester.tap(find.text('Orden al bate'));
      await tester.pumpAndSettle();
      expect(find.text('1. Visitante Uno'), findsOneWidget);
      expect(find.text('#12 · 1B'), findsOneWidget);
      expect(find.text('1. Local Uno'), findsNothing);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Locales'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Orden al bate'));
      await tester.pumpAndSettle();
      expect(find.text('1. Local Uno'), findsOneWidget);
      expect(find.text('1. Visitante Uno'), findsNothing);

      await tester.pumpWidget(game(2, false));
      await tester.pumpAndSettle();
      expect(find.textContaining('BAJA'), findsOneWidget);
      expect(find.text('1. Local Uno'), findsOneWidget);
      await tester.tap(find.text('Estadísticas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bateo'));
      await tester.pumpAndSettle();
      expect(find.textContaining('AB 1 · H 1'), findsOneWidget);
      expect(scoringCalls, 0);
      expect(methods.every((method) => method == 'GET'), isTrue);
      await tester.tap(find.text('Box Score'));
      await tester.pumpAndSettle();
      expect(find.text('Box Score · SWL-TEST'), findsOneWidget);
      expect(find.textContaining('Visitante Uno'), findsOneWidget);
      expect(find.text('VB'), findsOneWidget);
      expect(find.byTooltip('Cambios de jugadores'), findsNothing);
      expect(methods.where((method) => method != 'GET'), ['POST']);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 8));
      methods.clear();
    },
  );

  testWidgets('Fan usa turno y relevos proyectados y conserva jugadas al cancelar', (tester) async {
    await tester.binding.setSurfaceSize(const Size(760, 1050));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    methods.clear();
    Widget scoreboard(int version, String status) {
      final game = <String, dynamic>{
        'id': 'public-fan', 'game_pin': 'SWL-TEST', 'status': status,
        'version': version, 'inning': 2, 'is_top': true,
        'home_team_id': 'home', 'away_team_id': 'away',
      };
      Map<String, dynamic> player(String id, String name) => {
        'id': id, 'first_name': name, 'jersey_number': '7', 'public_profile': true,
      };
      final source = {
        'game': game,
        'players': [
          player('old', 'Abridor Soto'), player('relief', 'Relevo Mateo'),
          player('one', 'Primero'), player('dh', 'Bateador DH'),
          player('out', 'Visitante Saliente'),
        ],
        'lineups': [
          {'team_id': 'home', 'pitcher_id': 'relief', 'lineup': [
            {'order': 1, 'player_id': 'one'},
          ]},
          {'team_id': 'away', 'designated_hitter_id': 'dh', 'lineup': [
            {'order': 2, 'player_id': 'dh'}, {'order': 1, 'player_id': 'one'},
          ]},
        ],
        'turns': [{'team_id': 'away', 'next_order': 2}],
        'pitches': [{'version': 2, 'pitcher_id': 'relief', 'outs': 1}],
        'changes': [{'team_id': 'home', 'version': 2, 'innings_number': 2,
          'old_pitcher_id': 'old', 'new_pitcher_id': 'relief'}],
        'events': [
          {'id': 'sub', 'version': 3, 'inning': 2, 'is_top': true, 'batting_team_id': 'away',
            'event_type': 'SUBSTITUTION', 'event_data': {
              'batting_order': 2, 'outgoing_player_id': 'out', 'incoming_player_id': 'dh',
            }},
        ],
      };
      return MaterialApp(home: SwlAdvancedScoreboard(
        gamePin: 'SWL-TEST', homeTeam: 'Locales', awayTeam: 'Visitantes',
        liveSnapshot: SwlLiveScoreboardSnapshot.fromGame(game),
        spectator: SwlSpectatorView(publicGame: {'source': source},
          detailed: true, isFavorite: (_) => false, toggleFavorite: null),
      ));
    }
    await tester.pumpWidget(scoreboard(3, 'IN_PROGRESS'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Bateador por sincronizar'), findsNothing);
    expect(find.textContaining('Lanzador por confirmar'), findsNothing);
    expect(find.textContaining('sale Visitante Saliente · entra Bateador DH'), findsOneWidget);
    expect(find.textContaining('sale Abridor Soto · entra Relevo Mateo'), findsOneWidget);
    expect(find.textContaining('Última jugada:'), findsNothing);
    await tester.tap(find.text('Alineaciones'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Orden al bate'));
    await tester.pumpAndSettle();
    expect(find.text('2. Bateador DH'), findsOneWidget);
    expect(find.textContaining('· DH'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Locales'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lanzadores'));
    await tester.pumpAndSettle();
    expect(find.text('Abridor Soto'), findsOneWidget);
    expect(find.text('Relevista · Activo'), findsOneWidget);
    expect(find.text('2. Relevo Mateo'), findsNothing);
    await tester.tap(find.text('Jugadas'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(scoreboard(4, 'CANCELLED'));
    await tester.pumpAndSettle();
    expect(find.text('Partido cancelado por ambos mánagers'), findsOneWidget);
    expect(find.textContaining('sale Visitante Saliente · entra Bateador DH'), findsOneWidget);
    expect(methods, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('La pizarra oficial de solo lectura acepta un cambio de turno', (
    tester,
  ) async {
    Widget scoreboard(int version, bool top) => MaterialApp(
      home: SwlAdvancedScoreboard(
        gamePin: 'SWL-123456',
        homeTeam: 'Equipo local',
        awayTeam: 'Equipo visitante',
        liveSnapshot: SwlLiveScoreboardSnapshot.fromGame({
          'id': 'partido-prueba',
          'home_team_id': 'local',
          'away_team_id': 'visitante',
          'home_manager_id': 'manager-local',
          'away_manager_id': 'manager-visitante',
          'status': 'IN_PROGRESS',
          'inning': 1,
          'is_top': top,
          'version': version,
        }),
      ),
    );

    await tester.pumpWidget(scoreboard(1, true));
    await tester.pumpAndSettle();
    expect(find.textContaining('SOLO LECTURA'), findsOneWidget);
    expect(find.textContaining('ALTA'), findsOneWidget);
    for (final label in ['BOLA', 'STRIKE', 'OUT', 'BATAZO / HIT']) {
      final button = find.widgetWithText(ElevatedButton, label);
      expect(tester.widget<ElevatedButton>(button).onPressed, isNull);
    }

    await tester.pumpWidget(scoreboard(2, false));
    await tester.pumpAndSettle();
    expect(find.textContaining('BAJA'), findsOneWidget);
    await tester.pumpWidget(scoreboard(1, true));
    await tester.pumpAndSettle();
    expect(find.textContaining('BAJA'), findsOneWidget);

    expect(methods, isNotEmpty);
    expect(methods.every((method) => method == 'GET'), isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Desbloquea al aplicar la versión oficial con historial pendiente',
    (tester) async {
      final auth = Supabase.instance.client.auth;
      final expiry =
          DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
          1000;
      final payload = base64Url.encode(
        utf8.encode(jsonEncode({'exp': expiry})),
      );
      await auth.recoverSession(
        jsonEncode({
          'access_token': 'e30.$payload.signature',
          'refresh_token': 'test-token',
          'token_type': 'bearer',
          'user': {
            'id': 'manager',
            'aud': 'authenticated',
            'created_at': '2026-11-29T00:00:00Z',
          },
        }),
      );
      addTearDown(() => auth.signOut(scope: SignOutScope.local));
      final send = Completer<void>();
      final history = Completer<http.Response>();
      final versions = <int>[];
      var gameReads = 0;
      var eventReads = 0;
      Map<String, dynamic> row(int version) => {
        'id': 'live-performance',
        'version': version,
        'status': 'IN_PROGRESS',
        'inning': 1,
        'is_top': true,
        'balls': version - 1,
        'away_manager_id': 'manager',
        'home_manager_id': 'other',
        'away_team_id': 'away',
        'home_team_id': 'home',
      };
      final initial = SwlLiveScoreboardSnapshot.fromGame(row(1));
      var latest = initial;
      respond = (request) async {
        if (request.url.path.endsWith('/swl_live_games')) gameReads++;
        if (request.url.path.endsWith('/swl_game_events') &&
            request.url.queryParameters['version'] == 'lte.2') {
          eventReads++;
          return history.future;
        }
        return jsonResponse([]);
      };
      await tester.pumpWidget(
        MaterialApp(
          home: SwlAdvancedScoreboard(
            gamePin: 'SWL-999999',
            homeTeam: 'Local',
            awayTeam: 'Visitante',
            liveSnapshot: initial,
            readOfficialSnapshot: () => latest,
            onLiveAction: (version, action, _) async {
              versions.add(version);
              if (version == 1) {
                await send.future;
                latest = SwlLiveScoreboardSnapshot.fromGame(row(2));
              }
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      final ball = find.widgetWithText(ElevatedButton, 'BOLA');
      await tester.tap(ball);
      await tester.pump();
      expect(tester.widget<ElevatedButton>(ball).onPressed, isNull);
      await tester.pump(const Duration(milliseconds: 120));
      expect(versions, [1]);
      send.complete();
      await tester.pump();
      expect(tester.widget<ElevatedButton>(ball).onPressed, isNotNull);
      expect(history.isCompleted, isFalse);
      expect(eventReads, 1);
      expect(gameReads, 0);
      await tester.tap(ball);
      await tester.pump();
      expect(versions, [1, 2]);
      history.complete(jsonResponse([]));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Deshacer DP usa la versión vigente tras cancelar y reabrir', (tester) async {
    await tester.binding.setSurfaceSize(const Size(760, 980));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final auth = Supabase.instance.client.auth;
    final expiry = DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000;
    final payload = base64Url.encode(utf8.encode(jsonEncode({'exp': expiry})));
    await auth.recoverSession(jsonEncode({
      'access_token': 'e30.$payload.signature',
      'refresh_token': 'test-token',
      'token_type': 'bearer',
      'user': {
        'id': 'manager',
        'aud': 'authenticated',
        'created_at': '2026-11-29T00:00:00Z',
      },
    }));
    addTearDown(() => auth.signOut(scope: SignOutScope.local));

    var version = 9;
    final sentVersions = <int>[];
    Map<String, dynamic> row() => {
      'id': 'dp-cancel',
      'version': version,
      'status': 'IN_PROGRESS',
      'inning': 1,
      'is_top': false,
      'away_manager_id': 'manager',
      'home_manager_id': 'other',
      'away_team_id': 'away',
      'home_team_id': 'home',
      if (version == 9) 'swl_cancel_requested_by': 'manager',
    };
    respond = (request) async {
      if (request.url.path.endsWith('/swl_live_games')) return jsonResponse(row());
      if (request.url.path.endsWith('/rpc/swl_v57_undo_last_out')) {
        final params = jsonDecode(request.body) as Map<String, dynamic>;
        expect(params['p_game_id'], 'dp-cancel');
        sentVersions.add(params['p_expected_version'] as int);
        if (version == 9) {
          version = 10;
          return jsonResponse({'code': 'P0001', 'message': 'GAME_STATE_CHANGED'}, 400);
        }
        version = 11;
        return jsonResponse({'id': 'dp-cancel', 'version': version, 'action': 'UNDO_OUT'});
      }
      if (request.url.path.endsWith('/swl_game_events')) {
        return jsonResponse([
          {
            'id': 'dp', 'version': 8, 'event_type': 'DOUBLE_PLAY',
            'inning': 1, 'is_top': true, 'batting_team_id': 'away',
            'event_data': {'outs_added': 2},
          },
          if (version == 11)
            {
              'id': 'undo', 'version': 11, 'event_type': 'UNDO_OUT',
              'inning': 1, 'is_top': true, 'batting_team_id': 'away',
              'event_data': {'reverts_version': 8},
            },
        ]);
      }
      if (request.url.path.endsWith('/rpc/swl_v59_event_fielding')) {
        return jsonResponse({});
      }
      return jsonResponse([]);
    };
    Future<void> open() async {
      await tester.pumpWidget(MaterialApp(home: SwlAdvancedScoreboard(
        gamePin: 'SWL-DP', homeTeam: 'Locales', awayTeam: 'Visitantes',
        liveSnapshot: SwlLiveScoreboardSnapshot.fromGame(row()),
        onLiveAction: (_, _, _) async {},
      )));
      await tester.pumpAndSettle();
    }
    Future<void> undo() async {
      await tester.tap(find.text('Deshacer doble play'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('DESHACER DOBLE PLAY'));
      await tester.pumpAndSettle();
    }
    await open();
    await undo();
    expect(sentVersions, [9]);
    expect(find.textContaining('GAME_STATE_CHANGED'), findsOneWidget);
    expect(find.text('Deshacer doble play'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await open();
    await undo();
    expect(sentVersions, [9, 10]);
    expect(find.text('Deshacer doble play'), findsNothing);
    expect(find.text('Deshacer último OUT'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Historial y banner caben en móviles y tablet durante sincronización', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final size in [const Size(320, 568), const Size(430, 932), const Size(900, 1200)]) {
      await tester.binding.setSurfaceSize(size);
      respond = (request) async => request.url.path.endsWith('/swl_game_events')
          ? jsonResponse({'code': 'PGRST100', 'message': 'Historial temporalmente pendiente'}, 400)
          : jsonResponse([]);
      final live = SwlLiveScoreboardSnapshot.fromGame({
        'id': 'historial-compacto', 'home_team_id': 'home', 'away_team_id': 'away',
        'inning': 1, 'is_top': true, 'version': 1, 'status': 'IN_PROGRESS',
      });
      await tester.pumpWidget(MaterialApp(home: SwlAdvancedScoreboard(
        key: ValueKey(size), gamePin: 'SWL-123456', homeTeam: 'Local', awayTeam: 'Visitante',
        liveSnapshot: live,
      )));
      await tester.pumpAndSettle();
      final history = find.text('HISTORIAL JUGADA A JUGADA:');
      final banner = find.text('Publicidad');
      expect(history, findsOneWidget);
      expect(find.textContaining('No se pudo actualizar el historial'), findsOneWidget);
      expect(banner, findsOneWidget);
      expect(tester.getTopLeft(banner).dy, greaterThan(tester.getBottomLeft(history).dy));
      await tester.ensureVisible(banner);
      await tester.pumpAndSettle();
      expect(banner.hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets(
    'La pizarra ofrece sustitución y actualización manual sin barra',
    (tester) async {
      var substituted = false;
      var gameReads = 0;
      var reconciliations = 0;
      respond = (request) async {
        if (request.url.path.endsWith('/swl_live_games')) {
          gameReads++;
          return jsonResponse({
            'id': 'partido-prueba',
            'status': 'IN_PROGRESS',
            'version': 2,
            'inning': 1,
            'is_top': false,
          });
        }
        return jsonResponse([]);
      };
      await tester.pumpWidget(
        MaterialApp(
          home: SwlAdvancedScoreboard(
            gamePin: 'SWL-123456',
            homeTeam: 'Local',
            awayTeam: 'Visitante',
            liveSnapshot: SwlLiveScoreboardSnapshot.fromGame({
              'id': 'partido-prueba',
              'status': 'IN_PROGRESS',
              'version': 1,
              'is_top': true,
            }),
            onLiveSubstitute: () => substituted = true,
            onLiveRefresh: () async {
              reconciliations++;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Cambios de jugadores'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sustituir bateador'));
      await tester.pumpAndSettle();
      expect(substituted, true);
      await tester.tap(find.byTooltip('Actualizar pizarra'));
      await tester.pumpAndSettle();
      expect(gameReads, greaterThan(0));
      expect(reconciliations, 1);
      expect(find.textContaining('BAJA'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Configuración carga y envía cambios con la revisión al guardar',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Map<String, dynamic>? sent;
      respond = (request) async {
        if (request.url.path.endsWith('/swl_v57_team_settings')) {
          return jsonResponse({
            'name': 'Los 300',
            'province': 'Santo Domingo',
            'revision': 4,
            'primary_color': '#FFAA00',
            'delegate': 'Delegada',
          });
        }
        if (request.url.path.endsWith('/swl_v57_update_team_settings')) {
          sent = jsonDecode(request.body) as Map<String, dynamic>;
          return jsonResponse({});
        }
        return jsonResponse([]);
      };
      Map<String, String>? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  saved = await Navigator.of(context).push<Map<String, String>>(
                    MaterialPageRoute(
                      builder: (_) => const SwlTeamSettings(
                        teamId: 'equipo',
                        name: 'Anterior',
                        province: '',
                      ),
                    ),
                  );
                },
                child: const Text('ABRIR CONFIGURACIÓN'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('ABRIR CONFIGURACIÓN'));
      await tester.pumpAndSettle();
      expect(find.text('Los 300'), findsOneWidget);
      await tester.tap(find.text('Color principal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Elegir color personalizado'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Código de color'),
        '#00aaff',
      );
      await tester.tap(find.text('Aplicar color'));
      await tester.pumpAndSettle();
      final save = find.text('GUARDAR CONFIGURACIÓN');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(sent?['p_expected_revision'], 4);
      expect((sent?['p_data'] as Map)['primary_color'], '#00AAFF');
      expect(saved?['primary_color'], '#00AAFF');
    },
  );

  testWidgets(
    'El historial se recupera aunque falle la consulta de alineaciones',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final firstResponse = Completer<http.Response>();
      var historyReads = 0;
      var connected = true;
      var laterRun = false;
      Map<String, dynamic> play(String type, Map<String, dynamic> data) => {
        'event_type': type,
        'event_data': data,
        'inning': 1,
        'is_top': true,
      };
      final walk = play('BALL', {'plate_appearance_completed': true});
      respond = (request) async {
        if (request.url.path.endsWith('/swl_game_lineups')) {
          return jsonResponse({
            'code': '42501',
            'message': 'Sin acceso a alineaciones',
          }, 403);
        }
        if (request.url.path.endsWith('/swl_game_events')) {
          expect(request.url.queryParameters['game_id'], 'eq.partido-prueba');
          expect(request.url.queryParameters['version'], anyOf('lte.1', 'lte.2'));
          expect(
            request.url.queryParameters['order'],
            'version.asc.nullslast,id.asc.nullslast',
          );
          historyReads++;
          if (historyReads == 1) return firstResponse.future;
          if (!connected)
            return jsonResponse({
              'code': '42501',
              'message': 'Lectura interrumpida',
            }, 403);
          return jsonResponse([
            play('BALL', {}),
            play('STRIKE', {'plate_appearance_completed': false}),
            walk,
            play('HIT', {'batter_base': '2'}),
            play('STRIKE', {'plate_appearance_completed': true}),
            play('RUNNER_MOVE', {}),
            play('OUT', {}),
            if (laterRun) play('RUN', {}),
          ]);
        }
        return jsonResponse([]);
      };
      Widget scoreboard(int version) => MaterialApp(
        home: SwlAdvancedScoreboard(
          gamePin: 'SWL-123456',
          homeTeam: 'Local',
          awayTeam: 'Visitante',
          liveSnapshot: SwlLiveScoreboardSnapshot.fromGame({
            'id': 'partido-prueba',
            'version': version,
            'inning': 1,
            'is_top': true,
          }),
        ),
      );
      await tester.pumpWidget(scoreboard(1));
      await tester.pump();
      await tester.pumpWidget(scoreboard(2));
      await tester.pump();
      firstResponse.complete(jsonResponse([walk]));
      await tester.pumpAndSettle();
      expect(historyReads, 2);
      expect(find.textContaining('Base por bolas'), findsOneWidget);
      expect(find.textContaining('Doble'), findsOneWidget);
      expect(find.textContaining('Partido: Out'), findsOneWidget);
      expect(find.textContaining('Partido: Bola'), findsNothing);
      expect(find.textContaining('Partido: Strike'), findsNothing);
      expect(find.textContaining('Ver también lanzamientos'), findsNothing);
      expect(find.textContaining('Ponche'), findsOneWidget);
      expect(find.textContaining('Movimiento de corredor'), findsOneWidget);
      expect(
        tester.getTopLeft(find.textContaining('Base por bolas')).dy,
        greaterThan(tester.getTopLeft(find.textContaining('Doble')).dy),
      );
      connected = false;
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(find.textContaining('Reintentando'), findsOneWidget);
      expect(find.textContaining('Doble'), findsOneWidget);

      connected = true;
      laterRun = true;
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(find.textContaining('Carrera registrada'), findsOneWidget);
      expect(find.textContaining('Reintentando'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(scoreboard(2));
      await tester.pumpAndSettle();
      expect(find.textContaining('Carrera registrada'), findsOneWidget);
      expect(find.textContaining('Doble'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

class _TestAuthStorage extends GotrueAsyncStorage {
  const _TestAuthStorage();

  @override
  Future<String?> getItem({required String key}) async => null;

  @override
  Future<void> setItem({required String key, required String value}) async {}

  @override
  Future<void> removeItem({required String key}) async {}
}
