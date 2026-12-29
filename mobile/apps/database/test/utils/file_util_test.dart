import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:database/services/configuration.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/services/files/working_copies.dart';
import 'package:database/utils/file_util.dart';
import 'package:path/path.dart' as p;

import '../test_utils/configuration_test_util.dart';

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

  String cacheRelativePath(File file) {
    return p.relative(
      file.path,
      from: Configuration.instance.getCacheDirectory(),
    );
  }

  group('FileUtil handoff preparation', () {
    late Directory root;

    setUp(() async {
      root = await setupDatabaseConfigurationForTest('file_util');
    });

    tearDown(() async {
      clearDatabaseConfigurationTestHandlers();
      if (await root.exists()) {
        await root.delete(recursive: true);
      }
    });

    test('creates a fresh open_handoff copy using uploaded file ID', () async {
      final source = File(p.join(root.path, 'source.bin'));
      await source.writeAsString('current file bytes');
      final file = vaultFile(uploadedFileID: 123, title: 'original.pdf');

      final handoffFile = await FileUtil.prepareOpenFileForTest(
        source,
        displayName: null,
        vaultFile: file,
      );

      expect(handoffFile.path, isNot(source.path));
      expect(await handoffFile.readAsString(), 'current file bytes');
      expect(await source.exists(), isTrue);
      expect(
        cacheRelativePath(handoffFile),
        startsWith(p.join('open_handoff', '123')),
      );
      expect(p.basename(handoffFile.path), 'file-123.pdf');
    });

    test(
      'creates distinct handoff paths for repeated same-file opens',
      () async {
        final source = File(p.join(root.path, 'source.bin'));
        await source.writeAsString('first version');
        final file = vaultFile(uploadedFileID: 234, title: 'invoice.pdf');

        final firstHandoff = await FileUtil.prepareOpenFileForTest(
          source,
          displayName: 'Invoice',
          vaultFile: file,
        );

        await source.writeAsString('second version');
        await Future<void>.delayed(const Duration(milliseconds: 1));

        final secondHandoff = await FileUtil.prepareOpenFileForTest(
          source,
          displayName: 'Invoice',
          vaultFile: file,
        );

        expect(secondHandoff.path, isNot(firstHandoff.path));
        expect(
          p.dirname(secondHandoff.path),
          isNot(p.dirname(firstHandoff.path)),
        );
        expect(p.basename(firstHandoff.path), 'Invoice.pdf');
        expect(p.basename(secondHandoff.path), 'Invoice.pdf');
        expect(await firstHandoff.readAsString(), 'first version');
        expect(await secondHandoff.readAsString(), 'second version');
        expect(await source.readAsString(), 'second version');
      },
    );

    test('ignores stale localPath when preparing the open handoff', () async {
      final source = File(p.join(root.path, 'current-cache.bin'));
      final staleLocalPath = File(p.join(root.path, 'old-local-copy.docx'));
      await source.writeAsString('current cache bytes');
      await staleLocalPath.writeAsString('stale local bytes');
      final file = vaultFile(
        uploadedFileID: 321,
        title: 'database-copy.pdf',
        localPath: staleLocalPath.path,
      );

      final handoffFile = await FileUtil.prepareOpenFileForTest(
        source,
        displayName: null,
        vaultFile: file,
      );

      expect(await handoffFile.readAsString(), 'current cache bytes');
      expect(await staleLocalPath.readAsString(), 'stale local bytes');
      expect(
        cacheRelativePath(handoffFile),
        startsWith(p.join('open_handoff', '321')),
      );
      expect(p.basename(handoffFile.path), 'file-321.pdf');
      expect(handoffFile.path, isNot(staleLocalPath.path));
    });

    test(
      'replaces stale display extension with Database metadata extension',
      () async {
        final source = File(p.join(root.path, 'front.tmp'));
        await source.writeAsString('front bytes');
        final file = vaultFile(uploadedFileID: 654, title: 'passport.png');

        final handoffFile = await FileUtil.prepareOpenFileForTest(
          source,
          displayName: 'Front side.jpg',
          vaultFile: file,
        );

        expect(p.basename(handoffFile.path), 'Front side.png');
        expect(await handoffFile.readAsString(), 'front bytes');
      },
    );

    test(
      'falls back to source extension when metadata has no extension',
      () async {
        final source = File(p.join(root.path, 'current-cache.bin'));
        await source.writeAsString('source extension bytes');
        final file = vaultFile(uploadedFileID: 656, title: 'untitled');

        final handoffFile = await FileUtil.prepareOpenFileForTest(
          source,
          displayName: 'Visible name',
          vaultFile: file,
        );

        expect(p.basename(handoffFile.path), 'Visible name.bin');
        expect(await handoffFile.readAsString(), 'source extension bytes');
      },
    );

    test(
      'falls back to display extension when metadata and source lack one',
      () async {
        final source = File(p.join(root.path, 'current-cache'));
        await source.writeAsString('display extension bytes');
        final file = vaultFile(uploadedFileID: 657, title: 'untitled');

        final handoffFile = await FileUtil.prepareOpenFileForTest(
          source,
          displayName: 'Visible name.pdf',
          vaultFile: file,
        );

        expect(p.basename(handoffFile.path), 'Visible name.pdf');
        expect(await handoffFile.readAsString(), 'display extension bytes');
      },
    );

    test(
      'does not use internal decrypted cache suffix as handoff extension',
      () async {
        final file = vaultFile(uploadedFileID: 658, title: 'untitled');
        final source = File(getCachedDecryptedFilePath(file));
        await source.writeAsString('cached decrypted bytes');

        final handoffFile = await FileUtil.prepareOpenFileForTest(
          source,
          displayName: 'Visible name.pdf',
          vaultFile: file,
        );

        expect(p.basename(source.path), '658.decrypted');
        expect(p.basename(handoffFile.path), 'Visible name.pdf');
        expect(await handoffFile.readAsString(), 'cached decrypted bytes');
      },
    );

    test(
      'opens a maximum-length extensionless name from the decrypted cache',
      () async {
        final displayName = 'a' * 255;
        final file = vaultFile(uploadedFileID: 659, title: displayName);
        final source = File(getCachedDecryptedFilePath(file));
        await source.writeAsString('extensionless bytes');

        final handoffFile = await FileUtil.prepareOpenFileForTest(
          source,
          displayName: displayName,
          vaultFile: file,
        );

        expect(p.basename(source.path), '659.decrypted');
        expect(p.basename(handoffFile.path), displayName);
        expect(await handoffFile.readAsString(), 'extensionless bytes');
      },
    );

    test('sanitizes display names before creating the handoff copy', () async {
      final source = File(p.join(root.path, 'source.bin'));
      await source.writeAsString('safe bytes');
      final file = vaultFile(uploadedFileID: 987, title: 'document.pdf');

      final handoffFile = await FileUtil.prepareOpenFileForTest(
        source,
        displayName: 'bad:*?"<>|name',
        vaultFile: file,
      );

      final launchName = p.basename(handoffFile.path);
      expect(launchName, endsWith('.pdf'));
      expect(launchName, isNot(contains(RegExp(r'[\\/:*?"<>|]'))));
      expect(await handoffFile.readAsString(), 'safe bytes');
    });

    test('fails closed when handoff copy cannot be created', () async {
      final missingSource = File(p.join(root.path, 'missing.pdf'));
      final file = vaultFile(uploadedFileID: 789, title: 'missing.pdf');

      await expectLater(
        FileUtil.prepareOpenFileForTest(
          missingSource,
          displayName: 'Missing',
          vaultFile: file,
        ),
        throwsA(isA<Exception>()),
      );
    });
  });
}
