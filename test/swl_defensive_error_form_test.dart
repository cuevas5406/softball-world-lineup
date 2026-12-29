import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_advanced_scoreboard.dart';
import 'package:softball_world_lineup/swl_live_scoreboard_snapshot.dart';

void main() {
  testWidgets('el formulario registra sin hipótesis y deja editar el out sugerido', (tester) async {
    final folder = Platform.environment['SWL_EXPORT_SAMPLE_DIR'];
    if (folder != null) {
      await tester.runAsync(() async {
        await Directory(folder).create(recursive: true);
        await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
        await (FontLoader('SwlFormPreview')
          ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))).load();
      });
    }
    await tester.binding.setSurfaceSize(const Size(440, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final surface = GlobalKey();
    Map<String, dynamic>? saved;
    final theme = ThemeData.dark().copyWith(
      scaffoldBackgroundColor: const Color(0xff080d14),
      primaryColor: Colors.amber,
      colorScheme: const ColorScheme.dark(
        primary: Colors.amber,
        surface: Color(0xff16202c),
      ),
    );
    await tester.pumpWidget(RepaintBoundary(
      key: surface,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme.copyWith(
          textTheme: folder == null ? null : theme.textTheme.apply(fontFamily: 'SwlFormPreview'),
        ),
        home: Scaffold(
          body: Center(
            child: Builder(builder: (context) => FilledButton(
              onPressed: () async {
                saved = await showSwlBattedBallForm(
                  context,
                  live: SwlLiveScoreboardSnapshot.fromGame({'outs': 0}),
                  order: 3,
                  batterId: 'demo',
                  batterName: 'Gabriel Rosario',
                  batterJersey: '24',
                  batterCode: 'SWL-0001',
                  defensiveError: true,
                  clEnabled: true,
                );
              },
              child: const Text('Abrir formulario'),
            )),
          ),
        ),
      ),
    ));
    Future<void> capture(String name) async {
      if (folder == null) return;
      await tester.runAsync(() async {
        final boundary = surface.currentContext!.findRenderObject() as RenderRepaintBoundary;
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
    Future<void> open() async {
      await tester.tap(find.text('Abrir formulario'));
      await tester.pumpAndSettle();
    }
    await open();
    expect(find.text('Usar out sugerido'), findsNothing);
    await capture('SWL-Error-opcional-cerrado');
    await tester.tap(find.text('REGISTRAR ERROR'));
    await tester.pumpAndSettle();
    expect(saved?['cl_evidence'], isEmpty);
    expect(saved?['p_batter_base'], 1);

    await open();
    await tester.tap(find.text('Sin el error · opcional'));
    await tester.pumpAndSettle();
    expect(find.text('Usar out sugerido'), findsOneWidget);
    expect(find.text('No se puede determinar'), findsOneWidget);
    await capture('SWL-Error-opcional-expandido');
    await tester.tap(find.text('Usar out sugerido'));
    await tester.pumpAndSettle();
    expect(find.text('Habría sido retirado'), findsOneWidget);
    await capture('SWL-Error-out-confirmado');
    await tester.tap(find.text('Habría sido retirado'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Primera').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('REGISTRAR ERROR'));
    await tester.pumpAndSettle();
    expect(saved?['cl_evidence'], {'0': 'FIRST'});
    expect(saved?['p_batter_base'], 1);
  });

  testWidgets('SWL-201244: un solo registro guarda evidencia con corredor en primera',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(600, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Map<String, dynamic>? saved;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () async {
          saved = await showSwlBattedBallForm(
            context,
            live: SwlLiveScoreboardSnapshot.fromGame({
              'outs': 1, 'bases_state': {'first': true},
            }),
            order: 6, batterId: 'b6', batterName: 'Bateador',
            batterJersey: '16', batterCode: 'SWL-0016',
            defensiveError: true, clEnabled: true,
          );
        },
        child: const Text('Abrir'),
      ),
    ))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Usar out sugerido'), findsNothing);
    expect(find.text('REGISTRAR ERROR'), findsOneWidget);
    await tester.ensureVisible(find.text('El error evitó el out del bateador'));
    await tester.tap(find.text('El error evitó el out del bateador'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('REGISTRAR ERROR'));
    await tester.tap(find.text('REGISTRAR ERROR'));
    await tester.pumpAndSettle();
    expect(saved?['p_batter_base'], 1);
    expect(saved?['p_first_to'], 2);
    expect(saved?['cl_evidence'], {'0': 'OUT', '1': 'FIRST'});
  });

}
