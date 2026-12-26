import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:callmind_mobile/data/recording_library_store.dart';
import 'package:callmind_mobile/domain/recording_entry.dart';

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('callmind-library-');
  });

  tearDown(() async {
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('saves and reloads recording metadata in newest-first order', () async {
    final store = RecordingLibraryStore(
      File('${directory.path}/nested/library.json'),
    );
    final older = RecordingEntry(
      id: 'older',
      title: 'Older',
      localPath: '/audio/older.m4a',
      createdAt: DateTime.utc(2026, 12, 24),
      durationSeconds: 20,
      source: 'Import',
    );
    final newer = RecordingEntry(
      id: 'newer',
      title: 'Newer',
      localPath: '/audio/newer.m4a',
      createdAt: DateTime.utc(2026, 12, 26),
      durationSeconds: 30,
      source: 'Import',
    );

    await store.save([older, newer]);
    final loaded = await store.load();

    expect(loaded.map((entry) => entry.id), ['newer', 'older']);
    expect(loaded.first.title, 'Newer');
    expect(loaded.last.title, 'Older');
  });

  test('returns an empty list when no index exists', () async {
    final store = RecordingLibraryStore(
      File('${directory.path}/missing/library.json'),
    );

    expect(await store.load(), isEmpty);
  });
}
