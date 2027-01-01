import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/main.dart';

void main() {
  const publicKey = 'sb_publishable_synthetic_fixture_only';
  test('Oficial exige la marca de compilación y el URL oficial exacto', () {
    expect(swlIsOfficialConfiguration(officialBuild: true, url: kOfficialUrl, publishableKey: publicKey), isTrue);
    expect(swlIsOfficialConfiguration(officialBuild: false, url: kOfficialUrl, publishableKey: publicKey), isFalse);
    expect(swlIsOfficialConfiguration(officialBuild: true, url: 'https://wgeziptdoabyicufnrfk.supabase.co', publishableKey: publicKey), isFalse);
    expect(swlIsOfficialConfiguration(officialBuild: true, url: '$kOfficialUrl.evil.invalid', publishableKey: publicKey), isFalse);
    expect(swlIsOfficialConfiguration(officialBuild: true, url: 'http://epqyabaegmyjtwqezvbc.supabase.co', publishableKey: publicKey), isFalse);
  });
  test('Oficial rechaza claves vacías o privadas', () {
    for (final key in ['', 'service_role', 'sb_secret_test_only', 'eyJfixture']) {
      expect(swlIsOfficialConfiguration(officialBuild: true, url: kOfficialUrl, publishableKey: key), isFalse);
    }
  });
}
