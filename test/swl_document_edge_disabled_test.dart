import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_document_edge.dart';
import 'package:softball_world_lineup/swl_identity_document.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  testWidgets('El modo LAB inactivo omite ambos diálogos documentales', (tester) async {
    final client = SupabaseClient('https://example.invalid', 'synthetic');
    addTearDown(client.dispose);
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (value) {
      context = value;
      return const Scaffold();
    })));

    expect(swlDocumentEdgeEnabled, isFalse);
    final personal = swlShowIdentityDocument(context, client);
    final managed = swlShowManagedIdentityDocument(context, client, 'team', 'player');
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    await personal;
    await managed;
    await expectLater(
      swlCallDocumentEdge(client, {'p_action': 'export'}),
      throwsA(isA<PostgrestException>().having(
        (error) => error.message, 'message', 'PF_DOCUMENT_STORAGE_UNAVAILABLE',
      )),
    );
  });
}
