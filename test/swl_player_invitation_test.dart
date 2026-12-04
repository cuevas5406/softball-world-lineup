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

  testWidgets('WhatsApp permite solicitar sin enviar correo ni código SWL', (tester) async {
    final token = List.filled(64, 'a').join();
    final challenge = List.filled(64, 'b').join();
    final calls = <(String, String?)>[];
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: SwlWhatsAppInvitationDialog(recipient: true, run: (action, secret) async {
        calls.add((action, secret));
        return {'state': 'review', 'challenge': challenge};
      }),
    )));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'SWL-0033');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.widgetWithText(
      FilledButton, 'Solicitar vínculo')).onPressed, isNull);
    await tester.enterText(find.byType(TextField), token);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Solicitar vínculo'));
    await tester.pumpAndSettle();
    expect(find.text(challenge), findsOneWidget);
    expect(find.text('Ficha vinculada.'), findsNothing);
    expect(calls, [('request', token)]);
  });

  testWidgets('el emisor confirma el secreto recibido del destinatario', (tester) async {
    final challenge = List.filled(64, 'b').join();
    final calls = <(String, String?)>[];
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: SwlWhatsAppInvitationDialog(run: (action, secret) async {
        calls.add((action, secret));
        return {'state': action == 'approve' ? 'linked' : 'review'};
      }),
    )));
    await tester.pumpAndSettle();
    expect(find.text('Correo verificado'), findsNothing);
    await tester.enterText(find.byType(TextField), challenge);
    await tester.pumpAndSettle();
    final button = find.text('Confirmar identidad y vincular');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(calls, [('status', null), ('approve', challenge)]);
    expect(find.text('Ficha vinculada.'), findsOneWidget);
  });
}
