import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_roster_export.dart';
import 'package:softball_world_lineup/swl_roster_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const report = SwlRosterExport('Equipo & Amigos', 'Torneo', [
    SwlRosterPlayer(playerId: 'uuid-privado', universalId: 'SWL-001',
      name: '=1+1 & Peña', number: '07', position: 'C', isRefuerzo: false),
  ], manager: 'Mánager de prueba', date: 'lunes, 07/12/2026');

  test('Excel genera un libro y escribe los valores como texto deportivo', () {
    final archive = ZipDecoder().decodeBytes(report.xlsx());
    final sheet = utf8.decode(archive.findFile('xl/worksheets/sheet1.xml')!.content);
    expect(archive.findFile('xl/workbook.xml'), isNotNull);
    expect(sheet, contains('Equipo &amp; Amigos'));
    expect(sheet, contains('=1+1 &amp; Peña'));
    expect(sheet, contains('>07</t>'));
    expect(sheet, contains('SWL-001'));
    expect(sheet, contains('Mánager de prueba'));
    expect(sheet, contains('07/12/2026'));
    expect(sheet, isNot(contains('<f>')));
    expect(sheet, isNot(contains('uuid-privado')));
  });

  test('PDF genera un documento con el logo oficial empaquetado', () async {
    final pdf = await report.pdf();
    expect(ascii.decode(pdf.take(4).toList()), '%PDF');
    expect(pdf.length, greaterThan(1000));
  });
}
