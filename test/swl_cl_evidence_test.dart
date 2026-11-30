import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_cl_evidence.dart';

void main() {
  test('Pregunta solo por corredores con avance, carrera o retiro', () {
    expect(swlClAffectedSources([null, 2, 3]), isEmpty);
    expect(swlClAffectedSources([2, -3, 0]), [1, 2, 3]);
    expect(swlClAffectedSources([null, 3, null]), [2]);
  });

  test('solo sugiere out en primera sin un retiro real de corredor', () {
    expect(swlSuggestBatterOut(1, [null, null, null]), isTrue);
    expect(swlSuggestBatterOut(2, [null, null, null]), isFalse);
    expect(swlSuggestBatterOut(1, [-2, null, null]), isFalse);
  });

  testWidgets('Captura opcional empieza plegada y admite sin determinar', (
    tester,
  ) async {
    final values = <String, String>{};
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SwlClEvidenceFields(
          sources: const [2],
          values: values,
          onChanged: (source, value) {
            if (value != null) values[source] = value;
          },
        ),
      ),
    ));
    expect(find.text('Bateador'), findsNothing);
    await tester.tap(find.text('Sin el error · opcional'));
    await tester.pumpAndSettle();
    expect(find.text('Bateador'), findsOneWidget);
    expect(find.text('Corredor en segunda'), findsOneWidget);
    expect(find.text('Corredor en primera'), findsNothing);
    expect(find.text('No se puede determinar'), findsNWidgets(2));
    expect(values, isEmpty);
  });
}
