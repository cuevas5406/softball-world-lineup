import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_player_positions.dart';

void main() {
  testWidgets('Conserva posición secundaria y permite cambiarla', (tester) async {
    String? selected;
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: SwlPositionDropdown(
        label: 'Posición secundaria',
        selected: '1B',
        onChanged: (position) => selected = position,
      ),
    )));
    expect(find.text('1B'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2B').hitTestable().last);
    await tester.pumpAndSettle();
    expect(selected, '2B');
    expect(swlPositionLabel('P', selected), 'P / 2B');
    expect(swlValidatePlayerPositions('P', selected!), isNull);
    expect(swlValidatePlayerPositions('P', 'P'), isNotNull);
  });
}
