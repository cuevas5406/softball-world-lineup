import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_startup_gate.dart';

void main() {
  testWidgets('El primer fotograma no espera una inicialización bloqueada', (tester) async {
    final initialized = Completer<void>();
    await tester.pumpWidget(MaterialApp(home: SwlStartupGate(
      initialize: () => initialized.future, ready: const Text('Bienvenida'),
    )));
    await tester.pump();
    expect(find.text('Iniciando Softball World Lineup…'), findsOneWidget);
    initialized.complete();
    await tester.pumpAndSettle();
    expect(find.text('Bienvenida'), findsOneWidget);
  });

  testWidgets('Una inicialización vencida ofrece un estado visible', (tester) async {
    final initialized = Completer<void>();
    await tester.pumpWidget(MaterialApp(home: SwlStartupGate(
      initialize: () => initialized.future, ready: const Text('Bienvenida'),
      deadline: const Duration(seconds: 1),
    )));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.textContaining('No se pudo iniciar la conexión'), findsOneWidget);
    initialized.complete();
    await tester.pumpAndSettle();
    expect(find.text('Bienvenida'), findsNothing);
  });
}
