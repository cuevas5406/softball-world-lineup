import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// Widget tests run without the native Android/iOS UMP implementation.
// Decline the consent update at the native channel boundary, never simulate
// consent acceptance or send an ad request. UMP uses an extended message
// codec for the request, so no standard-codec decoding of those bytes.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  const testAds = bool.fromEnvironment('SWL_ADMOB_TEST_ENABLED');
  if (testAds) {
    setUp(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler(
        'plugins.flutter.io/google_mobile_ads/ump',
        (_) async => const StandardMethodCodec().encodeErrorEnvelope(
          code: '1',
          message: 'Native UMP consent declined for widget fixture',
        ),
      );
    });
  }
  await testMain();
}
