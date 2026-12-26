import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:callmind_mobile/data/processing_preferences_store.dart';
import 'package:callmind_mobile/domain/processing_policy.dart';
import 'package:callmind_mobile/domain/processing_preferences.dart';

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('callmind-settings-');
  });

  tearDown(() async {
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('persists Auto/Manual mode and consent independently', () async {
    final store = ProcessingPreferencesStore(
      File('${directory.path}/settings/processing.json'),
    );
    final preferences = ProcessingPreferences(
      mode: ProcessingMode.auto,
      cloudConsentGranted: true,
      consentUpdatedAt: DateTime.utc(2026, 12, 26),
    );

    await store.save(preferences);
    final restored = await store.load();

    expect(restored.mode, ProcessingMode.auto);
    expect(restored.cloudConsentGranted, isTrue);
    expect(restored.consentUpdatedAt, preferences.consentUpdatedAt);
  });

  test('defaults safely when settings do not exist', () async {
    final store = ProcessingPreferencesStore(
      File('${directory.path}/missing/settings.json'),
    );

    final restored = await store.load();

    expect(restored.mode, ProcessingMode.manual);
    expect(restored.cloudConsentGranted, isFalse);
  });
}
