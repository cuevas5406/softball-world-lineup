import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// Widget tests run without the Android/iOS native UMP implementation.
// Simulate a consent-update rejection (fail closed), not ad requests or consent.
// The real SDK remains enabled in LAB and must be checked on the device.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  const testAds = bool.fromEnvironment('SWL_ADMOB_TEST_ENABLED');
  if (testAds) {
    setUp(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/google_mobile_ads/ump'),
      (call) async {
        if (call.method == 'ConsentInformation#requestConsentInfoUpdate') {
          throw PlatformException(
            code: '1',
            message: 'Native UMP consent declined for widget fixture',
          );
        }
        throw MissingPluginException('Unexpected native UMP call: ${call.method}');
      },
      );
    });
  }
  await testMain();
}
