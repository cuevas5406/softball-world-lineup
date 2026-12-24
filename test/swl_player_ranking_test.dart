import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/swl_player_ranking.dart';

void main() {
  test('Formats batting averages with three decimal places', () {
    expect(formatSwlBattingAverage(2 / 3), '.667');
    expect(formatSwlBattingAverage(1), '1.000');
    expect(formatSwlBattingAverage(0), '.000');
    expect(formatSwlBattingAverage(null), '—');
  });

  testWidgets('Loads official leaders only when expanded', (tester) async {
    var requests = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SwlPlayerRanking(load: () async {
          requests++;
          return [(place: 1, name: 'Pelotero de prueba', hits: 12, homeRuns: 3, rbi: null, average: null, playerId: null, photoUrl: null)];
        }),
      ),
    ));

    expect(requests, 0);
    expect(find.text('Pelotero de prueba'), findsNothing);

    await tester.tap(find.text('Ranking de peloteros'));
    await tester.pumpAndSettle();

    expect(requests, 1);
    expect(find.text('Pelotero de prueba'), findsOneWidget);
    expect(find.text('12 H'), findsOneWidget);
    expect(find.text('3 HR'), findsOneWidget);

    await tester.tap(find.text('Ver ranking nacional'));
    await tester.pumpAndSettle();
    expect(find.text('Ranking nacional'), findsOneWidget);
    expect(find.text('🥇'), findsOneWidget);
    expect(find.text('Pelotero de prueba'), findsOneWidget);
    expect(requests, 1);
    expect(find.text('Promedio (AVE)'), const bool.fromEnvironment('SWL_RANKING_AVE_ENABLED') ? findsOneWidget : findsNothing);
    expect(find.text('Impulsadas'), const bool.fromEnvironment('SWL_RANKING_CI_ENABLED') ? findsOneWidget : findsNothing);
  });
}
