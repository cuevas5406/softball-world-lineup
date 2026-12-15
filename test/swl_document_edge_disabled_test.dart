import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_document_edge.dart';
import 'package:softball_world_lineup/swl_identity_document.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _NoNetworkClient implements SupabaseClient {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('El modo documental inactivo no debe usar Supabase.');
}

void main() {
  testWidgets('El modo LAB inactivo omite ambos diálogos documentales', (tester) async {
    final client = _NoNetworkClient();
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
  });

  test('El modo LAB inactivo rechaza la exportación antes de usar Edge', () async {
    await expectLater(
      swlCallDocumentEdge(_NoNetworkClient(), {'p_action': 'export'}),
      throwsA(isA<PostgrestException>().having(
        (error) => error.message, 'message', 'PF_DOCUMENT_STORAGE_UNAVAILABLE',
      )),
    );
  });
}
