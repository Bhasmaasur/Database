import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:database/services/documents/document.dart';
import 'package:database/services/documents/document_stream.dart';
import 'package:database/services/files/phone_files.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/services/files/working_copies.dart';
import 'package:path/path.dart' as p;

/// A file that a tool works on: from the backup, or from elsewhere on the phone.
class ToolFile {
  /// The document in the backup, if it comes from there.
  final DatabaseFile? stored;
  final File? _phoneFile;
  StoredDocument? _document;
  Future<File>? _content;

  ToolFile.stored(DatabaseFile file) : stored = file, _phoneFile = null;

  ToolFile.phone(File file) : stored = null, _phoneFile = file;

  String get name => stored?.displayName ?? p.basename(_phoneFile!.path);

  /// The name without what kind of file it is.
  String get title => p.basenameWithoutExtension(name);

  bool get isPdf => p.extension(name).toLowerCase() == '.pdf';

  /// The content as a file of the app, there until [close].
  Future<File> content({StreamProgress? onProgress}) => _content ??= () async {
    try {
      if (_phoneFile case final file?) {
        await PhoneFiles.instance.prepare(file);
        return file;
      }
      final document = _document = StoredDocument(stored!);
      return await document.asFile(onProgress: onProgress);
    } catch (_) {
      _content = null;
      rethrow;
    }
  }();

  void close() {
    _document?.close();
    _document = null;
    if (_phoneFile case final file?) {
      unawaited(PhoneFiles.instance.discard(file));
    }
    _content = null;
  }
}

/// A new file that a tool made.
class ToolResult {
  final File file;
  final String name;

  const ToolResult(this.file, this.name);

  Future<void> delete() => deleteWorkingCopy(file);
}

/// A file elsewhere on the phone that is only looked at.
class PhoneDocument extends Document {
  final File file;

  PhoneDocument(this.file);

  @override
  String get name => p.basename(file.path);

  @override
  Uint8List? get preview => null;

  @override
  Future<Uint8List> viewCopy({StreamProgress? onProgress}) => original();

  @override
  Future<Uint8List> original({StreamProgress? onProgress}) =>
      file.readAsBytes();

  // The picker owns this file. Closing the viewer must not delete it.
  @override
  Future<File> asFile({StreamProgress? onProgress}) async => file;

  @override
  Future<DocumentStream> stream() => throw UnsupportedError('stream');
}
