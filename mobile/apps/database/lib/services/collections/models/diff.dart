import 'package:database/services/files/sync/models/file.dart';

class Diff {
  final List<DatabaseFile> updatedFiles;
  final List<DatabaseFile> deletedFiles;
  final bool hasMore;
  final int latestUpdatedAtTime;

  Diff(
    this.updatedFiles,
    this.deletedFiles,
    this.hasMore,
    this.latestUpdatedAtTime,
  );
}
