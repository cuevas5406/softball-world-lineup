import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import 'swl_roster_repository.dart';

class SwlRosterExport {
  const SwlRosterExport(this.team, this.event, this.players, {this.manager = '', this.date = ''});

  final String team, event, manager, date;
  final List<SwlRosterPlayer> players;

  List<List<String>> get rows => [
    ['Roster', team],
    if (event.isNotEmpty) ['Torneo', event],
    if (date.isNotEmpty) ['Fecha', date],
    if (manager.isNotEmpty) ['Mánager', manager],
    ['Pelotero', 'Dorsal', 'Código SWL', 'Posición', 'Condición'],
    for (final player in players)
      [player.name, player.number, player.universalId, player.positionLabel,
        player.isRefuerzo ? 'Refuerzo' : 'Oficial'],
  ];

  Future<Uint8List> pdf() async {
    final logo = await rootBundle.load(
      'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png',
    );
    final doc = pw.Document(theme: pw.ThemeData.withFont(
      base: pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSans-Regular.ttf')),
      bold: pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSans-Bold.ttf')),
    ));
    final values = rows;
    final header = values.indexWhere((row) => row.length == 5);
    doc.addPage(pw.MultiPage(
      header: (_) => pw.Row(children: [
        pw.Image(pw.MemoryImage(logo.buffer.asUint8List(logo.offsetInBytes, logo.lengthInBytes)),
          width: 32, height: 32),
        pw.SizedBox(width: 10),
        pw.Expanded(child: pw.Text(event.isEmpty ? 'Roster de $team' : '$team · $event')),
      ]),
      build: (_) => [
        for (final row in values.take(header).skip(1))
          pw.Text('${row.first}: ${row.last}'),
        pw.SizedBox(height: 12),
        pw.TableHelper.fromTextArray(headers: values[header], data: values.skip(header + 1).toList()),
      ],
    ));
    return doc.save();
  }

  Uint8List xlsx() {
    const sheet = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
    const relationships = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
    const package = 'http://schemas.openxmlformats.org/package/2006';
    const escape = HtmlEscape(HtmlEscapeMode.element);
    String cell(String value) => '<c t="inlineStr"><is><t xml:space="preserve">'
        '${escape.convert(value.replaceAll(RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f]'), ''))}'
        '</t></is></c>';
    final contents = {
      '[Content_Types].xml': '<Types xmlns="$package/content-types">'
          '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
          '<Default Extension="xml" ContentType="application/xml"/>'
          '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
          '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
          '</Types>',
      '_rels/.rels': '<Relationships xmlns="$package/relationships">'
          '<Relationship Id="rId1" Type="$relationships/officeDocument" Target="xl/workbook.xml"/>'
          '</Relationships>',
      'xl/workbook.xml': '<workbook xmlns="$sheet" xmlns:r="$relationships">'
          '<sheets><sheet name="Roster" sheetId="1" r:id="rId1"/></sheets></workbook>',
      'xl/_rels/workbook.xml.rels': '<Relationships xmlns="$package/relationships">'
          '<Relationship Id="rId1" Type="$relationships/worksheet" Target="worksheets/sheet1.xml"/>'
          '</Relationships>',
      'xl/worksheets/sheet1.xml': '<worksheet xmlns="$sheet"><sheetData>'
          '${rows.map((row) => '<row>${row.map(cell).join()}</row>').join()}'
          '</sheetData></worksheet>',
    };
    final archive = Archive();
    for (final entry in contents.entries) {
      final bytes = utf8.encode(entry.value);
      archive.addFile(ArchiveFile(entry.key, bytes.length, bytes));
    }
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }
}

Future<void> swlShareRoster(BuildContext context, String team,
    List<SwlRosterPlayer> players, {required Future<bool> Function() canShare, String manager = '', String date = ''}) async {
  if (players.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No hay peloteros para exportar.')));
    return;
  }
  final selected = players.map((player) => player.playerId).toSet();
  String event = '';
  final report = await showDialog<(SwlRosterExport, bool)>(
    context: context,
    builder: (_) => StatefulBuilder(builder: (dialog, update) => AlertDialog(
      title: const Text('Seleccionar roster'),
      scrollable: true,
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(maxLength: 120, onChanged: (value) => event = value.trim(),
          decoration: const InputDecoration(labelText: 'Torneo o evento (opcional)')),
        for (final player in players)
          CheckboxListTile(
            title: Text(player.name),
            subtitle: Text(player.positionLabel),
            value: selected.contains(player.playerId),
            onChanged: (value) => update(() {
              if (value == true) {
                selected.add(player.playerId);
              } else {
                selected.remove(player.playerId);
              }
            }),
          ),
      ]),
      actions: [
        for (final (label, pdf) in [('Compartir PDF', true), ('Compartir Excel', false)])
          TextButton(onPressed: selected.isEmpty ? null : () => Navigator.pop(dialog, (
            SwlRosterExport(team, event, players.where((p) => selected.contains(p.playerId)).toList(),
              manager: manager, date: date),
            pdf,
          )), child: Text(label)),
      ],
    )),
  );
  if (report == null || !context.mounted) return;
  final (roster, pdf) = report;
  if (!await canShare() || !context.mounted) return;
  final bytes = pdf ? await roster.pdf() : roster.xlsx();
  final cache = await getTemporaryDirectory();
  final directory = await cache.createTemp('swl-roster-');
  final file = await File('${directory.path}/Roster-SWL.${pdf ? 'pdf' : 'xlsx'}').writeAsBytes(bytes);
  if (!context.mounted || !await canShare() || !context.mounted) {
    await directory.delete(recursive: true);
    return;
  }
  final origin = context.findRenderObject();
  await SharePlus.instance.share(ShareParams(
    title: 'Roster de $team',
    sharePositionOrigin: origin is RenderBox && origin.hasSize
      ? origin.localToGlobal(Offset.zero) & origin.size : null,
    files: [XFile(file.path, mimeType: pdf ? 'application/pdf'
      : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')],
  ));
}
