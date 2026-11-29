import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_match_preparation.dart';

const game = <String, dynamic>{
  'home_team_id': 'home',
  'away_team_id': 'away',
  'game_pin': 'SWL-012345',
  'status': 'SCHEDULED',
  'swl_knockout_mode': 'AUTO',
};

void main() {
  test('ambos mánagers reciben el mismo PIN y solo el local programa knockout', () {
    expect(swlPreparationDetails(game, 'home'), swlPreparationDetails(game, 'away'));
    expect(swlPreparationDetails(game, 'away')?.pin, 'SWL-012345');
    expect(swlPreparationDetails(game, null), isNull);
    expect(swlPreparationDetails(game, 'other'), isNull);
    expect(swlCanChangeKnockout(game, 'home'), isTrue);
    expect(swlCanChangeKnockout(game, 'away'), isFalse);
    expect(swlCanChangeKnockout({...game, 'status': 'IN_PROGRESS'}, 'home'), isFalse);
    expect(swlCanChangeKnockout({...game, 'swl_knockout_mode': null}, 'home'), isFalse);
  });

  testWidgets('el visitante refleja las tres modalidades sin ofrecer edición', (tester) async {
    final official = ValueNotifier<SwlPreparationDetails?>(
      swlPreparationDetails(game, 'away'),
    );
    addTearDown(official.dispose);
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: ValueListenableBuilder<SwlPreparationDetails?>(
        valueListenable: official,
        builder: (_, details, _) => SwlMatchPreparation(details: details!),
      ),
    )));
    for (final mode in swlKnockoutLabels.keys) {
      official.value = swlPreparationDetails({...game, 'swl_knockout_mode': mode}, 'away');
      await tester.pump();
      expect(find.text(swlKnockoutLabels[mode]!), findsOneWidget);
      expect(find.byType(DropdownButton<String>), findsNothing);
      expect(find.text('PIN · SWL-012345'), findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('copia el PIN exacto y abre el borrador en WhatsApp', (tester) async {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const launcher = MethodChannel('plugins.flutter.io/url_launcher');
    String? copied;
    Uri? launched;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = call.arguments['text'] as String;
      return null;
    });
    messenger.setMockMethodCallHandler(launcher, (call) async {
      if (call.method == 'launch') launched = Uri.parse(call.arguments['url'] as String);
      return true;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      messenger.setMockMethodCallHandler(launcher, null);
    });

    String? selected;
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: SwlMatchPreparation(
        details: swlPreparationDetails(game, 'home')!,
        onKnockoutChanged: (value) => selected = value,
      ),
    )));
    await tester.tap(find.byTooltip('Copiar PIN'));
    await tester.pumpAndSettle();
    expect(copied, 'SWL-012345');
    expect(find.text('PIN copiado.'), findsOneWidget);
    await tester.tap(find.byTooltip('Compartir PIN por WhatsApp'));
    await tester.pumpAndSettle();
    expect(launched, swlMatchPinWhatsApp('SWL-012345'));
    expect(launched!.queryParameters['text'], 'Softball World Lineup · PIN del partido: SWL-012345');
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Consultar a ambos mánagers').last);
    await tester.pumpAndSettle();
    expect(selected, 'CONSULT');
    expect(find.text('Knockout automático'), findsOneWidget);
  });
}
