import 'package:flutter_test/flutter_test.dart';
import 'package:callmind_mobile/domain/processing_policy.dart';
import 'package:callmind_mobile/domain/processing_preferences.dart';

void main() {
  group('ProcessingPreferences', () {
    test('defaults to manual mode with cloud consent disabled', () {
      final preferences = ProcessingPreferences.fromJson({});

      expect(preferences.mode, ProcessingMode.manual);
      expect(preferences.cloudConsentGranted, isFalse);
      expect(preferences.consentUpdatedAt, isNull);
    });

    test('round trips mode and explicit consent timestamp', () {
      final timestamp = DateTime.utc(2026, 12, 26, 7);
      final preferences = ProcessingPreferences(
        mode: ProcessingMode.auto,
        cloudConsentGranted: true,
        consentUpdatedAt: timestamp,
      );

      final restored = ProcessingPreferences.fromJson(preferences.toJson());

      expect(restored.mode, ProcessingMode.auto);
      expect(restored.cloudConsentGranted, isTrue);
      expect(restored.consentUpdatedAt, timestamp);
    });

    test('does not infer consent from auto mode', () {
      final preferences = ProcessingPreferences.fromJson({'mode': 'auto'});

      expect(preferences.mode, ProcessingMode.auto);
      expect(preferences.cloudConsentGranted, isFalse);
    });
  });
}
