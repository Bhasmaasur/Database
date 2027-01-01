import 'dart:io';

import 'package:database/services/configuration.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/services/files/working_copies.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../test_utils/configuration_test_util.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await setupDatabaseConfigurationForTest('working_copies');
  });

  tearDown(() async {
    clearDatabaseConfigurationTestHandlers();
    if (await root.exists()) await root.delete(recursive: true);
  });

  String temp(String name) =>
      p.join(Configuration.instance.getTempDirectory(), name);

  Future<File> write(String path, {Duration age = Duration.zero}) async {
    final file = File(path);
    await file.parent.create(recursive: true);
    await file.writeAsString('content');
    await file.setLastModified(DateTime.now().subtract(age));
    return file;
  }

  test(
    'viewer cleanup preserves live handoffs, inputs and partial writes',
    () async {
      final file = DatabaseFile()
        ..uploadedFileID = 42
        ..title = 'a.pdf';
      final shown = await write(getCachedDecryptedFilePath(file));
      final part = await write('${shown.path}.uuid.part');
      final handoff = await write(
        p.join(getOpenHandoffDirectoryPath(), 'a.pdf'),
      );
      final pending = await write(newUploadPath('42.decrypted.pdf'));
      final download = await write(temp('42.decrypted'));
      await clearViewerCopies();
      expect(await shown.exists(), isFalse);
      expect(await part.exists(), isTrue);
      expect(await download.exists(), isTrue);
      await clearViewerCopies(afterRestart: true);
      expect(await part.exists(), isFalse);
      expect(await download.exists(), isFalse);
      expect(await handoff.exists(), isTrue);
      expect(await pending.exists(), isTrue);
    },
  );

  const old = Duration(hours: 1);

  test('deletes only its own copies, never a file of the user', () async {
    final own = await write(newUploadPath('Holiday.mp4'));
    final folder = await Directory.systemTemp.createTemp('camera');
    addTearDown(() => folder.delete(recursive: true));
    final users = await write(p.join(folder.path, 'Holiday.mp4'));

    await deleteWorkingCopy(own);
    await deleteWorkingCopy(users);

    expect(await own.exists(), isFalse);
    expect(await own.parent.exists(), isFalse);
    expect(await users.exists(), isTrue);
  });

  test('gives other apps time to read what was opened or shared', () async {
    final document = DatabaseFile()
      ..uploadedFileID = 1
      ..title = 'a.pdf';
    final shown = await write(getCachedDecryptedFilePath(document), age: old);
    final folder = getOpenHandoffDirectoryPath();
    final before = await write(p.join(folder, '1', '100', 'a.pdf'), age: old);
    final justNow = await write(p.join(folder, '1', '200', 'a.pdf'));
    final other = await write(p.join(folder, '2', '100', 'b.pdf'), age: old);
    final shared = await write(
      p.join(getShareDirectoryPath(), 'a.pdf'),
      age: old,
    );
    final byPlugin = await write(
      p.join(p.dirname(p.dirname(temp('x'))), 'share_plus', 'a.pdf'),
      age: old,
    );

    await deleteHandedOverCopies();

    expect(await before.exists(), isFalse);
    expect(await justNow.exists(), isTrue);
    expect(await other.parent.parent.exists(), isFalse);
    expect(await shared.exists(), isFalse);
    expect(await byPlugin.exists(), isFalse);
    // The app may still be showing it.
    expect(await shown.exists(), isTrue);
  });

  test('frees the space that earlier versions used', () async {
    final cache = p.dirname(p.dirname(temp('x')));
    final leftovers = [
      await write(p.join(cache, 'file_picker', '1', 'Film.mkv'), age: old),
      await write(p.join(cache, 'Shared photo.jpg'), age: old),
      await write(temp('12.encrypted'), age: old),
      await write(
        p.join(root.path, 'support', 'offline_documents', '12.encrypted'),
      ),
    ];
    final justNow = await write(p.join(cache, 'open_handoff', '1', 'a.pdf'));
    final database = await write(
      p.join(root.path, 'support', 'vault.db'),
      age: old,
    );

    await deleteLeftoverCopies();

    for (final file in leftovers) {
      expect(await file.exists(), isFalse, reason: file.path);
    }
    expect(await justNow.exists(), isTrue);
    expect(await database.exists(), isTrue);
    // Other code expects its folder to be there.
    expect(
      await Directory(Configuration.instance.getTempDirectory()).exists(),
      isTrue,
    );
  });
}
