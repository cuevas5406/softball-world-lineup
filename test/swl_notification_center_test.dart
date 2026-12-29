import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_notification_center.dart';

void main() {
  testWidgets(
    'Conserva avisos sin leer, oculta los leídos y permite cambiar preferencias',
    (tester) async {
      final delayed = Completer<Map<String, dynamic>>();
      final actions = <String>[];
      var read = false;
      var teams = true;
      var soundSettingsOpened = false;
      Map<String, dynamic> snapshot() => {
        'unread': read ? 0 : 1,
        'preferences': {
          'reminders': true,
          'teams': teams,
          'players': true,
          'games': true,
          'push': false,
        },
        'items': [
          {
            'id': 'notice',
            'title': 'Resultado oficial disponible',
            'body': 'Consulta el marcador.',
            'created_at': '2026-12-04T20:00:00Z',
            'read_at': read ? '2026-12-04T20:01:00Z' : null,
          },
        ],
      };
      await tester.pumpWidget(
        MaterialApp(
          home: SwlNotificationCenter(
            onOpen: (_) {},
            openSoundSettings: () async { soundSettingsOpened = true; return true; },
            call: (action, data) async {
              actions.add(action);
              if (actions.length == 2 && action == 'read')
                return delayed.future;
              if (action == 'mark') read = true;
              if (action == 'preferences') teams = data['teams'] as bool;
              return snapshot();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Resultado oficial disponible'), findsOneWidget);
      expect(find.text('1 aviso nuevo'), findsOneWidget);
      expect(find.byType(SwitchListTile), findsNothing);
      await tester.tap(find.byTooltip('Actualizar'));
      await tester.pump();
      expect(find.text('Resultado oficial disponible'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      delayed.complete(snapshot());
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Marcar como leída'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Marcar como leída'), findsNothing);
      expect(find.text('1 aviso nuevo'), findsNothing);
      expect(find.text('Resultado oficial disponible'), findsNothing);
      expect(find.text('Aún no tienes notificaciones.'), findsOneWidget);
      await tester.tap(find.byTooltip('Preferencias'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(SwitchListTile, 'Equipos favoritos'),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<SwitchListTile>(
              find.widgetWithText(SwitchListTile, 'Equipos favoritos'),
            )
            .value,
        false,
      );
      await tester.tap(find.text('Sonido y vibración'));
      await tester.pumpAndSettle();
      expect(soundSettingsOpened, isTrue);
      expect(actions, ['read', 'read', 'mark', 'preferences']);
    },
  );
  testWidgets('Abrir consume un aviso y leer todos limpia sin borrar auditoría',
    (tester) async {
      final read = <String>{};
      final opened = <String>[];
      Map<String, dynamic> state() => {
        'unread': 2-read.length,
        'next':'old-read-page',
        'items': [
          for (final id in ['a','b']) {
            'id':id, 'title':'Aviso $id', 'read_at':read.contains(id)?'2026-12-29T20:00:00Z':null,
          },
        ],
      };
      await tester.pumpWidget(MaterialApp(home: SwlNotificationCenter(
        onOpen: (row) => opened.add(row['id'] as String),
        call: (action, data) async {
          if (action == 'mark') read.add(data['id'] as String);
          if (action == 'read_all') read.addAll(['a','b']);
          return state();
        },
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aviso a'));
      await tester.pumpAndSettle();
      expect(opened,['a']);
      expect(find.text('Aviso a'),findsNothing);
      expect(find.text('Aviso b'),findsOneWidget);
      await tester.tap(find.byTooltip('Marcar todas como leídas'));
      await tester.pumpAndSettle();
      expect(find.text('Aviso b'),findsNothing);
      expect(find.text('Ver anteriores'),findsNothing);
      expect(find.text('Aún no tienes notificaciones.'),findsOneWidget);
    });
}
