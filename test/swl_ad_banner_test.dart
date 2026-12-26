import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_ad_banner.dart';
import 'package:softball_world_lineup/swl_ad_location.dart';

void main() {
  final start = DateTime.utc(2026, 12);
  final end = DateTime.utc(2027);
  final image = Uri.parse('https://example.invalid/banner.png');
  final link = Uri.parse('https://wa.me/18095550100');

  test('Las campañas propias coinciden con la vista previa web', () {
    expect(swlSponsorBannerSize(360), (width: 360.0, height: 72.0));
    expect(swlSponsorBannerSize(800), (width: 800.0, height: 160.0));
    expect(swlSponsorBannerSize(844), (width: 844.0, height: 168.8));
  });

  test('Las zonas solo coinciden con ubicación válida y cobertura', () {
    const place = SwlAdLocation({'country':'DO','province':'Santo Domingo',
      'municipality':'Este','sector':'Alma Rosa','latitude':18.5,'longitude':-69.9,'accuracy':50});
    final city = {'level':'municipality','province':'SANTO DOMINGO','municipality':'Este'};
    final sector = {...city, 'level':'sector', 'sector':'Otro'};
    final radius = {'level':'radius','latitude':18.5,'longitude':-69.9,'km':1};
    expect(place.matches(city), isTrue);
    expect(place.matches(sector), isFalse);
    expect(place.matches(radius), isTrue);
    expect(place.matches({...radius,'longitude':-70.0}), isFalse);
    expect(place.matches({...radius,'km':.01}), isFalse);
    final localized = SwlSponsor(name:'Local',image:image,destination:link,
      starts:start,ends:end,zones:[sector,radius]);
    expect(localized.isAvailable(start, {}), isFalse);
    expect(localized.isAvailable(start, {}, place), isTrue);
  });

  test('Acepta WhatsApp y teléfono sin página web', () {
    expect(SwlSponsor.contactDestination({'whatsapp': '+1 (809) 555-0100'}), link);
    expect(SwlSponsor.contactDestination({'phone': '+1 809 555-0100'}),
        Uri.parse('tel:+18095550100'));
    expect(SwlSponsor.contactDestination({'website': 'http://example.invalid', 'phone': '911'}), isNull);
  });

  test('WhatsApp precarga procedencia sin modificar los demás destinos', () {
    expect(swlSponsorClickDestination(link).queryParameters['text'],
      '¡Hola! Vi su publicidad en Softball World Lineup (SWL) y me gustaría conocer más sobre su oferta.');
    final custom = Uri.parse('https://api.whatsapp.com/send?phone=18095550100&text=Pedido&other=1');
    final prepared = swlSponsorClickDestination(custom);
    expect(prepared.queryParameters['text'], 'Pedido\nVi su publicidad en Softball World Lineup (SWL).');
    expect(prepared.queryParameters['other'], '1');
    expect(swlSponsorClickDestination(prepared), prepared);
    for (final value in ['https://example.invalid', 'tel:+18095550100']) {
      final uri = Uri.parse(value);
      expect(swlSponsorClickDestination(uri), uri);
    }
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
  testWidgets('Rota dos campañas elegibles sin términos y conserva el tiempo al recargar', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    SwlSponsor sponsor(String id) => SwlSponsor(name:id,
      image: Uri.parse('https://example.invalid/$id.png'), destination:link,
      starts:start, ends:end, editorialId:id);
    Widget banner() => MaterialApp(home: Scaffold(body: SwlAdBanner(
      readOnly:true, now:start, sponsors:[sponsor('uno'),sponsor('dos')])));
    String displayed()=> (tester.widget<Image>(find.byType(Image)).image as NetworkImage).url;
    await tester.pumpWidget(banner());
    expect(displayed(),endsWith('/uno.png'));
    await tester.pump(const Duration(seconds:2));
    await tester.pumpWidget(banner());
    expect(displayed(),endsWith('/uno.png'));
    await tester.pump(const Duration(seconds:2));
    expect(displayed(),endsWith('/dos.png'));
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Mantiene el único anuncio vigente durante el intervalo comercial', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final sponsor = _CoolingSponsor(image: image, destination: link, starts: start, ends: end);
    Widget banner(DateTime now) => MaterialApp(home: Scaffold(body: SwlAdBanner(
      readOnly: true, now: now, sponsors: [sponsor],
      networkBanner: (_) => const Text('Contenido alternativo'),
    )));

    await tester.pumpWidget(banner(start));
    expect(find.byType(Image), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('Contenido alternativo'), findsNothing);

    await tester.pumpWidget(banner(end));
    expect(find.byType(Image), findsNothing);
    expect(find.text('Contenido alternativo'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _CoolingSponsor extends SwlSponsor {
  const _CoolingSponsor({
    required super.image,
    required super.destination,
    required super.starts,
    required super.ends,
  }) : super(name: 'Campaña vigente', commercialExposure: 2, commercialInterval: 30);

  @override
  bool canAppear(DateTime now) => false;
}
