import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_advanced_scoreboard.dart';
import 'package:softball_world_lineup/swl_finish_label.dart';
import 'package:softball_world_lineup/swl_official_box_score.dart';

void main() {
  test('extras solo cambia el final reglamentario de un partido terminado', () {
    String? label(Object? reason, {String status = 'OFFICIAL', int inning = 7, int limit = 6}) =>
        swlFinishLabel(reason, status: status, inning: inning, regulationInnings: limit);
    expect(label('Final reglamentario'), 'Final en entradas extras');
    expect(label('Final reglamentario', status: 'FINAL'), 'Final en entradas extras');
    expect(label('Final reglamentario', inning: 6), 'Final reglamentario');
    expect(label('Final reglamentario', limit: 7), 'Final reglamentario');
    expect(label('Acuerdo entre mánagers'), 'Acuerdo entre mánagers');
    expect(label('Súper knockout'), 'Súper knockout');
    expect(label(null, status: 'IN_PROGRESS'), isNull);
    expect(label(null, status: 'CANCELLED'), isNull);
    final export = SwlOfficialBoxScore({
      'status': 'OFFICIAL', 'inning': 7, 'regulation_innings': 6,
      'code': 'SWL-DEMO', 'finish': 'Final reglamentario',
    });
    expect(export.detail, endsWith('Final en entradas extras'));
  });

  testWidgets('historial agrupa medias entradas y el selector conserva sus opciones', (tester) async {
    final folder = Platform.environment['SWL_EXPORT_SAMPLE_DIR'];
    if (folder != null) {
      await tester.runAsync(() async {
        await Directory(folder).create(recursive: true);
        await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
        await (FontLoader('SwlVisualPreview')
          ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))).load();
      });
    }
    await tester.binding.setSurfaceSize(const Size(440, 690));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final surface = GlobalKey();
    SwlScorePlayRecord play(bool top, String badge, String name, String description) =>
        SwlScorePlayRecord(inning: 7, isTopInning: top, notation: badge, batterName: name, description: description);
    String? selected;
    final theme = ThemeData.dark().copyWith(
      scaffoldBackgroundColor: const Color(0xff080d14),
      primaryColor: Colors.amber,
      colorScheme: const ColorScheme.dark(primary: Colors.amber, surface: Color(0xff16202c)),
    );
    await tester.pumpWidget(RepaintBoundary(
      key: surface,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme.copyWith(
          textTheme: folder == null ? null : theme.textTheme.apply(fontFamily: 'SwlVisualPreview'),
        ),
        home: Scaffold(
          appBar: AppBar(title: const Text('Historial jugada a jugada')),
          body: Column(children: [
            Expanded(child: Container(
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xff16202c),
                borderRadius: BorderRadius.circular(10),
              ),
              child: SwlPlayHistoryList(
                awayTeam: 'Los Jodones', homeTeam: 'Los 300',
                plays: [
                  play(true, 'CF', 'Prueba Automática', 'Corredor fantasma en segunda'),
                  play(true, 'HR', 'Prueba Jodones-04', 'Jonrón'),
                  play(true, 'O', 'Prueba Jodones-05', 'Out'),
                  play(false, 'CF', 'Prueba 300-05', 'Corredor fantasma en segunda'),
                  play(false, 'ANULADO', 'Partido', 'Doble play anulado'),
                  play(false, 'HR', 'Prueba 300-06', 'Jonrón'),
                ],
              ),
            )),
            Builder(builder: (context) => OutlinedButton(
              onPressed: () async => selected = await showSwlGhostRunnerSelector(context, [('runner', 'Prueba 300-05')]),
              child: const Text('Corredor fantasma'),
            )),
          ]),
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
          await File('$folder/$name.png').writeAsBytes(bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes));
        } finally {
          image.dispose();
        }
      });
    }

    final top = find.text('7.ª ALTA · LOS JODONES AL BATE');
    final bottom = find.text('7.ª BAJA · LOS 300 AL BATE');
    expect(top, findsOneWidget);
    expect(bottom, findsOneWidget);
    expect(find.byIcon(Icons.shield_outlined), findsNWidgets(2));
    expect(tester.getTopLeft(top).dy, greaterThan(tester.getTopLeft(bottom).dy));
    expect(find.text('Partido: Doble play anulado'), findsOneWidget);
    expect(find.text('Prueba Jodones-04: Jonrón'), findsOneWidget);
    await capture('SWL-Historial-por-media-entrada');

    await tester.tap(find.text('Corredor fantasma'));
    await tester.pumpAndSettle();
    final header = find.text('Colocar corredor fantasma en segunda');
    expect(tester.widget<Text>(header).style?.color, Colors.amber);
    expect(find.text('Último out'), findsOneWidget);
    await capture('SWL-Selector-corredor-fantasma');
    await tester.tap(find.text('Último out'));
    await tester.pumpAndSettle();
    expect(selected, 'LAST_OUT');
  });
}
