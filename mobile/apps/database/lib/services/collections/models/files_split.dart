import "package:database/services/files/sync/models/file.dart";

class FilesSplit {
  final List<DatabaseFile> pendingUploads;
  final List<DatabaseFile> ownedByCurrentUser;
  final List<DatabaseFile> ownedByOtherUsers;

  FilesSplit({
    required this.pendingUploads,
    required this.ownedByCurrentUser,
    required this.ownedByOtherUsers,
  });

  int get totalFileOwnedCount =>
      pendingUploads.length + ownedByCurrentUser.length;

  int get count => totalFileOwnedCount + ownedByOtherUsers.length;

  static FilesSplit split(Iterable<DatabaseFile> files, int currentUserID) {
    final List<DatabaseFile> ownedByCurrentUser = [],
        ownedByOtherUsers = [],
        pendingUploads = [];
    for (var f in files) {
      if (f.ownerID == null || f.uploadedFileID == null) {
        pendingUploads.add(f);
      } else if (f.ownerID == currentUserID) {
        ownedByCurrentUser.add(f);
      } else {
        ownedByOtherUsers.add(f);
      }
    }
    return FilesSplit(
      pendingUploads: pendingUploads,
      ownedByCurrentUser: ownedByCurrentUser,
      ownedByOtherUsers: ownedByOtherUsers,
    );
  }
}
