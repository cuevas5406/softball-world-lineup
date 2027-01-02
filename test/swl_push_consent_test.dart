import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_push_consent.dart';

void main() {
  test('first install offers consent even with Android already authorized', () {
    expect(swlShouldOfferInitialPush(alreadyOffered: false, osAllowed: true, accountConsent: false), isTrue);
    expect(swlShouldOfferInitialPush(alreadyOffered: false, osAllowed: false, accountConsent: true), isTrue);
    expect(swlShouldOfferInitialPush(alreadyOffered: false, osAllowed: true, accountConsent: true), isFalse);
    expect(swlShouldOfferInitialPush(alreadyOffered: true, osAllowed: false, accountConsent: false), isFalse);
  });
  test('permission must precede saved consent and registration', () async {
    final steps = <String>[];
    final result = await swlActivatePushConsent(
      isCurrent: () => true,
      requestPermission: () async { steps.add('permission'); return true; },
      saveConsent: () async { steps.add('consent'); return true; },
      registerDevice: () async { steps.add('device'); return true; },
    );
    expect(result, SwlPushConsentResult.registered);
    expect(steps, ['permission', 'consent', 'device']);
  });
  test('Android denial does not change backend consent', () async {
    final result = await swlActivatePushConsent(
      isCurrent: () => true,
      requestPermission: () async => false,
      saveConsent: () async => throw StateError('must not save'),
      registerDevice: () async => throw StateError('must not register'),
    );
    expect(result, SwlPushConsentResult.denied);
  });
  test('logout during permission prevents writes for another account', () async {
    var current = true;
    final result = await swlActivatePushConsent(
      isCurrent: () => current,
      requestPermission: () async { current = false; return true; },
      saveConsent: () async => throw StateError('must not save'),
      registerDevice: () async => throw StateError('must not register'),
    );
    expect(result, SwlPushConsentResult.unavailable);
  });
  test('server failure and device failure never claim registration success', () async {
    final unsaved = await swlActivatePushConsent(
      isCurrent: () => true, requestPermission: () async => true,
      saveConsent: () async => false,
      registerDevice: () async => throw StateError('must not register'),
    );
    final unregistered = await swlActivatePushConsent(
      isCurrent: () => true, requestPermission: () async => true,
      saveConsent: () async => true, registerDevice: () async => false,
    );
    expect(unsaved, SwlPushConsentResult.pending);
    expect(unregistered, SwlPushConsentResult.pending);
  });
}
