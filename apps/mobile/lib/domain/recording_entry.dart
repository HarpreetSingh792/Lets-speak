/// Lifecycle state for AI processing of a locally stored recording.
enum RecordingProcessingStatus {
  localOnly,
  pendingConsent,
  queued,
  uploading,
  completed,
  failed,
  cancelled,
}

/// Metadata for one recording. The audio file remains the source of truth and
/// is stored separately in app-private storage.
class RecordingEntry {
  const RecordingEntry({
    required this.id,
    required this.title,
    required this.localPath,
    required this.createdAt,
    required this.durationSeconds,
    required this.source,
    this.processingStatus = RecordingProcessingStatus.localOnly,
    this.lastError,
  });

  final String id;
  final String title;
  final String localPath;
  final DateTime createdAt;
  final int durationSeconds;
  final String source;
  final RecordingProcessingStatus processingStatus;
  final String? lastError;

  RecordingEntry copyWith({
    String? title,
    String? localPath,
    DateTime? createdAt,
    int? durationSeconds,
    String? source,
    RecordingProcessingStatus? processingStatus,
    String? lastError,
    bool clearLastError = false,
  }) {
    return RecordingEntry(
      id: id,
      title: title ?? this.title,
      localPath: localPath ?? this.localPath,
      createdAt: createdAt ?? this.createdAt,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      source: source ?? this.source,
      processingStatus: processingStatus ?? this.processingStatus,
      lastError: clearLastError ? null : (lastError ?? this.lastError),
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'localPath': localPath,
        'createdAt': createdAt.toIso8601String(),
        'durationSeconds': durationSeconds,
        'source': source,
        'processingStatus': processingStatus.name,
        if (lastError != null) 'lastError': lastError,
      };

  factory RecordingEntry.fromJson(Map<String, dynamic> json) {
    final statusName = json['processingStatus'] as String?;
    final status = RecordingProcessingStatus.values
        .where((value) => value.name == statusName)
        .firstOrNull;

    return RecordingEntry(
      id: json['id'] as String,
      title: json['title'] as String,
      // Accept the previous library schema's "path" key during migration.
      localPath: (json['localPath'] ?? json['path']) as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      durationSeconds: json['durationSeconds'] as int? ?? 0,
      source: json['source'] as String? ?? 'Imported audio',
      processingStatus: status ?? RecordingProcessingStatus.localOnly,
      lastError: json['lastError'] as String?,
    );
  }
}
