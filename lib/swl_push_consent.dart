/// Explicit opt-in: the OS permission and the account session must both be
/// valid before saving consent or registering a token.
enum SwlPushConsentResult { registered, pending, denied, unavailable, later }

bool swlShouldOfferInitialPush({
  required bool alreadyOffered,
  required bool osAllowed,
  required bool accountConsent,
}) => !alreadyOffered && !(osAllowed && accountConsent);

Future<SwlPushConsentResult> swlActivatePushConsent({
  required bool Function() isCurrent,
  required Future<bool> Function() requestPermission,
  required Future<bool> Function() saveConsent,
  required Future<bool> Function() registerDevice,
}) async {
  if (!isCurrent()) return SwlPushConsentResult.unavailable;
  try {
    final granted = await requestPermission();
    if (!isCurrent()) return SwlPushConsentResult.unavailable;
    if (!granted) return SwlPushConsentResult.denied;
    final saved = await saveConsent();
    if (!isCurrent()) return SwlPushConsentResult.unavailable;
    if (!saved) return SwlPushConsentResult.pending;
    final registered = await registerDevice();
    if (!isCurrent()) return SwlPushConsentResult.unavailable;
    return registered ? SwlPushConsentResult.registered : SwlPushConsentResult.pending;
  } catch (_) {
    return isCurrent() ? SwlPushConsentResult.pending : SwlPushConsentResult.unavailable;
  }
}
