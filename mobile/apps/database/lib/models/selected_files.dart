import 'package:collection/collection.dart' show IterableExtension;
import 'package:flutter/foundation.dart';
import 'package:database/services/files/sync/models/file.dart';

class SelectedFiles extends ChangeNotifier {
  final files = <DatabaseFile>{};

  void toggleSelection(DatabaseFile fileToToggle) {
    final DatabaseFile? alreadySelected = files.firstWhereOrNull(
      (element) => _isMatch(fileToToggle, element),
    );
    if (alreadySelected != null) {
      files.remove(alreadySelected);
    } else {
      files.add(fileToToggle);
    }
    notifyListeners();
  }

  void selectAll(Set<DatabaseFile> filesToSelect) {
    files.addAll(filesToSelect);
    notifyListeners();
  }

  void retainSelection(Iterable<DatabaseFile> visibleFiles) {
    if (files.isEmpty) return;
    final selected = visibleFiles
        .where((file) => file.uploadedFileID != null && files.contains(file))
        .toSet();
    if (selected.length == files.length &&
        selected.every((file) => identical(files.lookup(file), file))) {
      return;
    }
    files
      ..clear()
      ..addAll(selected);
    notifyListeners();
  }

  bool isFileSelected(DatabaseFile file) {
    final DatabaseFile? alreadySelected = files.firstWhereOrNull(
      (element) => _isMatch(file, element),
    );
    return alreadySelected != null;
  }

  bool _isMatch(DatabaseFile first, DatabaseFile second) {
    if (first.uploadedFileID != null && second.uploadedFileID != null) {
      return first.uploadedFileID == second.uploadedFileID;
    }
    return false;
  }

  void clearAll({bool fireEvent = true}) {
    if (files.isEmpty) return;
    files.clear();
    notifyListeners();
  }

  bool get hasSelections => files.isNotEmpty;

  int get count => files.length;
}
