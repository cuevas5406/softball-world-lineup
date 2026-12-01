import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_player_invitation.dart';

void main() {
  testWidgets('emite, muestra opción de compartir, renueva y revoca',
      (tester) async {
    final calls = <(String, String?)>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SwlPlayerInvitationDialog(
          playerName: 'Jugador',
          playerCode: 'SWL-0019',
          run: (action, email) async {
            calls.add((action, email));
            if (action == 'issue') return {'state': 'pending', 'token': 'test'};
            return {'state': 'unlinked'};
          },
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Sin vincular'), findsOneWidget);
    await tester.enterText(find.byType(TextField), ' jugador@example.org ');
    await tester.ensureVisible(find.text('Emitir invitación'));
    await tester.tap(find.text('Emitir invitación'));
    await tester.pumpAndSettle();
    expect(find.text('Compartir por WhatsApp'), findsOneWidget);
    await tester.ensureVisible(find.text('Renovar invitación'));
    await tester.tap(find.text('Renovar invitación'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Revocar invitación'));
    await tester.tap(find.text('Revocar invitación'));
    await tester.pumpAndSettle();
    expect(find.text('Sin vincular'), findsOneWidget);
    expect(find.text('Compartir por WhatsApp'), findsNothing);
    expect(calls, [
      ('status', null), ('issue', 'jugador@example.org'),
      ('issue', 'jugador@example.org'), ('revoke', null),
    ]);
  });

  testWidgets('oculta acciones cuando la ficha ya está vinculada', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SwlPlayerInvitationDialog(
          playerName: 'Jugador',
          playerCode: 'SWL-0019',
          run: (_, _) async => {'state': 'linked'},
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Vinculado'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Revocar invitación'), findsNothing);
  });
}
