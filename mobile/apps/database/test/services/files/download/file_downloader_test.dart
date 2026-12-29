import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:database/services/configuration.dart';
import 'package:database/services/files/download/file_downloader.dart'
    as file_downloader;
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/services/files/working_copies.dart';
import 'package:path/path.dart' as p;

import '../../../test_utils/configuration_test_util.dart';

void main() {
  DatabaseFile vaultFile({
    required int uploadedFileID,
    required String title,
    String? localPath,
  }) {
    return DatabaseFile()
      ..uploadedFileID = uploadedFileID
      ..title = title
      ..localPath = localPath;
  }

  Future<File> writeFile(String path, String contents) async {
    final file = File(path);
    await file.parent.create(recursive: true);
    return file.writeAsString(contents);
  }

  group('file_downloader openFile cache identity', () {
    late Directory root;

    setUp(() async {
      root = await setupDatabaseConfigurationForTest('file_downloader');
    });

    tearDown(() async {
      clearDatabaseConfigurationTestHandlers();
      if (await root.exists()) {
        await root.delete(recursive: true);
      }
    });

    for (final title in ['${'a' * 251}.pdf', '${'\u6587' * 83}ab.pdf']) {
      test(
        'stages a 255-byte filename with ${title.length} characters',
        () async {
          expect(utf8.encode(title).length, 255);
          final file = vaultFile(uploadedFileID: 904, title: title);
          final temporaryPath = file_downloader.getTemporaryDecryptedFilePath(
            file,
          );

          final temporaryFile = await writeFile(
            temporaryPath,
            'downloaded bytes',
          );

          expect(await temporaryFile.readAsString(), 'downloaded bytes');
          expect(file.displayName, title);
          expect(
            p.dirname(temporaryPath),
            p.normalize(Configuration.instance.getTempDirectory()),
          );
          expect(temporaryPath, isNot(getCachedDecryptedFilePath(file)));
          expect(
            temporaryPath,
            isNot(
              file_downloader.getTemporaryDecryptedFilePath(
                vaultFile(uploadedFileID: 905, title: title),
              ),
            ),
          );
        },
      );
    }

    test(
      'returns ID-keyed cached decrypted copy and ignores localPath',
      () async {
        final staleLocalPath = await writeFile(
          p.join(root.path, 'old-local-copy.pdf'),
          'stale local bytes',
        );
        final file = vaultFile(
          uploadedFileID: 901,
          title: 'statement.pdf',
          localPath: staleLocalPath.path,
        );
        final cachedDecrypted = await writeFile(
          getCachedDecryptedFilePath(file),
          'current cached bytes',
        );

        final opened = await file_downloader.openFile(file, Uint8List(32));

        expect(opened, isNotNull);
        expect(opened!.path, cachedDecrypted.path);
        expect(await opened.readAsString(), 'current cached bytes');
        expect(await staleLocalPath.readAsString(), 'stale local bytes');
      },
    );

    test('isolates cached decrypted files by uploaded file ID', () async {
      final sharedLocalPath = await writeFile(
        p.join(root.path, 'shared-local.pdf'),
        'stale shared local bytes',
      );
      final firstFile = vaultFile(
        uploadedFileID: 902,
        title: 'same-name.pdf',
        localPath: sharedLocalPath.path,
      );
      final secondFile = vaultFile(
        uploadedFileID: 903,
        title: 'same-name.pdf',
        localPath: sharedLocalPath.path,
      );
      final firstCached = await writeFile(
        getCachedDecryptedFilePath(firstFile),
        'first cached bytes',
      );
      final secondCached = await writeFile(
        getCachedDecryptedFilePath(secondFile),
        'second cached bytes',
      );

      final firstOpened = await file_downloader.openFile(
        firstFile,
        Uint8List(32),
      );
      final secondOpened = await file_downloader.openFile(
        secondFile,
        Uint8List(32),
      );

      expect(firstOpened, isNotNull);
      expect(secondOpened, isNotNull);
      expect(firstOpened!.path, firstCached.path);
      expect(secondOpened!.path, secondCached.path);
      expect(await firstOpened.readAsString(), 'first cached bytes');
      expect(await secondOpened.readAsString(), 'second cached bytes');
      expect(firstOpened.path, isNot(secondOpened.path));
      expect(await sharedLocalPath.readAsString(), 'stale shared local bytes');
    });
  });
}
