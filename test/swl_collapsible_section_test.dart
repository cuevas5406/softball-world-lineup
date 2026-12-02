import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_collapsible_section.dart';

void main() {
  testWidgets('Abre y cierra el grupo sin abandonar Agenda', (tester) async {
    var opened = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      appBar: AppBar(title: const Text('Agenda')),
      body: SwlCollapsibleSection(title: 'Otros partidos registrados', children: [
        TextButton(onPressed: () => opened++, child: const Text('Abrir encuentro')),
      ]),
    )));
    final title = find.text('Otros partidos registrados');
    final action = find.text('Abrir encuentro');
    expect(action.hitTestable(), findsNothing);
    await tester.tap(title);
    await tester.pumpAndSettle();
    await tester.tap(action);
    expect(opened, 1);
    expect(find.text('Agenda'), findsOneWidget);
    await tester.tap(title);
    await tester.pumpAndSettle();
    expect(action.hitTestable(), findsNothing);
  });
}
