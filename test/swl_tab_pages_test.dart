import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_tab_pages.dart';

void main() {
  test('El gesto del Fanático respeta teclado, límites y velocidad', () {
    int? adjacent(int index, double speed, {bool keyboard = false}) =>
        swlAdjacentTab(index: index, count: 5, velocity: speed,
          keyboardVisible: keyboard);
    expect(adjacent(2, -600), 3);
    expect(adjacent(2, 600), 1);
    expect(adjacent(0, 600), isNull);
    expect(adjacent(4, -600), isNull);
    expect(adjacent(2, 299), isNull);
    expect(adjacent(4, 800, keyboard: true), isNull);
    expect(adjacent(2, double.nan), isNull);
  });

  testWidgets('Las pestañas siguen el gesto y preservan su estado', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 875));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var index = 0;
    var locked = false;
    await tester.pumpWidget(MaterialApp(home: StatefulBuilder(builder: (context, update) {
      return Scaffold(
        body: SwlTabPages(
          index: index,
          count: 2,
          canSwipe: !locked,
          onChanged: (value) => update(() => index = value),
          buildPage: (_, page) => page == 0
              ? const Column(children: [TextField(key: ValueKey('draft'))])
              : const Center(child: Text('Segunda pestaña')),
        ),
        bottomNavigationBar: Row(children: [
          TextButton(onPressed: () => update(() { index = 0; locked = true; }), child: const Text('Primera protegida')),
        ]),
      );
    })));
    await tester.enterText(find.byKey(const ValueKey('draft')), 'borrador');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.flingFrom(const Offset(310, 315), const Offset(-280, 0), 1100);
    await tester.pumpAndSettle();
    expect(index, 1);
    await tester.tap(find.text('Primera protegida'));
    await tester.pumpAndSettle();
    expect(find.text('borrador'), findsOneWidget);
    await tester.flingFrom(const Offset(310, 315), const Offset(-280, 0), 1100);
    await tester.pumpAndSettle();
    expect(index, 0);
  });
}
