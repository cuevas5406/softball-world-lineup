import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_favorite_button.dart';

void main() {
  testWidgets('la estrella refleja altas y bajas en el mapa compartido', (tester) async {
    final favorites = <String>{};
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SwlFavoriteButton(
      selected: () => favorites.contains('player:33'),
      toggle: () async {
        if (!favorites.remove('player:33')) favorites.add('player:33');
      },
    ))));
    await tester.tap(find.byTooltip('Añadir a favoritos'));
    await tester.pumpAndSettle();
    expect(favorites, {'player:33'});
    expect(find.byTooltip('Quitar de favoritos'), findsOneWidget);
    await tester.tap(find.byTooltip('Quitar de favoritos'));
    await tester.pumpAndSettle();
    expect(favorites, isEmpty);
    expect(find.byTooltip('Añadir a favoritos'), findsOneWidget);
  });
}
