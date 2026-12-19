import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_fielding_capture.dart';

void main() {
  testWidgets('104 exige error individual y no admite asistencia sin out', (tester) async {
    List<Map<String, dynamic>>? result;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () async => result = await swlChooseFieldingCredits(
          context, outs: 0, canChargeError: true, requireSelectedError: true,
          allowAssistWithoutOut: false,
          fielders: const [(id: 'rf', name: 'Derecho', position: 'RF', jersey: '9')],
        ),
        child: const Text('Mixta'),
      ),
    ))));
    await tester.tap(find.text('Mixta'));
    await tester.pumpAndSettle();
    expect(find.text('Asistencia'), findsNothing);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Solo jugada')).onPressed, isNull);
    await tester.ensureVisible(find.byKey(const ValueKey('diamond-rf')));
    await tester.tap(find.byKey(const ValueKey('diamond-rf')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar créditos'));
    await tester.pumpAndSettle();
    expect(result, [{'player_id':'rf','position':'RF','putouts':0,'assist':false,'errors':1}]);
  });

  testWidgets('La asistencia por error sin out corresponde a otro defensor', (tester) async {
    List<Map<String, dynamic>>? result;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () async => result = await swlChooseFieldingCredits(
          context, outs: 0, canChargeError: false, errorFielderId: 'first',
          fielders: const [
            (id: 'first', name: 'Primera', position: '1B', jersey: '3'),
            (id: 'sf', name: 'Jardinero corto', position: 'SF', jersey: '7'),
          ],
        ),
        child: const Text('Asistencia por error'),
      ),
    ))));
    await tester.tap(find.text('Asistencia por error'));
    await tester.pumpAndSettle();
    expect(find.text('Registrar solo el error'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('diamond-first')));
    await tester.tap(find.byKey(const ValueKey('diamond-first')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Registrar créditos')).onPressed, isNull);
    await tester.tap(find.byTooltip('Deshacer última selección'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('diamond-sf')));
    await tester.tap(find.byKey(const ValueKey('diamond-sf')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar créditos'));
    await tester.pumpAndSettle();
    expect(result, [
      {'player_id': 'sf', 'position': 'SF', 'putouts': 0, 'assist': true, 'errors': 0},
    ]);
  });

  for (final (sequence, firstPosition, lastPosition) in [
    ('6-3', 'SS', '1B'),
    ('2-3', 'C', '1B'),
    ('2-4', 'C', '2B'),
    ('7-2', 'LF', 'C'),
    ('3', '', '1B'),
  ]) {
    testWidgets('Vía $sequence confirma el último defensor como PO', (tester) async {
      final fielders = [
        if (firstPosition.isNotEmpty)
          (id: 'start', name: 'Inicio', position: firstPosition, jersey: '10'),
        (id: 'finish', name: 'Final', position: lastPosition, jersey: '20'),
      ];
      List<Map<String, dynamic>>? result;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
        builder: (context) => TextButton(
          onPressed: () async => result = await swlChooseFieldingCredits(
            context, fielders: fielders, outs: 1, canChargeError: false,
          ),
          child: const Text('Jugada'),
        ),
      ))));
      await tester.tap(find.text('Jugada'));
      await tester.pumpAndSettle();
      if (firstPosition.isNotEmpty) {
        await tester.ensureVisible(find.byKey(const ValueKey('diamond-start')));
        await tester.tap(find.byKey(const ValueKey('diamond-start')));
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(find.byKey(const ValueKey('diamond-finish')));
      await tester.tap(find.byKey(const ValueKey('diamond-finish')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Registrar créditos'));
      await tester.pumpAndSettle();
      expect(result, [
        if (firstPosition.isNotEmpty)
          {'player_id': 'start', 'position': firstPosition, 'putouts': 0, 'assist': true, 'errors': 0},
        {'player_id': 'finish', 'position': lastPosition, 'putouts': 1, 'assist': false, 'errors': 0},
      ]);
    });
  }

  testWidgets('Doble play vía 6-4-3 solo tres toques y dos PO', (tester) async {
    List<Map<String, dynamic>>? result;
    List<String>? route;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () async => result = await swlChooseFieldingCredits(
          context, outs: 2, canChargeError: false, forceDoublePlayFromFirst: true,
          onRoute: (value) => route = value,
          fielders: const [
            (id: 'ss', name: 'Campo corto', position: 'SS', jersey: '6'),
            (id: 'second', name: 'Segunda', position: '2B', jersey: '4'),
            (id: 'first', name: 'Primera', position: '1B', jersey: '3'),
          ],
        ),
        child: const Text('Jugada'),
      ),
    ))));
    await tester.tap(find.text('Jugada'));
    await tester.pumpAndSettle();
    for (final id in ['ss', 'second']) {
      await tester.ensureVisible(find.byKey(ValueKey('diamond-$id')));
      await tester.tap(find.byKey(ValueKey('diamond-$id')));
      await tester.pumpAndSettle();
    }
    final first = find.byKey(const ValueKey('diamond-first'));
    await tester.ensureVisible(first);
    await tester.tap(first);
    await tester.pumpAndSettle();
    expect(find.text('Outs acreditados: 2/2'), findsOneWidget);
    expect(find.text('Marcar el primer out aquí'), findsNothing);
    await tester.tap(find.text('Registrar créditos'));
    await tester.pumpAndSettle();
    expect(route, ['SS', '2B', '1B']);
    expect(result, [
      {'player_id': 'ss', 'position': 'SS', 'putouts': 0, 'assist': true, 'errors': 0},
      {'player_id': 'second', 'position': '2B', 'putouts': 1, 'assist': true, 'errors': 0},
      {'player_id': 'first', 'position': '1B', 'putouts': 1, 'assist': false, 'errors': 0},
    ]);
  });

  testWidgets('El doble play conserva dos PO y la asistencia del SF', (tester) async {
    List<Map<String, dynamic>>? result;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () async => result = await swlChooseFieldingCredits(
          context,
          fielders: const [
            (id: 'sf', name: 'Jardinero corto', position: 'SF', jersey: '7'),
            (id: 'first', name: 'Primera', position: '1B', jersey: '3'),
            (id: 'second', name: 'Segunda', position: '2B', jersey: '4'),
          ],
          outs: 2,
          canChargeError: false,
        ),
        child: const Text('Doble play'),
      ),
    ))));
    await tester.tap(find.text('Doble play'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Out (PO)'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('diamond-second')));
    await tester.tap(find.byKey(const ValueKey('diamond-second')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar con créditos parciales'));
    await tester.pumpAndSettle();
    expect(result, isNull);
    await tester.tap(find.text('Completar créditos'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('diamond-first')));
    await tester.tap(find.byKey(const ValueKey('diamond-first')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Asistencia'));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('diamond-sf')));
    await tester.tap(find.byKey(const ValueKey('diamond-sf')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar créditos'));
    await tester.pumpAndSettle();
    expect(result, [
      {'player_id': 'sf', 'position': 'SF', 'putouts': 0, 'assist': true, 'errors': 0},
      {'player_id': 'first', 'position': '1B', 'putouts': 1, 'assist': false, 'errors': 0},
      {'player_id': 'second', 'position': '2B', 'putouts': 1, 'assist': false, 'errors': 0},
    ]);
  });

  testWidgets('Confirma el defensor elegido o permite anotar solo la jugada', (tester) async {
    List<Map<String, dynamic>>? result;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () async => result = await swlChooseFieldingCredits(
          context,
          fielders: const [(id: 'fielder', name: 'Defensor', position: 'SS', jersey: '24')],
          outs: 0,
          canChargeError: true,
        ),
        child: const Text('Error defensivo'),
      ),
    ))));
    await tester.tap(find.text('Error defensivo'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('diamond-fielder')));
    await tester.tap(find.byKey(const ValueKey('diamond-fielder')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar créditos'));
    await tester.pumpAndSettle();
    expect(result, [
      {'player_id': 'fielder', 'position': 'SS', 'putouts': 0, 'assist': false, 'errors': 1},
    ]);

    await tester.tap(find.text('Error defensivo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Solo jugada'));
    await tester.pumpAndSettle();
    expect(result, isEmpty);
  });

  testWidgets('Una ruta ambigua de dos outs no inventa créditos', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => swlChooseFieldingCredits(
          context, outs: 2, canChargeError: false, forceDoublePlayFromFirst: true,
          fielders: const [
            (id: 'lf', name: 'Izquierdo', position: 'LF', jersey: '7'),
            (id: 'c', name: 'Receptor', position: 'C', jersey: '2'),
            (id: 'first', name: 'Primera', position: '1B', jersey: '3'),
          ],
        ),
        child: const Text('Jugada ambigua'),
      ),
    ))));
    await tester.tap(find.text('Jugada ambigua'));
    await tester.pumpAndSettle();
    for (final id in ['lf', 'c', 'first']) {
      final fielder = find.byKey(ValueKey('diamond-$id'));
      await tester.ensureVisible(fielder);
      await tester.tap(fielder);
      await tester.pumpAndSettle();
    }
    expect(find.text('Outs acreditados: 0/2'), findsOneWidget);
    expect(find.text('Marcar el primer out aquí'), findsOneWidget);
    expect(find.text('Continuar con créditos parciales'), findsOneWidget);
  });


  // These cases share the same contract: only the trajectory is tapped.
  for (final route in <List<String>>[
    ['1B', '2B', '1B'], ['1B', 'SS', '1B'],
    ['1B', 'SS', 'P'], ['1B', '2B', 'P'],
    ['P', 'SS', '1B'], ['3B', '2B', '1B'],
    ['2B', 'SS', '1B'], ['C', 'SS', '1B'],
  ]) {
    testWidgets('Doble matanza convencional con recorrido ${route.join("-")}', (tester) async {
      List<Map<String, dynamic>>? result;
      List<String>? recordedRoute;
      final positions = route.toSet().toList();
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
        builder: (context) => TextButton(
          onPressed: () async => result = await swlChooseFieldingCredits(
            context, outs: 2, canChargeError: false, forceDoublePlayFromFirst: true,
            onRoute: (value) => recordedRoute = value,
            fielders: [
              for (final position in positions)
                (id: position, name: position, position: position, jersey: '99'),
            ],
          ),
          child: const Text('Jugada'),
        ),
      ))));
      await tester.tap(find.text('Jugada'));
      await tester.pumpAndSettle();
      for (final position in route) {
        final fielder = find.byKey(ValueKey('diamond-$position'));
        await tester.ensureVisible(fielder);
        await tester.tap(fielder);
        await tester.pumpAndSettle();
      }
      expect(find.text('Outs acreditados: 2/2'), findsOneWidget);
      expect(find.text('Marcar el primer out aquí'), findsNothing);
      await tester.tap(find.text('Registrar créditos'));
      await tester.pumpAndSettle();
      expect(recordedRoute, route);
      expect(result, [
        for (final position in positions)
          {'player_id': position, 'position': position,
           'putouts': (position == route[1] ? 1 : 0) + (position == route[2] ? 1 : 0),
           'assist': position == route[0] || position == route[1], 'errors': 0},
      ]);
    });
  }

  for (final route in [
    ['1B', 'SS', '1B', 'SS', '1B'],
    ['1B', 'SS', '1B', 'SS', '1B', 'SS', '1B', 'SS', '1B', 'SS', '1B'],
  ]) {
    testWidgets('Corredor atrapado entre bases: ${route.length} toques y asistencias únicas', (tester) async {
      List<Map<String, dynamic>>? result;
      List<String>? recordedRoute;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
        builder: (context) => TextButton(
          onPressed: () async => result = await swlChooseFieldingCredits(
            context, outs: 1, canChargeError: false, onRoute: (value) => recordedRoute = value,
            fielders: const [
              (id: '1B', name: 'Primera', position: '1B', jersey: '3'),
              (id: 'SS', name: 'Campo corto', position: 'SS', jersey: '6'),
            ],
          ),
          child: const Text('Jugada'),
        ),
      ))));
      await tester.tap(find.text('Jugada'));
      await tester.pumpAndSettle();
      for (final position in route) {
        final fielder = find.byKey(ValueKey('diamond-$position'));
        await tester.ensureVisible(fielder);
        await tester.tap(fielder);
        await tester.pumpAndSettle();
      }
      expect(find.text('Outs acreditados: 1/1'), findsOneWidget);
      if (route.length > 10) {
        expect(find.textContaining('límite de 10 toques'), findsOneWidget);
      }
      final register = find.text('Registrar créditos');
      await tester.ensureVisible(register);
      await tester.tap(register);
      await tester.pumpAndSettle();
      expect(recordedRoute, route.length <= 10 ? route : null);
      expect(result, [
        {'player_id': '1B', 'position': '1B', 'putouts': 1, 'assist': true, 'errors': 0},
        {'player_id': 'SS', 'position': 'SS', 'putouts': 0, 'assist': true, 'errors': 0},
      ]);
    });
  }

  testWidgets('Tres outs: marca los dos intermedios sin inventar su posición', (tester) async {
    List<Map<String, dynamic>>? result;
    List<String>? route;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () async => result = await swlChooseFieldingCredits(
          context, outs: 3, canChargeError: false, onRoute: (value) => route = value,
          fielders: const [
            (id: '3B', name: 'Tercera', position: '3B', jersey: '5'),
            (id: '2B', name: 'Segunda', position: '2B', jersey: '4'),
            (id: '1B', name: 'Primera', position: '1B', jersey: '3'),
          ],
        ),
        child: const Text('Jugada'),
      ),
    ))));
    await tester.tap(find.text('Jugada'));
    await tester.pumpAndSettle();
    for (final (position, mark) in [
      ('3B', 'Marcar el primer out aquí'),
      ('2B', 'Marcar el siguiente out aquí'),
      ('1B', ''),
    ]) {
      final fielder = find.byKey(ValueKey('diamond-$position'));
      await tester.ensureVisible(fielder);
      await tester.tap(fielder);
      await tester.pumpAndSettle();
      if (mark.isNotEmpty) {
        final marker = find.text(mark);
        await tester.ensureVisible(marker);
        await tester.tap(marker);
        await tester.pumpAndSettle();
      }
    }
    expect(find.text('Outs acreditados: 3/3'), findsOneWidget);
    final register = find.text('Registrar créditos');
    await tester.ensureVisible(register);
    await tester.tap(register);
    await tester.pumpAndSettle();
    expect(route, ['3B', '2B', '1B']);
    expect(result, [
      {'player_id': '3B', 'position': '3B', 'putouts': 1, 'assist': true, 'errors': 0},
      {'player_id': '2B', 'position': '2B', 'putouts': 1, 'assist': true, 'errors': 0},
      {'player_id': '1B', 'position': '1B', 'putouts': 1, 'assist': false, 'errors': 0},
    ]);
  });

  testWidgets('Doble play sin asistencia: mismo defensor acredita dos PO en modo explícito', (tester) async {
    List<Map<String, dynamic>>? result;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () async => result = await swlChooseFieldingCredits(
          context, outs: 2, canChargeError: false,
          fielders: const [(id: '1B', name: 'Primera', position: '1B', jersey: '3')],
        ),
        child: const Text('Jugada'),
      ),
    ))));
    await tester.tap(find.text('Jugada'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Out (PO)'));
    await tester.pumpAndSettle();
    final fielder = find.byKey(const ValueKey('diamond-1B'));
    await tester.ensureVisible(fielder);
    await tester.tap(fielder);
    await tester.pumpAndSettle();
    await tester.tap(fielder);
    await tester.pumpAndSettle();
    expect(find.text('Outs acreditados: 2/2'), findsOneWidget);
    await tester.tap(find.text('Registrar créditos'));
    await tester.pumpAndSettle();
    expect(result, [
      {'player_id': '1B', 'position': '1B', 'putouts': 2, 'assist': false, 'errors': 0},
    ]);
  });


  for (final route in <List<String>>[
    ['CF', '1B'], ['LF', '2B'], ['RF', '3B'],
    ['CF', 'SS', 'C'], ['SS', '2B', '1B'], ['1B', 'SS', '1B'],
  ]) {
    testWidgets('Fly atrapado y tiro: ${route.join("-")}', (tester) async {
      List<Map<String, dynamic>>? result;
      List<String>? recordedRoute;
      final positions = route.toSet().toList();
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
        builder: (context) => TextButton(
          onPressed: () async => result = await swlChooseFieldingCredits(
            context, outs: 2, canChargeError: false, forceDoublePlayFromFirst: true,
            allowFlyDoublePlay: true, onRoute: (value) => recordedRoute = value,
            fielders: [
              for (final position in positions)
                (id: position, name: position, position: position, jersey: '99'),
            ],
          ),
          child: const Text('Jugada'),
        ),
      ))));
      await tester.tap(find.text('Jugada'));
      await tester.pumpAndSettle();
      final fly = find.text('Fly atrapado + tiro');
      await tester.ensureVisible(fly);
      await tester.tap(fly);
      await tester.pumpAndSettle();
      for (final (index, position) in route.indexed) {
        final fielder = find.byKey(ValueKey('diamond-$position'));
        await tester.ensureVisible(fielder);
        await tester.tap(fielder);
        await tester.pumpAndSettle();
        if (index == 0) {
          expect(find.text('Outs acreditados: 1/2'), findsOneWidget);
        }
      }
      expect(find.text('Outs acreditados: 2/2'), findsOneWidget);
      expect(find.text('Marcar el primer out aquí'), findsNothing);
      final register = find.text('Registrar créditos');
      await tester.ensureVisible(register);
      await tester.tap(register);
      await tester.pumpAndSettle();
      expect(recordedRoute, route);
      expect(result, [
        for (final position in positions)
          {'player_id': position, 'position': position,
           'putouts': (position == route.first ? 1 : 0) + (position == route.last ? 1 : 0),
           'assist': route.take(route.length - 1).contains(position), 'errors': 0},
      ]);
    });
  }

  testWidgets('El fly y tiro no se supone sin la elección del anotador', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => swlChooseFieldingCredits(
          context, outs: 2, canChargeError: false, allowFlyDoublePlay: true,
          forceDoublePlayFromFirst: true,
          fielders: const [
            (id: 'CF', name: 'Central', position: 'CF', jersey: '8'),
            (id: '1B', name: 'Primera', position: '1B', jersey: '3'),
          ],
        ),
        child: const Text('Jugada'),
      ),
    ))));
    await tester.tap(find.text('Jugada'));
    await tester.pumpAndSettle();
    for (final position in ['CF','1B']) {
      final fielder = find.byKey(ValueKey('diamond-$position'));
      await tester.ensureVisible(fielder);
      await tester.tap(fielder);
      await tester.pumpAndSettle();
    }
    expect(find.text('Outs acreditados: 0/2'), findsOneWidget);
    final fly = find.text('Fly atrapado + tiro');
    await tester.ensureVisible(fly);
    await tester.tap(fly);
    await tester.pumpAndSettle();
    expect(find.text('Outs acreditados: 2/2'), findsOneWidget);
    await tester.ensureVisible(fly);
    await tester.tap(fly);
    await tester.pumpAndSettle();
    expect(find.text('Outs acreditados: 0/2'), findsOneWidget);
  });

  for (final size in [const Size(320, 640), const Size(412, 915), const Size(800, 1280)]) {
    testWidgets('Diamante centrado sin recortes: $size', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const positions = ['P', 'C', '1B', '2B', 'SS', '3B', 'LF', 'CF', 'RF', 'SF'];
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
        builder: (context) => TextButton(
          onPressed: () => swlChooseFieldingCredits(
            context, outs: 2, canChargeError: false, forceDoublePlayFromFirst: true,
            fielders: [
              for (final position in positions)
                (id: position, name: 'Jugador de $position', position: position, jersey: '99'),
            ],
          ),
          child: const Text('Terreno'),
        ),
      ))));
      await tester.tap(find.text('Terreno'));
      await tester.pumpAndSettle();
      final field = tester.getRect(find.byKey(const ValueKey('fielding-diamond')));
      expect(field.center.dx, closeTo(size.width / 2, 1));
      final cards = [
        for (final position in positions)
          tester.getRect(find.byKey(ValueKey('diamond-$position'))),
      ];
      for (final card in cards) {
        expect(card.left, greaterThanOrEqualTo(field.left));
        expect(card.right, lessThanOrEqualTo(field.right));
        expect(card.top, greaterThanOrEqualTo(field.top));
        expect(card.bottom, lessThanOrEqualTo(field.bottom));
      }
      for (var i = 0; i < cards.length; i++) {
        for (var j = i + 1; j < cards.length; j++) {
          expect(cards[i].overlaps(cards[j]), isFalse, reason: '${positions[i]} / ${positions[j]}');
        }
      }
      expect(tester.takeException(), isNull);
    });
  }
}
