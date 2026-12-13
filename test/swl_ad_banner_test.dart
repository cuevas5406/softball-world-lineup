import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_ad_banner.dart';

void main() {
  final start = DateTime.utc(2026, 12);
  final end = DateTime.utc(2027);
  final image = Uri.parse('https://example.invalid/banner.png');
  final link = Uri.parse('https://wa.me/18095550100');

  test('Las campañas propias coinciden con la vista previa web', () {
    expect(swlSponsorBannerSize(360), (width: 344.0, height: 60.0));
    expect(swlSponsorBannerSize(800), (width: 784.0, height: 84.0));
    expect(swlSponsorBannerSize(844), (width: 828.0, height: 84.0));
  });

  test('Acepta WhatsApp y teléfono sin página web', () {
    expect(SwlSponsor.contactDestination({'whatsapp': '+1 (809) 555-0100'}), link);
    expect(SwlSponsor.contactDestination({'phone': '+1 809 555-0100'}),
        Uri.parse('tel:+18095550100'));
    expect(SwlSponsor.contactDestination({'website': 'http://example.invalid', 'phone': '911'}), isNull);
  });

  test('Filtra vigencia, activación, HTTPS y equipo representado', () {
    final scoped = SwlSponsor(name: 'Equipo', image: image, destination: link,
      starts: start, ends: end, scope: 'team', target: 'away');
    expect(scoped.isAvailable(start, {'team': {'home', 'away'}}), isTrue);
    expect(scoped.isAvailable(start, {'team': {'home'}}), isFalse);
    expect(scoped.isAvailable(end, {'team': {'away'}}), isFalse);
    expect(SwlSponsor(name: 'Inactivo', image: image, destination: link,
      starts: start, ends: end, enabled: false).isAvailable(start, {}), isFalse);
    expect(SwlSponsor(name: 'HTTP', image: image, destination: Uri.parse('http://example.invalid'),
      starts: start, ends: end).isAvailable(start, {}), isFalse);
  });

  testWidgets('Selecciona un solo contenido y evita cargar anuncios al anotar', (tester) async {
    var networkCalls = 0;
    Widget banner(bool readOnly, double width, {List<SwlSponsor> sponsors = const []}) =>
      MaterialApp(home: Scaffold(body: Align(
        alignment: Alignment.topCenter,
        child: SizedBox(width: width, child: SwlAdBanner(readOnly: readOnly,
          now: start, sponsors: sponsors, networkBanner: (_) {
            networkCalls++;
            return const SizedBox(width: 320, height: 50, child: Text('AdMob simulado'));
          })),
      )));
    await tester.pumpWidget(banner(false, 320));
    expect(networkCalls, 0);
    expect(find.text('Publicidad'), findsOneWidget);
    expect(find.text('Softball World Lineup'), findsOneWidget);
    await tester.pumpWidget(banner(true, 300));
    expect(networkCalls, 0);
    expect(find.text('Softball World Lineup'), findsOneWidget);
    final sponsor = SwlSponsor(name: 'Patrocinador', image: image, destination: link,
      starts: start, ends: end);
    await tester.pumpWidget(banner(true, 320, sponsors: [sponsor]));
    expect(networkCalls, 0);
    expect(find.byType(Image), findsOneWidget);
    await tester.pumpWidget(banner(true, 320));
    expect(find.text('AdMob simulado'), findsOneWidget);
    expect(find.text('Softball World Lineup'), findsNothing);
  });
}
