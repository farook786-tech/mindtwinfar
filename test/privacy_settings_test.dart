import 'package:flutter_test/flutter_test.dart';
import 'package:mindtwin/services/privacy_settings_service.dart';

void main() {
  group('PrivacySettings', () {
    test('defaults are safety-forward', () {
      const s = PrivacySettings.defaults;
      expect(s.hipaaCompliantSharing, isTrue);
      expect(s.federatedResearch, isFalse);
      expect(s.anonymousDataSharing, isTrue);
      expect(s.thirdPartyAnalytics, isFalse);
    });

    test('round-trips through the Firestore map shape', () {
      const s = PrivacySettings(
        hipaaCompliantSharing: false,
        federatedResearch: true,
        anonymousDataSharing: false,
        thirdPartyAnalytics: true,
      );
      final map = s.toMap();
      expect(
          map.keys,
          containsAll([
            'hipaaCompliantSharing',
            'federatedResearch',
            'anonymousDataSharing',
            'thirdPartyAnalytics',
          ]));
      expect(PrivacySettings.fromMap(map), s);
    });

    test('missing or malformed values fall back to safe defaults', () {
      final s = PrivacySettings.fromMap({
        'hipaaCompliantSharing': 'yes',
        'federatedResearch': null,
        'anonymousDataSharing': 1,
        'thirdPartyAnalytics': true,
      });
      expect(s.hipaaCompliantSharing, isTrue);
      expect(s.federatedResearch, isFalse);
      expect(s.anonymousDataSharing, isTrue);
      expect(s.thirdPartyAnalytics, isTrue);
    });

    test('null map uses defaults', () {
      expect(PrivacySettings.fromMap(null), PrivacySettings.defaults);
    });

    test('copyWith changes only the requested field', () {
      final changed =
          PrivacySettings.defaults.copyWith(federatedResearch: true);
      expect(changed.federatedResearch, isTrue);
      expect(changed.hipaaCompliantSharing, isTrue);
      expect(changed.anonymousDataSharing, isTrue);
      expect(changed.thirdPartyAnalytics, isFalse);
    });

    test('equality is value based', () {
      expect(
        const PrivacySettings(hipaaCompliantSharing: false),
        const PrivacySettings(hipaaCompliantSharing: false),
      );
      expect(
        const PrivacySettings(hipaaCompliantSharing: false),
        isNot(const PrivacySettings(hipaaCompliantSharing: true)),
      );
    });
  });
}
