import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/swl_official_box_score.dart';
import '../lib/swl_game_box_data.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Map<String, dynamic> result({String status = 'OFFICIAL', int inning = 6}) => {
    'status': status,
    'code': 'SWL-000123',
    'inning': inning,
    'date': '2026-11-25T14:00:00Z',
    'away': {
      'id': 'a',
      'name': 'Visitante',
      'runs': 2,
      'hits': 4,
      'errors': 1,
      'innings': [2, 0, 0, 0, 0, 0],
    },
    'home': {
      'id': 'h',
      'name': 'Local',
      'runs': 3,
      'hits': 5,
      'errors': 0,
      'innings': [3, 0, 0, 0, 0, null],
    },
    'batting': [
      {
        'team_id': 'h',
        'name': 'José Pérez',
        'ab': 3,
        'h': 1,
        'hr': 0,
        'bb': 0,
        'k': 0,
        'sf': 1,
      },
    ],
    'pitching': [
      {'name': 'Ana Díaz', 'outs': 16, 'h': 4, 'bb': 2, 'k': 5},
    ],
  };

  test('FINAL y CANCELLED no se pueden exportar como oficiales', () {
    for (final status in ['FINAL', 'IN_PROGRESS', 'CANCELLED']) {
      expect(
        () => SwlOfficialBoxScore(result(status: status)),
        throwsStateError,
      );
    }
  });

  test('Conserva entradas extra, mitad sin jugar y datos ausentes', () {
    final official = SwlOfficialBoxScore(result(inning: 10));
    expect(official.tables.last.first, ['Equipo', '10', 'R', 'H', 'E']);
    expect(official.tables.first.last[6], '-');
    expect(official.tables.first.last[5], '0');
    expect(official.tables.last.last.skip(2), ['3', '5', '0']);
  });

  test('AVG usa hits y turnos oficiales, sin inventar datos ausentes', () {
    expect(swlBattingAverage({'ab': 4, 'h': 1}), '.250');
    expect(swlBattingAverage({'ab': 3, 'h': 2}), '.667');
    expect(swlBattingAverage({'ab': 0, 'h': 0}), '.000');
    expect(swlBattingAverage({'ab': null, 'h': 1}), '-');
    expect(swlBattingAverage({'ab': 2, 'h': 3}), '-');
    expect(swlBattingAverage({'ab': -1, 'h': 0}), '-');
  });

  test('Genera un PDF con estadísticas oficiales', () async {
    final bytes = await SwlOfficialBoxScore(result()).pdf();
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(1000));
  });

  testWidgets('PDF e imagen de un equipo excluyen pitcheo sin equipo confirmado', (tester) async {
    await tester.runAsync(() async {
      final sample = result()..['pitching'] = [
        {'name': 'Local identificado', 'team_id': 'h', 'outs': 3},
        {'name': 'Visitante identificado', 'team_name': 'Visitante', 'outs': 3},
        {'name': 'Histórico sin equipo', 'outs': 3},
      ];
      final score = SwlOfficialBoxScore(sample);
      final pdf = await score.pdf(teamId: 'h');
      expect(RegExp(r'/Type\s*/Page\b').allMatches(String.fromCharCodes(pdf)), hasLength(1));
      expect(await score.images(teamId: 'h'), hasLength(1));
      expect(await score.images(), hasLength(3));
    });
  });

  testWidgets('exporta equipo, global y marcador con paginación compacta', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await (FontLoader(
        'SwlReport',
      )..addFont(rootBundle.load('assets/fonts/NotoSans-Bold.ttf'))).load();
      final sample = result(inning: 10)..['code'] = 'SWL-DEMO';
      sample['finish'] = 'Final reglamentario';
      sample['regulation_innings'] = 6;
      (sample['away'] as Map).addAll(<String, Object>{
        'name': 'Tiburones del Este',
        'logo_url': 'https://logos.example/sharks.png',
        'innings': [0, 1, 0, 0, 1, 0, 0, 0, 0, 0],
      });
      (sample['home'] as Map).addAll(<String, Object>{
        'name': 'Halcones del Parque',
        'innings': [0, 2, 0, 0, 0, 0, 0, 0, 0, 1],
      });
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder)
        ..drawCircle(const ui.Offset(64, 64), 60, ui.Paint()..color = const ui.Color(0xff197c95))
        ..drawPath(ui.Path()
          ..moveTo(16, 82)
          ..quadraticBezierTo(49, 74, 62, 29)
          ..quadraticBezierTo(83, 45, 85, 65)
          ..quadraticBezierTo(98, 66, 111, 82)
          ..close(), ui.Paint()..color = const ui.Color(0xffeff8f9));
      final crest = recorder.endRecording();
      final crestImage = await crest.toImage(128, 128);
      final crestPng = (await crestImage.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      crestImage.dispose();
      crest.dispose();
      final batters = [
        'Ángel Núñez', 'Carlos Rosario', 'Gabriel de los Santos Rodríguez',
        'Mateo Alcántara', 'Luis Jiménez', 'José Pérez', 'Manuel Santana',
        'Raúl Gómez', 'Javier Peralta', 'Rafael Martínez', 'Miguel Paredes',
        'Joel Guzmán', 'Daniel Suárez', 'Francisco Arias',
      ];
      final report = SwlOfficialBoxScore(
        sample,
        loadLogo: (uri) async {
          expect(uri.host, 'logos.example');
          return crestPng;
        },
        reports: {
          for (final team in ['a', 'h'])
            team: [
              (
                title: 'Bateo',
                labels: SwlGameBoxData.battingLabels,
                rows: [
                  for (var i = 0; i < batters.length; i++)
                    (
                      '${batters[i]} · #${(team == 'h' ? 10 : 30) + i}',
                      [
                        '3',
                        i >= 11 ? '2' : '3',
                        i < (team == 'h' ? 3 : 2) ? '1' : '0',
                        i < (team == 'h' ? 5 : 4) ? '1' : '0',
                        '0',
                        '0',
                        '0',
                        i == 3 ? (team == 'h' ? '3' : '2') : '0',
                        i >= 11 ? '1' : '0',
                        i >= 4 && i < 11 ? '1' : '0',
                        '0',
                        i < (team == 'h' ? 5 : 4) ? '.333' : '.000',
                      ],
                    ),
                  (
                    'Total',
                    [
                      '42', '39', team == 'h' ? '3' : '2', team == 'h' ? '5' : '4',
                      '0', '0', '0', team == 'h' ? '3' : '2',
                      '3', '7', '0', team == 'h' ? '.128' : '.103',
                    ],
                  ),
                ],
              ),
              (
                title: 'Pitcheo',
                labels: SwlGameBoxData.pitchingLabels,
                rows: [
                  (
                    'Omar Ventura · #1',
                    ['5.2', team == 'h' ? '2' : '3', '2', '≥1', '2', '3', '0', '17', '26', '54', '—', team == 'h' ? '0.71' : '0.88', '23'],
                  ),
                  (
                    'Roberto Castillo · #8',
                    ['2.0', '1', '0', '0', '1', '2', '0', '7', '12', '21', '0.00', '1.00', '9'],
                  ),
                  (
                    'Ernesto Medina · #35',
                    ['1.1', '0', '0', '0', '0', '1', '0', '4', '8', '15', '0.00', '0.00', '5'],
                  ),
                  (
                    'Gustavo Méndez · #47',
                    ['1.0', '1', team == 'h' ? '0' : '1', team == 'h' ? '0' : '1', '0', '1', '0', '3', '7', '12', team == 'h' ? '0.00' : '6.00', '1.00', '5'],
                  ),
                  (
                    'Total',
                    ['10.0', team == 'h' ? '4' : '5', team == 'h' ? '2' : '3', team == 'h' ? '≥1' : '≥2', '3', '7', '0', '31', '53', '102', '—', team == 'h' ? '0.70' : '0.80', '42'],
                  ),
                ],
              ),
              (
                title: 'Defensa registrada',
                labels: const ['POS', 'Participación'],
                rows: [
                  for (final (i, position) in ['P', 'C', '1B', '2B', '3B', 'SS', 'LF', 'CF', 'RF'].indexed)
                    ('${batters[i]} · #${(team == 'h' ? 10 : 30) + i}', [position, 'Titular']),
                  ('${batters.last} · #${(team == 'h' ? 10 : 30) + batters.length - 1}', ['RF', 'Sustituto']),
                ],
              ),
            ],
        },
      );
      expect(report.detail, endsWith('Final en entradas extras'));
      expect(report.reportSections('h').map((e) => e.$1).toSet(), {'Halcones del Parque'});
      expect(report.reportSections(null).map((e) => e.$1).toSet(), {
        'Halcones del Parque',
        'Tiburones del Este',
      });
      final folder = Platform.environment['SWL_EXPORT_SAMPLE_DIR'];
      if (folder != null) await Directory(folder).create(recursive: true);
      for (final (label, team, pageCount) in [
        ('equipo', 'h', 1),
        ('global', null, 2),
      ]) {
        final pdf = await report.pdf(teamId: team);
        expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
        final pdfPages = RegExp(r'/Type\s*/Page\b').allMatches(String.fromCharCodes(pdf));
        expect(pdfPages.length, pageCount);
        final pages = await report.images(teamId: team);
        expect(pages.length, pageCount);
        for (final (index, png) in pages.indexed) {
          final size = ByteData.sublistView(png);
          expect(size.getUint32(16), 1080);
          expect(size.getUint32(20), inInclusiveRange(700, 2050));
          if (folder != null) {
            await File('$folder/$label-${index + 1}.png').writeAsBytes(png);
          }
        }
        if (folder != null) await File('$folder/$label.pdf').writeAsBytes(pdf);
      }
      final scoreboard = await report.images(scoreboardOnly: true);
      expect(scoreboard, hasLength(1));
      expect(ByteData.sublistView(scoreboard.single).getUint32(20), lessThan(650));
      if (folder != null) {
        await File('$folder/marcador.png').writeAsBytes(scoreboard.single);
      }
    });
  });

  testWidgets('Renderiza PNG con la firma del formato', (tester) async {
    await tester.runAsync(() async {
      final bytes = await SwlOfficialBoxScore(result(inning: 10)).png();
      expect(bytes.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
    });
  });
}
