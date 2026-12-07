import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'swl_agenda_date.dart';
import 'swl_pitching_stats.dart';
import 'swl_finish_label.dart';
import 'swl_team_lookup.dart';

const _reportSymbols = 'assets/fonts/NotoSansMath-Report.ttf';
Future<void>? _symbolsFont;
const _brandAsset = 'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png';

List<Map<String, dynamic>> swlRows(dynamic data) => data is List
    ? data.whereType<Map>().map(Map<String, dynamic>.from).toList()
    : [];

Future<Map<String, dynamic>> swlReadSpectatorGame(String id) async {
  final client = Supabase.instance.client;
  try {
    final result = await client
        .rpc('swl_v57_spectator_game', params: {'p_game_id': id})
        .timeout(const Duration(seconds: 12));
    if (result is! Map) throw StateError('El partido ya no está disponible.');
    return Map<String, dynamic>.from(result);
  } on PostgrestException catch (error) {
    if (error.code != 'PGRST202' && error.code != '42883') rethrow;
  }

  final game = await client
      .from('swl_live_games')
      .select(
        'id,game_pin,status,created_at,version,inning,swl_regulation_innings,swl_finish_reason,'
        'home_team_id,home_runs,home_hits,home_errors,home_innings,'
        'away_team_id,away_runs,away_hits,away_errors,away_innings',
      )
      .eq('id', id)
      .inFilter('status', ['IN_PROGRESS', 'FINAL', 'OFFICIAL', 'CANCELLED'])
      .single()
      .timeout(const Duration(seconds: 12));
  final teams = await swlQueryTeams(
    (columns) async => await client
        .from('teams')
        .select(columns)
        .inFilter('id', [game['home_team_id'], game['away_team_id']])
        .timeout(const Duration(seconds: 12)),
  );
  Map<String, dynamic> team(String side) => {
    'id': game['${side}_team_id'],
    ...?teams.where((row) => row['id'] == game['${side}_team_id']).firstOrNull,
    for (final field in ['runs', 'hits', 'errors', 'innings'])
      field: game['${side}_$field'],
  };
  final result = <String, dynamic>{
    'id': id,
    'code': game['game_pin'],
    'status': game['status'],
    'date': game['created_at'],
    'inning': game['inning'],
    'regulation_innings': game['swl_regulation_innings'],
    'finish': game['swl_finish_reason'],
    'home': team('home'),
    'away': team('away'),
  };
  if (game['status'] != 'OFFICIAL') return result;
  final ids = <String>{};
  try {
    final totals = await swlLoadPitching(
      client,
      id,
      (game['version'] as num).toInt(),
    );
    if (totals != null && totals.isNotEmpty) {
      result['pitching'] = [
        for (final entry in totals.entries)
          {
            'player_id': entry.key,
            'outs': entry.value.outs,
            'h': entry.value.hits,
            'bb': entry.value.walks,
            'k': entry.value.strikeouts,
          },
      ];
      ids.addAll(totals.keys);
    }
  } on PostgrestException {
    // Se puede compartir el marcador si la estadística no está visible.
  }
  if (ids.isNotEmpty) {
    try {
      final players = await client
          .from('players')
          .select('id,first_name,last_name')
          .inFilter('id', ids.toList())
          .timeout(const Duration(seconds: 12));
      final names = {
        for (final p in players)
          p['id']: "${p['first_name'] ?? ''} ${p['last_name'] ?? ''}".trim(),
      };
      for (final category in ['batting', 'pitching']) {
        if (result[category] case final List rows) {
          for (final row in rows.cast<Map>()) {
            row['name'] = names[row['player_id']];
          }
        }
      }
    } on PostgrestException {
      // Las filas sin nombre confirmado se omiten del documento.
    }
  }
  return result;
}

String _display(Object? value) => value?.toString() ?? '-';

/// Promedio calculado solo con AB y H confirmados; nunca se infiere un cero.
String swlBattingAverage(Map<String, dynamic> row) {
  final ab = row['ab'];
  final hits = row['h'];
  if (ab is! num || hits is! num || ab < 0 || hits < 0 || hits > ab) {
    return '-';
  }
  if (ab == 0) return '.000';
  return (hits / ab).toStringAsFixed(3).replaceFirst('0.', '.');
}

typedef SwlReportTable = ({
  String title,
  List<String> labels,
  List<(String, List<String>)> rows,
});

typedef _ExportTable = ({String title, List<List<String>> rows});
typedef _ExportPage = ({String? team, int part, List<_ExportTable> tables});

class SwlOfficialBoxScore {
  SwlOfficialBoxScore(this.data, {this.reports = const {}, this.loadLogo}) {
    if (data['status'] != 'OFFICIAL')
      throw StateError('El resultado aún requiere las dos firmas.');
  }

  final Map<String, dynamic> data;
  final Map<String, List<SwlReportTable>> reports;
  final Future<Uint8List> Function(Uri)? loadLogo;
  Map<String, dynamic> side(String key) =>
      Map<String, dynamic>.from(data[key] as Map);
  String get code => _display(data['code']);
  String get date {
    final parsed = swlParseGameInstant(data['date']);
    return parsed == null
        ? '-'
        : swlVenueDate(parsed);
  }

  List<List<List<String>>> get tables => _scoreboardTables(9);

  List<List<List<String>>> _scoreboardTables(int columns) {
    final sides = [side('away'), side('home')];
    final count = sides.fold<int>(
      max(1, (data['inning'] as num?)?.toInt() ?? 1),
      (largest, team) => max(largest, (team['innings'] as List?)?.length ?? 0),
    );
    return [
      for (var start = 0; start < count; start += columns)
        [
          [
            'Equipo',
            for (var i = start; i < min(count, start + columns); i++) '${i + 1}',
            'R',
            'H',
            'E',
          ],
          for (final team in sides)
            [
              _display(team['name']),
              for (var i = start; i < min(count, start + columns); i++)
                _display(
                  i < ((team['innings'] as List?)?.length ?? 0)
                      ? (team['innings'] as List)[i]
                      : null,
                ),
              for (final key in ['runs', 'hits', 'errors']) _display(team[key]),
            ],
        ],
    ];
  }

  String get headline =>
      "${side('away')['name']} ${_display(side('away')['runs'])} - ${_display(side('home')['runs'])} ${side('home')['name']}";
  String get detail {
    final finish = swlFinishLabel(data['finish'], status: data['status'],
      inning: data['inning'], regulationInnings: data['regulation_innings']);
    return '$code · $date · ${finish ?? 'Resultado oficial'}';
  }

  Iterable<(String, SwlReportTable)> reportSections(String? teamId) sync* {
    for (final key in ['away', 'home']) {
      final team = side(key);
      if (teamId != null && team['id'] != teamId) continue;
      for (final report in reports[team['id']] ?? const <SwlReportTable>[]) {
        yield (_display(team['name']), report);
      }
    }
  }

  Future<Map<String, Uint8List>> _teamLogos() async {
    final fallback = await _shield();
    return Map.fromEntries(await Future.wait([
      for (final key in ['away', 'home'])
        () async {
          final uri = Uri.tryParse(swlTeamLogo(side(key)) ?? '');
          if (uri != null && uri.scheme == 'https' && uri.host.isNotEmpty) {
            try {
              final bytes = await (loadLogo?.call(uri) ??
                      NetworkAssetBundle(uri).load(uri.toString()).then(
                        (data) => data.buffer.asUint8List(
                          data.offsetInBytes, data.lengthInBytes,
                        ),
                      ))
                  .timeout(const Duration(seconds: 4));
              if (bytes.length <= 2 * 1024 * 1024) {
                final codec = await ui.instantiateImageCodec(bytes, targetWidth: 200);
                try {
                  final image = (await codec.getNextFrame()).image;
                  try {
                    return MapEntry(key, await _pngBytes(image));
                  } finally {
                    image.dispose();
                  }
                } finally {
                  codec.dispose();
                }
              }
            } catch (_) {
              // Also use the shield for an unavailable or invalid logo.
            }
          }
          return MapEntry(key, fallback);
        }(),
    ]));
  }

  static Future<Uint8List> _pngBytes(ui.Image image) async {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw StateError('No se pudo renderizar la imagen.');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  static Future<Uint8List> _shield() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final shape = Path()
      ..moveTo(64, 8)
      ..lineTo(113, 24)
      ..lineTo(108, 70)
      ..quadraticBezierTo(101, 101, 64, 120)
      ..quadraticBezierTo(27, 101, 20, 70)
      ..lineTo(15, 24)
      ..close();
    canvas.drawPath(shape, Paint()..color = const Color(0xff263c54));
    canvas.drawPath(shape, Paint()
      ..color = const Color(0xffffc947)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4);
    canvas.drawCircle(const Offset(64, 61), 22, Paint()..color = Colors.white);
    final seam = Paint()
      ..color = const Color(0xffae443d)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    canvas.drawPath(Path()..moveTo(53, 43)..quadraticBezierTo(66, 61, 53, 79), seam);
    canvas.drawPath(Path()..moveTo(75, 43)..quadraticBezierTo(62, 61, 75, 79), seam);
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(128, 128);
      try {
        return await _pngBytes(image);
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
  }

  static String _shirtFirst(String name) {
    final split = name.lastIndexOf(' · #');
    return split < 0 ? name : '${name.substring(split + 3)} · ${name.substring(0, split)}';
  }

  List<_ExportTable> _statistics(String id) {
    final current = reports[id];
    if (current != null) {
      return [
        for (final report in current)
          if (report.rows.isNotEmpty)
            (
              title: report.title,
              rows: [
                if (report.labels.firstOrNull == 'Turno') ...[
                  ['Turno', 'Pelotero', ...report.labels.skip(1)],
                  for (final (name, values) in report.rows)
                    [values.first, _shirtFirst(name), ...values.skip(1)],
                ] else ...[
                  ['Pelotero', ...report.labels],
                  for (final (name, values) in report.rows) [_shirtFirst(name), ...values],
                ],
              ],
            ),
      ];
    }
    if (reports.isNotEmpty) return [];
    final batting = swlRows(data['batting']).where(
      (row) => row['team_id'] == id && row['name'] != null,
    );
    return [
      if (batting.isNotEmpty)
        (
          title: 'Bateo',
          rows: [
            ['Pelotero', 'AB', 'R', 'H', '2B', '3B', 'HR', 'RBI', 'BB', 'K', 'AVG'],
            for (final row in batting)
              [
                _shirtFirst(_display(row['name'])),
                for (final key in ['ab', 'r', 'h', 'doubles', 'triples', 'hr', 'rbi', 'bb', 'k'])
                  _display(row[key]),
                swlBattingAverage(row),
              ],
          ],
        ),
      ..._legacyPitching(id),
    ];
  }

  String? _pitchingTeam(Map<String, dynamic> row) {
    final teams = [side('away'), side('home')];
    if (row['team_id'] case final String id) {
      return teams.any((team) => team['id'] == id) ? id : null;
    }
    final matches = teams.where((team) =>
      row['team_name'] != null && team['name'] == row['team_name']).toList();
    return matches.length == 1 ? matches.single['id'] as String? : null;
  }

  List<_ExportTable> _legacyPitching(String? teamId) {
    final pitching = swlRows(data['pitching']).where((row) =>
      row['name'] != null && _pitchingTeam(row) == teamId);
    if (reports.isNotEmpty || pitching.isEmpty) return [];
    return [
      (
        title: 'Pitcheo',
        rows: [
          ['Pitcher', 'Equipo', 'IP', 'H', 'BB', 'K'],
          for (final row in pitching)
            [
              _shirtFirst(_display(row['name'])),
              _display(row['team_name']),
              if (row['outs'] case final num outs) '${outs ~/ 3}.${outs % 3}' else '—',
              for (final key in ['h', 'bb', 'k']) _display(row[key]),
            ],
        ],
      ),
    ];
  }

  List<_ExportPage> _pages({
    String? teamId,
    bool scoreboardOnly = false,
    required int capacity,
  }) {
    if (scoreboardOnly) return [(team: null, part: 1, tables: [])];
    final teams = [side('away'), side('home')];
    final pages = <_ExportPage>[];
    for (final team in teams.where((team) => teamId == null || team['id'] == teamId)) {
      final sections = _statistics(team['id'].toString());
      if (sections.isEmpty) continue;
      var part = 1;
      var available = capacity;
      var blocks = <_ExportTable>[];
      void nextPage() {
        pages.add((team: _display(team['name']), part: part++, tables: blocks));
        blocks = [];
        available = capacity;
      }
      for (final section in sections) {
        final rows = section.rows;
        var index = 1;
        while (index < rows.length) {
          // Heading and labels consume two row units. Keep at least two data
          // rows together when the table would otherwise strand its total.
          final nameColumn = rows.first.first == 'Turno' ? 1 : 0;
          final firstCost = _rowUnits(rows[index], nameColumn);
          final nextCost = index + 1 < rows.length ? _rowUnits(rows[index + 1], nameColumn) : 0;
          if (blocks.isNotEmpty && available < 2 + firstCost + nextCost) nextPage();
          var end = index;
          var used = 2;
          while (end < rows.length && used + _rowUnits(rows[end], nameColumn) <= available) {
            used += _rowUnits(rows[end++], nameColumn);
          }
          if (end == index) end++;
          if (end == rows.length - 1 && rows.last[nameColumn] == 'Total' && end > index + 1) {
            used -= _rowUnits(rows[--end], nameColumn);
          }
          blocks.add((
            title: index == 1 ? section.title : '${section.title} · continuación',
            rows: [rows.first, ...rows.sublist(index, end)],
          ));
          available -= used;
          index = end;
          if (index < rows.length) nextPage();
        }
      }
      if (blocks.isNotEmpty) nextPage();
    }
    final legacy = teamId == null ? _legacyPitching(null) : const <_ExportTable>[];
    if (legacy.isNotEmpty) pages.add((team: null, part: 1, tables: legacy));
    return pages.isEmpty ? [(team: null, part: 1, tables: [])] : pages;
  }

  static int _rowUnits(List<String> row, int nameColumn) =>
      max(1, (row[nameColumn].runes.length / (row.length > 11 ? 34 : 42)).ceil());

  Future<Uint8List> pdf({String? teamId}) async {
    final doc = pw.Document(title: 'Box Score $code', author: 'Softball World Lineup');
    final brand = pw.MemoryImage((await rootBundle.load(_brandAsset)).buffer.asUint8List());
    final logos = (await _teamLogos()).map((key, bytes) => MapEntry(key, pw.MemoryImage(bytes)));
    final theme = pw.ThemeData.withFont(
      base: pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSans-Regular.ttf')),
      bold: pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSans-Bold.ttf')),
      fontFallback: [pw.Font.ttf(await rootBundle.load(_reportSymbols))],
    );
    const navy = PdfColor.fromInt(0xff162438);
    const gold = PdfColor.fromInt(0xffffc947);
    final scoreBlocks = _scoreboardTables(12);
    final pages = _pages(teamId: teamId, capacity: max(12, 48 - 4 * scoreBlocks.length));
    pw.Widget table(List<List<String>> rows) {
      final count = rows.first.length;
      final nameColumn = rows.first.first == 'Turno' ? 1 : 0;
      return pw.TableHelper.fromTextArray(
        headers: rows.first,
        data: rows.skip(1).toList(),
        headerDecoration: const pw.BoxDecoration(color: navy),
        headerStyle: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 8),
        cellStyle: const pw.TextStyle(fontSize: 8),
        cellDecoration: (column, value, row) => pw.BoxDecoration(
          color: row == rows.length - 1 && rows.last[nameColumn] == 'Total'
              ? const PdfColor.fromInt(0xffffefc2)
              : row.isEven ? PdfColors.grey100 : PdfColors.white,
        ),
        cellAlignments: {nameColumn: pw.Alignment.centerLeft},
        headerAlignments: {nameColumn: pw.Alignment.centerLeft},
        cellAlignment: pw.Alignment.center,
        cellPadding: const pw.EdgeInsets.symmetric(horizontal: 2, vertical: 1.5),
        columnWidths: {
          for (var col = 0; col < count; col++)
            col: pw.FlexColumnWidth(col == nameColumn ? (count > 10 ? 6 : count < 5 ? 4 : 3.3) : 1),
        },
      );
    }
    pw.Widget teamHeader(String key) => pw.Expanded(
      child: pw.Column(children: [
        pw.Image(logos[key]!, width: 38, height: 38, fit: pw.BoxFit.contain),
        pw.SizedBox(height: 4),
        pw.Text(_display(side(key)['name']), textAlign: pw.TextAlign.center,
          style: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 10)),
      ]),
    );
    for (final page in pages) {
      doc.addPage(pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        theme: theme,
        margin: const pw.EdgeInsets.fromLTRB(24, 22, 24, 22),
        footer: (context) => pw.Row(
          children: [
            pw.Expanded(
              child: page.tables.isEmpty ? pw.SizedBox() : pw.Text(
                '≥ Mínimo confirmado   ·   — Dato indeterminado',
                style: const pw.TextStyle(fontSize: 7),
              ),
            ),
            pw.Text('${context.pageNumber}', style: const pw.TextStyle(fontSize: 8)),
          ],
        ),
        build: (_) => [
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: const pw.BoxDecoration(color: navy, borderRadius: pw.BorderRadius.all(pw.Radius.circular(6))),
            child: pw.Column(children: [
              pw.Row(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
                pw.Image(brand, width: 25, height: 25),
                pw.SizedBox(width: 7),
                pw.Text('SOFTBALL WORLD LINEUP', style: pw.TextStyle(color: gold, fontSize: 10, fontWeight: pw.FontWeight.bold)),
              ]),
              pw.SizedBox(height: 5),
              pw.Row(children: [
                teamHeader('away'),
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 11),
                  child: pw.Text('${_display(side('away')['runs'])}  –  ${_display(side('home')['runs'])}',
                    style: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 25)),
                ),
                teamHeader('home'),
              ]),
              pw.SizedBox(height: 5),
              pw.Text('Resultado oficial · $detail', textAlign: pw.TextAlign.center,
                style: const pw.TextStyle(fontSize: 8, color: PdfColors.white)),
            ]),
          ),
          for (final rows in scoreBlocks) ...[pw.SizedBox(height: 4), table(rows)],
          if (page.team != null) pw.Padding(
            padding: const pw.EdgeInsets.only(top: 8),
            child: pw.Text('${page.team}${page.part > 1 ? ' · Continuación ${page.part}' : ''}',
              style: pw.TextStyle(color: navy, fontWeight: pw.FontWeight.bold, fontSize: 13)),
          ),
          for (final block in page.tables) ...[
            pw.SizedBox(height: 6),
            pw.Text(block.title, style: pw.TextStyle(color: navy, fontSize: 10, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 2),
            table(block.rows),
          ],
        ],
      ));
    }
    return doc.save();
  }

  Future<List<Uint8List>> images({
    String? teamId,
    bool scoreboardOnly = false,
  }) async {
    await (_symbolsFont ??= (FontLoader('SwlReportSymbols')
      ..addFont(rootBundle.load(_reportSymbols))).load());
    final logos = await _teamLogos();
    final brand = (await rootBundle.load(_brandAsset)).buffer.asUint8List();
    final scoreBlocks = _scoreboardTables(12);
    final pages = _pages(
      teamId: teamId, scoreboardOnly: scoreboardOnly,
      capacity: max(12, 48 - 3 * scoreBlocks.length),
    );
    return [
      for (final (index, page) in pages.indexed)
        await _pngPage(page, scoreBlocks, index + 1, pages.length, logos, brand),
    ];
  }

  Future<Uint8List> png() async => (await images(scoreboardOnly: true)).first;

  Future<Uint8List> _pngPage(
    _ExportPage page,
    List<List<List<String>>> scoreBlocks,
    int index,
    int total,
    Map<String, Uint8List> logos,
    Uint8List brand,
  ) async {
    const width = 1080;
    const navy = Color(0xff111b2a);
    const gold = Color(0xffffc947);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawColor(navy, BlendMode.src);
    TextPainter painter(String value, double w, double size, {
      Color color = Colors.white, TextAlign align = TextAlign.center,
      bool singleLine = false,
    }) {
      TextSpan span(double fontSize) => TextSpan(
        text: value,
        style: TextStyle(
          fontSize: fontSize, color: color, fontFamily: 'SwlReport',
          fontFamilyFallback: const ['SwlReportSymbols'], fontWeight: FontWeight.w700,
        ),
      );
      final layout = TextPainter(
        text: span(size),
        textAlign: align,
        textDirection: ui.TextDirection.ltr,
      );
      if (singleLine) {
        layout.layout();
        if (layout.width > w) layout.text = span(size * w / layout.width * .98);
      }
      return layout..layout(minWidth: w, maxWidth: w);
    }
    void text(String value, double x, double y, double w, double size, {
      Color color = Colors.white, TextAlign align = TextAlign.center,
    }) {
      final layout = painter(value, w, size, color: color, align: align);
      layout.paint(canvas, Offset(x, y));
      layout.dispose();
    }
    Future<void> logo(Uint8List bytes, Rect box) async {
      final codec = await ui.instantiateImageCodec(bytes);
      try {
        final image = (await codec.getNextFrame()).image;
        try {
          final scale = min(box.width / image.width, box.height / image.height);
          canvas.drawImageRect(
            image, Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
            Rect.fromCenter(center: box.center, width: image.width * scale, height: image.height * scale),
            Paint()..filterQuality = FilterQuality.medium,
          );
        } finally {
          image.dispose();
        }
      } finally {
        codec.dispose();
      }
    }

    await logo(brand, const Rect.fromLTWH(275, 28, 55, 55));
    text('SOFTBALL WORLD LINEUP', 342, 35, 475, 29, color: gold, align: TextAlign.left);
    canvas.drawRect(const Rect.fromLTWH(28, 93, 1024, 3), Paint()..color = gold);
    await logo(logos['away']!, const Rect.fromLTWH(143, 108, 112, 112));
    await logo(logos['home']!, const Rect.fromLTWH(825, 108, 112, 112));
    final away = painter(_display(side('away')['name']), 338, 25);
    final home = painter(_display(side('home')['name']), 338, 25);
    away.paint(canvas, const Offset(30, 226));
    home.paint(canvas, const Offset(712, 226));
    var y = 236.0 + max(away.height, home.height);
    away.dispose();
    home.dispose();
    text('${_display(side('away')['runs'])}  –  ${_display(side('home')['runs'])}', 365, 123, 350, 74);
    text('RESULTADO OFICIAL', 347, 218, 386, 22, color: gold);
    final match = painter(detail, 1024, 20);
    match.paint(canvas, Offset(28, y));
    y += match.height + 14;
    match.dispose();

    void table(List<List<String>> rows) {
      final nameColumn = rows.first.first == 'Turno' ? 1 : 0;
      final columns = rows.first.length;
      final first = columns > 13 ? 310.0 : columns > 10 ? 336.0 : columns < 5 ? 484.0 : 300.0;
      final cell = (1024 - first) / (columns - 1);
      for (final (index, row) in rows.indexed) {
        final total = index > 0 && row[nameColumn] == 'Total';
        final ink = total ? navy : Colors.white;
        final layouts = [
          for (final (column, value) in row.indexed)
            painter(value, (column == nameColumn ? first : cell) - 8, 20,
              color: ink, align: column == nameColumn ? TextAlign.left : TextAlign.center,
              singleLine: column != nameColumn && columns > 5),
        ];
        final height = max(31.0, layouts.map((layout) => layout.height).reduce(max) + 6);
        canvas.drawRect(Rect.fromLTWH(28, y, 1024, height),
          Paint()..color = total ? gold : index == 0
              ? const Color(0xff385570)
              : index.isEven ? const Color(0xff1e3045) : const Color(0xff172638));
        for (final (column, layout) in layouts.indexed) {
          final x = 32 + column * cell + (column > nameColumn ? first - cell : 0);
          layout.paint(canvas, Offset(x, y + (height - layout.height) / 2));
          layout.dispose();
        }
        y += height;
      }
    }

    for (final rows in scoreBlocks) {
      table(rows);
      y += 4;
    }
    if (page.team != null) {
      final label = painter('${page.team}${page.part > 1 ? ' · Continuación ${page.part}' : ''}',
        1024, 27, color: gold, align: TextAlign.left);
      label.paint(canvas, Offset(28, y + 8));
      y += label.height + 13;
      label.dispose();
    }
    for (final block in page.tables) {
      text(block.title, 28, y + 3, 1024, 23, color: gold, align: TextAlign.left);
      y += 34;
      table(block.rows);
      y += 6;
    }
    if (page.tables.isNotEmpty) {
      text('≥ Mínimo confirmado   ·   — Dato indeterminado', 28, y + 4, 850, 17, align: TextAlign.left);
      y += 27;
    }
    if (total > 1) {
      text('$index / $total', 942, y + 3, 110, 17, color: gold, align: TextAlign.right);
      y += 25;
    }
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(width, (y + 22).ceil());
      try {
        return await _pngBytes(image);
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
  }
}

class SwlShareBoxScoreButton extends StatefulWidget {
  const SwlShareBoxScoreButton({
    super.key,
    required this.gameId,
    this.loadScore,
    this.ownTeam,
  });
  final Future<SwlOfficialBoxScore> Function()? loadScore;
  final String? ownTeam;
  final String gameId;

  @override
  State<SwlShareBoxScoreButton> createState() => _SwlShareBoxScoreButtonState();
}

class _SwlShareBoxScoreButtonState extends State<SwlShareBoxScoreButton> {
  bool _working = false;

  Future<void> _share() async {
    setState(() => _working = true);
    try {
      final format = await showModalBottomSheet<String>(
        context: context,
        builder: (sheet) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (code, label) in [
                if (widget.ownTeam != null && widget.loadScore != null)
                  ('png-team', 'Imagen de mi equipo'),
                if (widget.loadScore != null) ('png-global', 'Imagen global'),
                ('png-score', 'Imagen del marcador'),
                if (widget.ownTeam != null && widget.loadScore != null)
                  ('pdf-team', 'PDF de mi equipo'),
                ('pdf-global', 'PDF global'),
              ])
                ListTile(
                  title: Text(label),
                  onTap: () => Navigator.pop(sheet, code),
                ),
            ],
          ),
        ),
      );
      if (format == null || !mounted) return;
      final game = widget.loadScore != null
          ? await widget.loadScore!()
          : SwlOfficialBoxScore(await swlReadSpectatorGame(widget.gameId));
      final team = format.endsWith('-team') ? widget.ownTeam : null;
      final png = format.startsWith('png');
      final pages = png
          ? await game.images(
              teamId: team,
              scoreboardOnly: format == 'png-score',
            )
          : [await game.pdf(teamId: team)];
      final cache = await getTemporaryDirectory();
      final directory = await cache.createTemp('swl-box-score-');
      final safeCode = game.code.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final files = [
        for (final (index, bytes) in pages.indexed)
          await File(
            '${directory.path}/Box-Score-$safeCode-${index + 1}.${png ? "png" : "pdf"}',
          ).writeAsBytes(bytes),
      ];
      if (!mounted) return;
      await SharePlus.instance.share(
        ShareParams(
          title: 'Box Score ${game.code}',
          files: [
            for (final file in files)
              XFile(file.path, mimeType: png ? 'image/png' : 'application/pdf'),
          ],
        ),
      );
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se pudo compartir. Verifica que el resultado esté oficializado.',
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: _working ? null : _share,
    icon: const Icon(Icons.share_outlined),
    label: Text(_working ? 'PREPARANDO…' : 'COMPARTIR BOX SCORE'),
  );
}
