import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import 'swl_roster_repository.dart';

class SwlRosterExport {
  const SwlRosterExport(this.team, this.event, this.players, {this.manager = '', this.date = '', this.documents = const {}});

  final String team, event, manager, date;
  final List<SwlRosterPlayer> players;
  final Map<String, String> documents;

  List<List<String>> get rows => [
    ['Roster', team],
    if (event.isNotEmpty) ['Torneo', event],
    if (date.isNotEmpty) ['Fecha', date],
    if (manager.isNotEmpty) ['Mánager', manager],
    ['Pelotero', 'Dorsal', 'Código SWL', 'Posición', 'Condición',
      if (documents.isNotEmpty) 'Documento privado'],
    for (final player in players)
      [player.name, player.number, player.universalId, player.positionLabel,
        player.isRefuerzo ? 'Refuerzo' : 'Oficial',
        if (documents.isNotEmpty) documents[player.playerId] ?? '—'],
  ];

  Future<Uint8List> pdf({Uint8List? teamLogo}) async {
    final logo = await rootBundle.load(
      'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png',
    );
    final doc = pw.Document(theme: pw.ThemeData.withFont(
      base: pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSans-Regular.ttf')),
      bold: pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSans-Bold.ttf')),
    ));
    final values = rows;
    final header = values.indexWhere((row) => row.length >= 5);
    doc.addPage(pw.MultiPage(
      header: (_) => pw.Row(children: [
        pw.Image(pw.MemoryImage(logo.buffer.asUint8List(logo.offsetInBytes, logo.lengthInBytes)),
          width: 32, height: 32),
        pw.SizedBox(width: 10),
        pw.Expanded(child: pw.Text(event.isEmpty ? 'Roster de $team' : '$team · $event')),
        if (teamLogo != null) pw.Image(pw.MemoryImage(teamLogo), width: 32, height: 32),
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

  Uint8List xlsx({Uint8List? officialLogo, Uint8List? teamLogo}) {
    const sheet = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
    const relationships = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
    const package = 'http://schemas.openxmlformats.org/package/2006';
    const escape = HtmlEscape(HtmlEscapeMode.element);
    String cell(String value) => '<c t="inlineStr"><is><t xml:space="preserve">'
        '${escape.convert(value.replaceAll(RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f]'), ''))}'
        '</t></is></c>';
    final logos = [if (officialLogo != null) officialLogo, if (teamLogo != null) teamLogo];
    const draw = 'http://schemas.openxmlformats.org/drawingml/2006';
    final contents = {
      '[Content_Types].xml': '<Types xmlns="$package/content-types">'
          '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
          '<Default Extension="xml" ContentType="application/xml"/>'
          '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
          '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
          '${logos.isEmpty ? '' : '<Default Extension="png" ContentType="image/png"/>'
            '<Override PartName="/xl/drawings/drawing1.xml" ContentType="application/vnd.openxmlformats-officedocument.drawing+xml"/>'}'
          '</Types>',
      '_rels/.rels': '<Relationships xmlns="$package/relationships">'
          '<Relationship Id="rId1" Type="$relationships/officeDocument" Target="xl/workbook.xml"/>'
          '</Relationships>',
      'xl/workbook.xml': '<workbook xmlns="$sheet" xmlns:r="$relationships">'
          '<sheets><sheet name="Roster" sheetId="1" r:id="rId1"/></sheets></workbook>',
      'xl/_rels/workbook.xml.rels': '<Relationships xmlns="$package/relationships">'
          '<Relationship Id="rId1" Type="$relationships/worksheet" Target="worksheets/sheet1.xml"/>'
          '</Relationships>',
      'xl/worksheets/sheet1.xml': '<worksheet xmlns="$sheet" xmlns:r="$relationships"><sheetData>'
          '${rows.map((row) => '<row>${row.map(cell).join()}</row>').join()}'
          '</sheetData>${logos.isEmpty ? '' : '<drawing r:id="rId1"/>'}</worksheet>',
      if (logos.isNotEmpty) ...{
        'xl/worksheets/_rels/sheet1.xml.rels': '<Relationships xmlns="$package/relationships">'
            '<Relationship Id="rId1" Type="$relationships/drawing" Target="../drawings/drawing1.xml"/>'
            '</Relationships>',
        'xl/drawings/_rels/drawing1.xml.rels': '<Relationships xmlns="$package/relationships">'
            '${[for (var i = 0; i < logos.length; i++)
              '<Relationship Id="rId${i + 1}" Type="$relationships/image" Target="../media/logo${i + 1}.png"/>'].join()}'
            '</Relationships>',
        'xl/drawings/drawing1.xml': '<xdr:wsDr xmlns:xdr="$draw/spreadsheetDrawing" '
            'xmlns:a="$draw/main" xmlns:r="$relationships">'
            '${[for (var i = 0; i < logos.length; i++)
              '<xdr:oneCellAnchor><xdr:from><xdr:col>${6 + i}</xdr:col><xdr:colOff>0</xdr:colOff>'
              '<xdr:row>0</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from><xdr:ext cx="381000" cy="381000"/>'
              '<xdr:pic><xdr:nvPicPr><xdr:cNvPr id="${i + 1}" name="Logo ${i + 1}"/>'
              '<xdr:cNvPicPr/></xdr:nvPicPr><xdr:blipFill><a:blip r:embed="rId${i + 1}"/>'
              '<a:stretch><a:fillRect/></a:stretch></xdr:blipFill><xdr:spPr>'
              '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></xdr:spPr></xdr:pic>'
              '<xdr:clientData/></xdr:oneCellAnchor>'].join()}</xdr:wsDr>',
      },
    };
    final archive = Archive();
    for (final entry in contents.entries) {
      final bytes = utf8.encode(entry.value);
      archive.addFile(ArchiveFile(entry.key, bytes.length, bytes));
    }
    for (final (i, logo) in logos.indexed) {
      archive.addFile(ArchiveFile('xl/media/logo${i + 1}.png', logo.length, logo));
    }
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }
}

Future<Uint8List?> _loadRosterTeamLogo(String? url) async {
  final uri = Uri.tryParse(url ?? '');
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  try {
    final data = await NetworkAssetBundle(uri).load(uri.toString()).timeout(const Duration(seconds: 4));
    if (data.lengthInBytes > 2 * 1024 * 1024) return null;
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), targetWidth: 160,
    );
    try {
      final image = (await codec.getNextFrame()).image;
      try {
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        return png == null ? null : png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
      } finally {
        image.dispose();
      }
    } finally {
      codec.dispose();
    }
  } catch (_) {
    return null;
  }
}

Future<void> swlShareRoster(BuildContext context, String team,
    List<SwlRosterPlayer> players, {required Future<bool> Function() canShare, String manager = '', String date = '', String? teamLogoUrl,
    Future<String> Function(String playerId)? readAuthorizedDocument}) async {
  if (players.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No hay peloteros para exportar.')));
    return;
  }
  final selected = players.map((player) => player.playerId).toSet();
  String event = '';
  bool includeDocuments = false;
  final report = await showDialog<(SwlRosterExport, bool, bool)>(
    context: context,
    builder: (_) => StatefulBuilder(builder: (dialog, update) => AlertDialog(
      title: const Text('Seleccionar roster'),
      scrollable: true,
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(maxLength: 120, onChanged: (value) => event = value.trim(),
          decoration: const InputDecoration(labelText: 'Torneo o evento (opcional)')),
        if (readAuthorizedDocument != null)
          CheckboxListTile(
            value: includeDocuments,
            title: const Text('Incluir documentos privados'),
            subtitle: const Text('Solo si existe permiso vigente para todos los seleccionados. Comparte el archivo únicamente con el destinatario autorizado.'),
            onChanged: (value) => update(() => includeDocuments = value == true),
          ),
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
            pdf, includeDocuments,
          )), child: Text(label)),
      ],
    )),
  );
  if (report == null || !context.mounted) return;
  final (roster, pdf, isPrivate) = report;
  if (!await canShare() || !context.mounted) return;
  final teamLogo = await _loadRosterTeamLogo(teamLogoUrl);
  final official = pdf ? null : await rootBundle.load(
    'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png',
  );
  final documents = <String, String>{};
  if (isPrivate && readAuthorizedDocument != null) {
    for (final player in roster.players) {
      if (!context.mounted || !await canShare()) return;
      documents[player.playerId] = await readAuthorizedDocument(player.playerId);
    }
  }
  final output = isPrivate
      ? SwlRosterExport(roster.team, roster.event, roster.players, manager: roster.manager,
          date: roster.date, documents: documents)
      : roster;
  final bytes = pdf ? await output.pdf(teamLogo: teamLogo) : output.xlsx(
    officialLogo: official == null ? null : official.buffer.asUint8List(official.offsetInBytes, official.lengthInBytes),
    teamLogo: teamLogo,
  );
  if (!context.mounted || !await canShare() || !context.mounted) return;
  final mime = pdf ? 'application/pdf'
      : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
  final filename = '${isPrivate ? 'Privado-' : ''}Roster-SWL.${pdf ? 'pdf' : 'xlsx'}';
  final XFile file;
  if (isPrivate) {
    file = XFile.fromData(bytes, mimeType: mime, name: filename);
  } else {
    final cache = await getTemporaryDirectory();
    final directory = await cache.createTemp('swl-roster-');
    final saved = await File('${directory.path}/$filename').writeAsBytes(bytes);
    if (!context.mounted || !await canShare() || !context.mounted) {
      await directory.delete(recursive: true);
      return;
    }
    file = XFile(saved.path, mimeType: mime);
  }
  final origin = context.findRenderObject();
  await SharePlus.instance.share(ShareParams(
    title: 'Roster de $team',
    sharePositionOrigin: origin is RenderBox && origin.hasSize
      ? origin.localToGlobal(Offset.zero) & origin.size : null,
    files: [file],
    fileNameOverrides: [filename],
  ));
}
