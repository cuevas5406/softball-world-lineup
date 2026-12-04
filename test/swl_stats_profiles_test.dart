import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_stats_profiles.dart';

import 'swl_accumulated_stats_test.dart' show fixture;

void main() {
  testWidgets('perfiles muestran historial y adaptan el filtro de periodo', (tester) async {
    final folder = Platform.environment['SWL_EXPORT_SAMPLE_DIR'];
    if (folder != null) {
      await tester.runAsync(() async {
        await Directory(folder).create(recursive: true);
        await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
        await (FontLoader('SwlStatsPreview')
          ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))).load();
      });
    }
    await tester.binding.setSurfaceSize(const Size(440, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final key = GlobalKey();
    final data = [fixture('000001', 1, 1), fixture('000002', 1, 2, month: 10)];
    Future<void> render({required bool player}) async {
      final theme = ThemeData.dark();
      await tester.pumpWidget(RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme.copyWith(
            scaffoldBackgroundColor: const Color(0xff080d14),
            colorScheme: const ColorScheme.dark(primary: Colors.amber, surface: Color(0xff16202c)),
            textTheme: folder == null ? null : theme.textTheme.apply(fontFamily: 'SwlStatsPreview'),
          ),
          home: Scaffold(
            appBar: AppBar(title: Text(player ? 'Perfil del pelotero' : 'Perfil del equipo')),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              if (player)
                const ListTile(leading: CircleAvatar(child: Icon(Icons.person_outline)), title: Text('Gabriel Rosario'), subtitle: Text('SWL-0001 · #24 · P · 1B')),
              if (!player)
                const ListTile(leading: Icon(Icons.shield_outlined, color: Colors.amber), title: Text('Halcones'), subtitle: Text('SWL-100000 · Santo Domingo')),
              SwlAccumulatedPanel(
                key: ValueKey(player),
                profile: SwlStatsProfile(data, {
                  'home': {'name': 'Halcones'}, 'away': {'name': 'Tiburones'},
                }, playerId: player ? 'p' : null),
                teamId: player ? null : 'home',
                now: DateTime(2026,11,30),
              ),
            ]),
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }
    Future<void> capture(String name) async {
      if (folder == null) return;
      await tester.runAsync(() async {
        final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 2);
        try {
          final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
          await File('$folder/$name.png').writeAsBytes(bytes.buffer.asUint8List(
            bytes.offsetInBytes, bytes.lengthInBytes,
          ));
        } finally {
          image.dispose();
        }
      });
    }
    Future<void> openGroup(String title) async {
      final header = find.text(title);
      await Scrollable.ensureVisible(tester.element(header));
      await tester.pumpAndSettle();
      await tester.tap(header);
      await tester.pumpAndSettle();
    }
    await render(player: true);
    expect(find.text('Todos los equipos representados'), findsOneWidget);
    expect(find.textContaining('Representó a Halcones'), findsNothing);
    await openGroup('Historial de partidos oficiales');
    expect(find.textContaining('Representó a Halcones'), findsNWidgets(2));
    await capture('SWL-V58-Perfil-Pelotero');
    await tester.tap(find.text('Histórico general'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mes').last);
    await tester.pumpAndSettle();
    expect(find.text('SWL-000001'), findsOneWidget);
    expect(find.text('SWL-000002'), findsNothing);
    await render(player: false);
    await openGroup('Resultados oficiales');
    await openGroup('Defensa');
    expect(find.textContaining('2 V · 0 D'), findsOneWidget);
    expect(find.textContaining('2 errores oficiales'), findsOneWidget);
    await capture('SWL-V58-Perfil-Equipo');
  });

  testWidgets('El filtro conserva el historial abierto durante una consulta y tras un fallo', (tester) async {
    final response = Completer<SwlStatsProfile>();
    final games = [fixture('000001', 1, 1)];
    final profile = SwlStatsProfile(games, const {
      'home': {'name': 'Halcones'}, 'away': {'name': 'Tiburones'},
    }, playerId: 'p');
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ListView(children: [
      SwlAccumulatedPanel(profile: profile, now: DateTime(2026, 11, 30),
        loadFilter: (_) => response.future),
    ]))));
    await tester.tap(find.text('Historial de partidos oficiales'));
    await tester.pumpAndSettle();
    expect(find.text('SWL-000001'), findsOneWidget);
    await tester.tap(find.text('Año'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mes').last);
    await tester.pumpAndSettle();
    expect(find.text('SWL-000001'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    response.completeError(StateError('Conexión interrumpida'));
    await tester.pumpAndSettle();
    expect(find.text('SWL-000001'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
  });

}
