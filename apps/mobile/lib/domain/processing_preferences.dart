import 'processing_policy.dart';

/// User-controlled settings. Consent is separate from Auto/Manual mode.
class ProcessingPreferences {
  const ProcessingPreferences({
    this.mode = ProcessingMode.manual,
    this.cloudConsentGranted = false,
    this.consentUpdatedAt,
  });

  final ProcessingMode mode;
  final bool cloudConsentGranted;
  final DateTime? consentUpdatedAt;

  ProcessingPreferences copyWith({
    ProcessingMode? mode,
    bool? cloudConsentGranted,
    DateTime? consentUpdatedAt,
    bool clearConsentTimestamp = false,
  }) {
    return ProcessingPreferences(
      mode: mode ?? this.mode,
      cloudConsentGranted:
          cloudConsentGranted ?? this.cloudConsentGranted,
      consentUpdatedAt: clearConsentTimestamp
          ? null
          : (consentUpdatedAt ?? this.consentUpdatedAt),
    );
  }

  Map<String, Object?> toJson() => {
        'mode': mode.name,
        'cloudConsentGranted': cloudConsentGranted,
        if (consentUpdatedAt != null)
          'consentUpdatedAt': consentUpdatedAt!.toIso8601String(),
      };

  factory ProcessingPreferences.fromJson(Map<String, dynamic> json) {
    final modeName = json['mode'] as String?;
    final mode = ProcessingMode.values
        .where((value) => value.name == modeName)
        .firstOrNull;

    return ProcessingPreferences(
      mode: mode ?? ProcessingMode.manual,
      // Missing consent always means false; never infer consent from mode.
      cloudConsentGranted: json['cloudConsentGranted'] == true,
      consentUpdatedAt: json['consentUpdatedAt'] == null
          ? null
          : DateTime.parse(json['consentUpdatedAt'] as String),
    );
  }
}
