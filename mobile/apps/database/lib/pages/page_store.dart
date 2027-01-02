import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:database/events/collections_updated_event.dart';
import 'package:database/pages/model/page_content.dart';
import 'package:database/pages/model/smart_table.dart';
import 'package:database/pages/ui/page_symbol.dart';
import 'package:database/services/collections/collections_service.dart';
import 'package:database/services/collections/models/collection.dart';
import 'package:database/services/configuration.dart';
import 'package:database/services/db/vault_db.dart';
import 'package:database/services/documents/document.dart';
import 'package:database/services/favorites_service.dart';
import 'package:database/services/files/sync/metadata_updater_service.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/services/files/sync/models/file_magic.dart';
import 'package:database/services/files/upload/file_upload_service.dart';
import 'package:database/services/files/working_copies.dart';
import 'package:database/services/trash/trash_service.dart';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:vault_crypto_api/vault_crypto_api.dart';
import 'package:vault_events/event_bus.dart';

extension PageFile on DatabaseFile {
  /// Whether it is a page that was written in the app.
  bool get isPage => pubMagicMetadata.page?['kind'] == 'page';

  /// Whether it is a picture in a page.
  bool get isPagePart => pubMagicMetadata.page?['kind'] == 'part';

  String? get pageID => isPage ? pubMagicMetadata.page!['id'] as String? : null;

  /// The page that it is in.
  String? get parentPage => pubMagicMetadata.page?['parent'] as String?;

  String get pageIcon => PageSymbol.upgrade(
    pubMagicMetadata.page?['icon'] as String? ?? '',
    displayName,
  );

  bool get isTablePage => pubMagicMetadata.page?['table'] == true;
}

/// What lists show of a page.
@immutable
class PageInfo {
  const PageInfo({
    required this.id,
    required this.title,
    required this.icon,
    required this.cover,
    required this.isTable,
    required this.parent,
    required this.words,
    required this.changed,
    required this.files,
    required this.file,
    required this.isWaiting,
  });

  final String id;
  final String title;
  final String icon;
  final String cover;
  final bool isTable;

  /// The page that it is in.
  final String? parent;
  final String words;
  final DateTime changed;

  /// The pictures and files that it uses.
  final Set<int> files;

  /// Null before it was uploaded for the first time.
  final DatabaseFile? file;

  /// Whether there are changes on this phone that are not in the backup yet.
  final bool isWaiting;

  String get name => title.trim().isEmpty ? 'Untitled' : title.trim();

  bool get isFavorite =>
      file != null && FavoritesService.instance.isFavoriteCache(file!);
}

enum PageState { saved, saving, waiting, unsaved }

/// A page with changes that are not in the backup yet. It is on the phone, encrypted.
class _Draft {
  _Draft({
    required this.content,
    required this.parent,
    required this.folder,
    required this.file,
    required this.changed,
  });

  PageContent content;
  String? parent;
  int? folder;

  /// The ID that it has in the backup, if it is there already.
  int? file;
  DateTime changed;

  Map<String, Object?> toJson() => {
    'content': content.toJson(),
    'parent': parent,
    'folder': folder,
    'file': file,
    'changed': changed.millisecondsSinceEpoch,
  };

  factory _Draft.fromJson(Map<String, dynamic> json) => _Draft(
    content: PageContent.fromJson(json['content'] as Map<String, dynamic>),
    parent: json['parent'] as String?,
    folder: json['folder'] as int?,
    file: json['file'] as int?,
    changed: DateTime.fromMillisecondsSinceEpoch(json['changed'] as int),
  );
}

/// All pages. What is written is on this phone after a moment, and in the backup a little later.
class PageStore extends ChangeNotifier {
  PageStore._();

  static final PageStore instance = PageStore._();

  static final _logger = Logger('PageStore');

  /// How long nothing may be typed before it is uploaded.
  static const _rest = Duration(seconds: 6);
  static const _draftRest = Duration(milliseconds: 700);

  final Map<String, _Draft> _drafts = {};
  final Map<String, Timer> _uploadTimers = {};
  final Map<String, Timer> _draftTimers = {};
  final Map<String, Future<void>> _uploads = {};
  final Map<String, Future<void>> _writes = {};

  Map<String, PageInfo> _pages = {};
  Set<int> _parts = const {};
  // As long as the app
  // ignore: cancel_subscriptions
  StreamSubscription<CollectionsUpdatedEvent>? _updates;
  final _unsaved = <String>{};
  Timer? _retry;
  bool _isLoaded = false;

  /// The pages that were changed last come first.
  List<PageInfo> get pages =>
      _pages.values.toList()..sort((a, b) => b.changed.compareTo(a.changed));

  bool get isLoaded => _isLoaded;

  PageInfo? page(String? id) => _pages[id];

  /// The page whose file it is.
  PageInfo? pageOf(DatabaseFile file) => _pages[file.pageID];

  /// The pages in [parent], or those that are in no other for null, by name.
  List<PageInfo> childrenOf(String? parent) => [
    for (final page in _pages.values)
      if ((_pages.containsKey(page.parent) ? page.parent : null) == parent)
        page,
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  /// From the outermost page to the one that [id] is in.
  List<PageInfo> pathTo(String id) {
    final path = <PageInfo>[];
    var parent = _pages[id]?.parent;
    while (parent != null && path.length < 20) {
      final page = _pages[parent];
      if (page == null || path.contains(page)) break;
      path.insert(0, page);
      parent = page.parent;
    }
    return path;
  }

  /// [id] and all pages in it.
  Set<String> branch(String id) {
    final ids = {id};
    void add(String parent) {
      for (final page in childrenOf(parent)) {
        if (ids.add(page.id)) add(page.id);
      }
    }

    add(id);
    return ids;
  }

  /// Whether a file is only shown inside of another page, and not in lists of files.
  bool isInside(DatabaseFile file) =>
      file.pubMagicMetadata.page != null &&
      _pages.containsKey(file.parentPage) &&
      file.parentPage != file.pageID;

  /// [files] without those that are only shown inside of a page.
  List<DatabaseFile> withoutInner(Iterable<DatabaseFile> files) {
    // A list can be newer than what is known here.
    final known = {..._pages.keys, for (final file in files) ?file.pageID};
    return [
      for (final file in files)
        if (file.pubMagicMetadata.page == null ||
            !known.contains(file.parentPage) ||
            file.parentPage == file.pageID)
          file,
    ];
  }

  /// [files] with everything that is in the pages among them.
  Future<List<DatabaseFile>> withInner(Iterable<DatabaseFile> files) async {
    final given = files.toList();
    final ids = {
      for (final file in given)
        if (file.pageID case final id?) ...branch(id),
    };
    if (ids.isEmpty) return given;
    final known = {for (final file in given) file.uploadedFileID};
    return [
      ...given,
      for (final file in await VaultDB.instance.getAllFiles())
        if (!known.contains(file.uploadedFileID) &&
            (ids.contains(file.pageID) ||
                file.isPagePart && ids.contains(file.parentPage)))
          file,
    ];
  }

  /// How many files of a folder are not shown in its list.
  Future<int> countInside(Collection folder) async {
    if (_parts.isEmpty && !_pages.values.any((page) => page.parent != null)) {
      return 0;
    }
    final files = await VaultDB.instance.getFilesInCollection(folder);
    return files.where(isInside).length;
  }

  Future<void> init() async {
    _updates ??= Bus.instance.on<CollectionsUpdatedEvent>().listen(
      (_) => unawaited(refresh()),
    );
    if (!Configuration.instance.hasConfiguredAccount()) return;
    await _readDrafts();
    await refresh();
    if (_drafts.isNotEmpty) {
      Timer(const Duration(seconds: 4), () => unawaited(uploadAll()));
    }
  }

  /// Forgets everything, for when the user logs out.
  Future<void> clear({bool afterDeletion = false}) async {
    for (final timer in [..._uploadTimers.values, ..._draftTimers.values]) {
      timer.cancel();
    }
    _retry?.cancel();
    _uploadTimers.clear();
    _draftTimers.clear();
    _drafts.clear();
    _unsaved.clear();
    _pages = {};
    _parts = const {};
    _isLoaded = false;
    for (final folder in [
      if (afterDeletion) await _draftFolder(),
      await _copyFolder(),
    ]) {
      if (await folder.exists()) await folder.delete(recursive: true);
    }
    notifyListeners();
  }

  Future<void> refresh() async {
    if (!Configuration.instance.hasConfiguredAccount()) return;
    final files = await VaultDB.instance.getAllFiles();
    final pages = <String, PageInfo>{};
    final parts = <int>{};
    for (final file in files) {
      if (file.isPagePart) parts.add(file.uploadedFileID!);
      if (file.pageID case final id?) pages[id] = _infoOf(id, file);
    }
    for (final MapEntry(key: id, value: draft) in _drafts.entries) {
      final info = pages[id];
      pages[id] = _draftInfo(draft, info?.file);
    }
    final gone = {
      for (final id in _pages.keys)
        if (!pages.containsKey(id)) id,
    };
    _pages = pages;
    _parts = parts;
    _isLoaded = true;
    notifyListeners();
    for (final id in gone) {
      final copy = File(p.join((await _copyFolder()).path, id));
      if (await copy.exists()) await copy.delete();
    }
  }

  static PageInfo _infoOf(String id, DatabaseFile file) {
    final page = file.pubMagicMetadata.page!;
    return PageInfo(
      id: id,
      title: file.displayName == _untitled ? '' : file.displayName,
      icon: file.pageIcon,
      cover: page['cover'] as String? ?? '',
      isTable: file.isTablePage,
      parent: file.parentPage,
      words: page['words'] as String? ?? '',
      changed: DateTime.fromMillisecondsSinceEpoch(
        page['changed'] as int? ?? (file.updationTime ?? 0) ~/ 1000,
      ),
      files: {...?(page['files'] as List?)?.cast<int>()},
      file: file,
      isWaiting: false,
    );
  }

  static PageInfo _draftInfo(_Draft draft, DatabaseFile? file) => PageInfo(
    id: draft.content.id,
    title: draft.content.title,
    icon: draft.content.icon,
    cover: draft.content.cover,
    isTable: draft.content.table != null,
    parent: draft.parent,
    words: draft.content.words(),
    changed: draft.changed,
    files: draft.content.files,
    file: file,
    isWaiting: true,
  );

  static const _untitled = 'Untitled';

  /// The content of a page: what is on the phone if there is something newer, or else the backup.
  Future<PageContent> open(String id) async {
    if (_drafts[id] case final draft?) return draft.content;
    final file = _pages[id]?.file;
    if (file == null) throw StateError('This page is gone.');
    final info = _pages[id]!;
    final kept = await _readCopy(info);
    final content = kept ?? await openFile(file);
    if (kept == null) unawaited(_keepCopy(info, content));
    // It can be renamed without opening it.
    final title = info.title;
    return title == content.title ? content : content.copyWith(title: title);
  }

  static Future<PageContent> openFile(DatabaseFile file) async {
    final document = StoredDocument(file);
    try {
      return PageContent.decode(await document.original());
    } finally {
      document.close();
    }
  }

  PageState stateOf(String id) => _unsaved.contains(id)
      ? PageState.unsaved
      : _uploads.containsKey(id) || _draftTimers.containsKey(id)
      ? PageState.saving
      : _drafts.containsKey(id)
      ? PageState.waiting
      : PageState.saved;

  /// Keeps [content], and uploads it when nothing was changed for a while. [parent] and [folder]
  /// are only used for a new page.
  void save(PageContent content, {String? parent, Collection? folder}) {
    final id = content.id;
    final existing = _drafts[id];
    if (existing != null) {
      existing
        ..content = content
        ..changed = DateTime.now();
    } else {
      final info = _pages[id];
      _drafts[id] = _Draft(
        content: content,
        parent: info?.parent ?? parent,
        folder: folder?.id,
        file: info?.file?.uploadedFileID,
        changed: DateTime.now(),
      );
    }
    _pages[id] = _draftInfo(_drafts[id]!, _pages[id]?.file);
    _draftTimers[id] ??= Timer(_draftRest, () {
      _draftTimers.remove(id);
      unawaited(_writeDraft(id));
    });
    _uploadTimers[id]?.cancel();
    _uploadTimers[id] = Timer(_rest, () => unawaited(upload(id)));
    notifyListeners();
  }

  /// Uploads a page now. Does nothing if there is nothing new.
  Future<void> upload(String id) async {
    _uploadTimers.remove(id)?.cancel();
    if (_draftTimers.remove(id) case final timer?) {
      timer.cancel();
      await _writeDraft(id);
    }
    if (!_drafts.containsKey(id)) return;
    if (_uploads[id] case final running?) {
      await running;
      return upload(id);
    }
    final running = _upload(id);
    _uploads[id] = running;
    notifyListeners();
    try {
      await running;
    } finally {
      unawaited(_uploads.remove(id));
      notifyListeners();
    }
  }

  // The in-memory list omits unreadable records and interrupted .new files.
  // Only a verified upload moves a draft out of this directory.
  Future<bool> hasLocalDrafts() async {
    if (_drafts.isNotEmpty || _uploads.isNotEmpty) return true;
    await Future.wait(_writes.values.toList());
    final folder = await _draftFolder();
    await folder.create(recursive: true);
    final empty = await folder.list(followLinks: false).isEmpty;
    return !empty || _drafts.isNotEmpty || _uploads.isNotEmpty;
  }

  int get pendingDraftCount => _drafts.length;

  Future<void> uploadAll() async {
    for (final id in [..._drafts.keys]) {
      await upload(id);
    }
  }

  Future<void> _upload(String id) async {
    final draft = _drafts[id]!;
    final changed = draft.changed;
    final content = draft.content;
    final title = content.title.trim().isEmpty
        ? _untitled
        : content.title.trim();
    final copy = File(newUploadPath('page.json'));
    try {
      await copy.parent.create(recursive: true);
      await copy.writeAsBytes(content.encode());
      final metadata = {
        pageKey: {
          'kind': 'page',
          'id': id,
          'parent': ?draft.parent,
          if (content.icon.isNotEmpty) 'icon': content.icon,
          if (content.cover.isNotEmpty) 'cover': content.cover,
          if (content.table != null) 'table': true,
          'words': content.words(),
          if (content.files.isNotEmpty) 'files': content.files.toList(),
          'changed': changed.millisecondsSinceEpoch,
        },
      };
      final known = draft.file == null
          ? null
          : await VaultDB.instance.getFile(draft.file!);
      if (known == null) {
        final file = await FileUploader.instance.upload(
          copy,
          await _folderFor(draft),
          fileName: title,
          metadata: metadata,
        );
        draft.file = file.uploadedFileID;
      } else {
        await FileUploader.instance.replace(
          known,
          copy,
          metadata: {...metadata, editNameKey: title},
          wantsPreview: false,
        );
      }
      if (identical(_drafts[id], draft) && draft.changed == changed) {
        _drafts.remove(id);
        await _deleteDraft(id, isUploaded: true);
      } else {
        await _writeDraft(id);
      }
      await CollectionService.instance.sync();
      await refresh();
      _retry?.cancel();
    } catch (e, s) {
      _logger.warning('A page waits on this phone', e, s);
      // Without internet for example. It is safe here, and tried again.
      _retry?.cancel();
      _retry = Timer(const Duration(seconds: 45), () => unawaited(uploadAll()));
    } finally {
      await deleteWorkingCopy(copy);
    }
  }

  Future<Collection> _folderFor(_Draft draft) async {
    final service = CollectionService.instance;
    if (draft.folder case final id?) {
      final folder = await service.getCollectionByID(id);
      if (folder != null && !folder.isDeleted) return folder;
    }
    if (_pages[draft.parent]?.file case final parent?) {
      if (await _folderOf(parent) case final folder?) return folder;
    }
    return service.getOrCreateUncategorizedCollection();
  }

  static Future<Collection?> _folderOf(DatabaseFile file) async {
    for (final folder in await CollectionService.instance.getCollectionsForFile(
      file,
    )) {
      if (folder.type != CollectionType.favorites && !folder.isDeleted) {
        return folder;
      }
    }
    return null;
  }

  // Drafts on the phone

  Future<Directory> _draftFolder() async => Directory(
    p.join((await getApplicationSupportDirectory()).path, 'page_drafts'),
  );

  Future<void> _writeDraft(String id) {
    // One after the other, so that an older one never comes last
    final next = (_writes[id] ?? Future.value()).then((_) async {
      final draft = _drafts[id];
      if (draft == null) return;
      final folder = await _draftFolder();
      await folder.create(recursive: true);
      await _seal(draft, File(p.join(folder.path, id)));
      _unsaved.remove(id);
      notifyListeners();
    });
    return _writes[id] = next.catchError((Object e, StackTrace s) {
      if (_drafts.containsKey(id)) {
        _unsaved.add(id);
        _draftTimers[id] ??= Timer(const Duration(seconds: 30), () {
          _draftTimers.remove(id);
          unawaited(_writeDraft(id));
        });
        notifyListeners();
      }
      _logger.severe('Could not keep a page on this phone', e, s);
    });
  }

  /// What was uploaded stays as a copy, see [_copyFolder].
  Future<void> _deleteDraft(String id, {bool isUploaded = false}) async {
    await _writes[id];
    _unsaved.remove(id);
    _draftTimers.remove(id)?.cancel();
    unawaited(_writes.remove(id));
    final file = File(p.join((await _draftFolder()).path, id));
    final copies = await _copyFolder();
    if (!await file.exists()) return;
    if (!isUploaded) {
      final copy = File(p.join(copies.path, id));
      if (await copy.exists()) await copy.delete();
      await file.delete();
      return;
    }
    await copies.create(recursive: true);
    await file.rename(p.join(copies.path, id));
  }

  /// Copies of pages as they are in the backup, encrypted like drafts. They are small, and with them
  /// pages open at once and without the internet, like notes.
  Future<Directory> _copyFolder() async => Directory(
    p.join((await getApplicationSupportDirectory()).path, 'page_copies'),
  );

  Future<PageContent?> _readCopy(PageInfo info) async {
    try {
      final file = File(p.join((await _copyFolder()).path, info.id));
      if (!await file.exists()) return null;
      final copy = _unseal(await file.readAsBytes());
      // Another phone may have changed the page since.
      return copy.changed.millisecondsSinceEpoch ==
              info.changed.millisecondsSinceEpoch
          ? copy.content
          : null;
    } catch (e, s) {
      _logger.warning('Could not read the copy of a page', e, s);
      return null;
    }
  }

  Future<void> _keepCopy(PageInfo info, PageContent content) async {
    try {
      final folder = await _copyFolder();
      await folder.create(recursive: true);
      await _seal(
        _Draft(
          content: content,
          parent: info.parent,
          folder: null,
          file: info.file?.uploadedFileID,
          changed: info.changed,
        ),
        File(p.join(folder.path, info.id)),
      );
    } catch (e, s) {
      _logger.warning('Could not keep a copy of a page', e, s);
    }
  }

  static Future<void> _seal(_Draft draft, File target) async {
    final key = Configuration.instance.getKey();
    if (key == null) throw StateError('Draft key unavailable');
    final sealed = CryptoUtil.encryptSync(
      utf8.encode(jsonEncode(draft.toJson())),
      key,
    );
    final copy = File('${target.path}.new');
    // Never truncate a pre-existing incomplete save after a crash.
    final bytes = [...sealed.nonce!, ...sealed.encryptedData!];
    await copy.create(exclusive: true);
    try {
      await copy.writeAsBytes(bytes, flush: true);
    } on FileSystemException {
      // Only discard a truncated scratch file created by this attempt.
      // Keep complete ciphertext if the flush or the later rename failed.
      if (await copy.length() < bytes.length) await copy.delete();
      rethrow;
    }
    await copy.rename(target.path);
  }

  static _Draft _unseal(Uint8List bytes) => _Draft.fromJson(
    jsonDecode(
          utf8.decode(
            CryptoUtil.decryptSync(
              Uint8List.sublistView(bytes, _nonceLength),
              Configuration.instance.getKey()!,
              Uint8List.sublistView(bytes, 0, _nonceLength),
            ),
          ),
        )
        as Map<String, dynamic>,
  );

  Future<void> _readDrafts() async {
    final folder = await _draftFolder();
    final key = Configuration.instance.getKey();
    if (key == null || !await folder.exists()) return;
    await for (final entity in folder.list(followLinks: false)) {
      if (entity is! File) continue;
      try {
        final draft = _unseal(await entity.readAsBytes());
        final name = p.basename(entity.path);
        if (name == '${draft.content.id}.new') {
          // Power loss between flush and rename. Only promote a complete
          // authenticated first save, never overwrite a competing version.
          final destination = p.join(folder.path, draft.content.id);
          if (p.basename(destination) != draft.content.id ||
              await FileSystemEntity.type(destination, followLinks: false) !=
                  FileSystemEntityType.notFound) {
            continue;
          }
          await entity.rename(destination);
        } else if (name != draft.content.id) {
          continue;
        }
        _drafts[draft.content.id] = draft;
      } catch (e, s) {
        _logger.warning('Could not read a page on this phone', e, s);
      }
    }
  }

  static const _nonceLength = 24;

  // What else can be done with pages

  /// Leaves nothing of a new page that nobody wrote anything in.
  Future<void> forget(String id) async {
    _uploadTimers.remove(id)?.cancel();
    _draftTimers.remove(id)?.cancel();
    if (_drafts.remove(id) != null) await _deleteDraft(id);
    if (_pages[id]?.file == null) _pages.remove(id);
    notifyListeners();
  }

  /// Moves a page to the trash, with all pages and pictures in it.
  Future<List<DatabaseFile>> trash(String id) async {
    final ids = branch(id);
    final files = [
      for (final file in await VaultDB.instance.getAllFiles())
        if (ids.contains(file.pageID) ||
            file.isPagePart && ids.contains(file.parentPage))
          file,
    ];
    for (final id in ids) {
      await _uploads[id];
      _uploadTimers.remove(id)?.cancel();
      _draftTimers.remove(id)?.cancel();
      if (_drafts.remove(id) != null) await _deleteDraft(id);
      _pages.remove(id);
    }
    notifyListeners();
    await _trashFiles(files);
    return files;
  }

  Future<void> _trashFiles(List<DatabaseFile> files) async {
    final service = CollectionService.instance;
    final done = <int>{};
    for (final file in files) {
      if (!done.add(file.uploadedFileID!)) continue;
      final folders = await service.getCollectionsForFile(file);
      if (folders.isEmpty) continue;
      await service.trashFile(file, folders.first, runSync: false);
    }
    if (done.isEmpty) return;
    await TrashService.instance.syncTrash();
    await service.sync();
    await refresh();
  }

  /// Pictures that were taken out of a page, and are in no other.
  Future<void> trashUnused(String id) async {
    final page = _pages[id];
    if (page == null || _drafts.containsKey(id)) return;
    final used = {for (final page in _pages.values) ...page.files};
    await _trashFiles([
      for (final file in await VaultDB.instance.getAllFiles())
        if (file.isPagePart &&
            file.parentPage == id &&
            !used.contains(file.uploadedFileID))
          file,
    ]);
  }

  /// Puts a page into another one, or out of all for null.
  Future<void> move(String id, String? parent) async {
    if (parent != null && branch(id).contains(parent)) return;
    final page = _pages[id];
    if (page == null) return;
    if (_drafts[id] case final draft?) {
      draft
        ..parent = parent
        ..changed = DateTime.now();
      _pages[id] = _draftInfo(draft, page.file);
      await _writeDraft(id);
      notifyListeners();
      return upload(id);
    }
    final file = await VaultDB.instance.getFile(page.file!.uploadedFileID!);
    if (file == null) return;
    final isDone = await MetadataUpdaterService.instance.updateFileMetadata(
      file,
      {
        pageKey: {...file.pubMagicMetadata.page!, 'parent': parent}
          ..removeWhere((_, value) => value == null),
      },
    );
    if (!isDone) throw Exception('The page could not be moved.');
    await refresh();
  }

  Future<PageContent> duplicate(String id) async {
    final content = (await open(id)).duplicate();
    final file = _pages[id]?.file;
    save(
      content,
      parent: _pages[id]?.parent,
      folder: file == null ? null : await _folderOf(file),
    );
    unawaited(upload(content.id));
    return content;
  }

  Future<void> setFavorite(String id, bool isFavorite) async {
    if (_pages[id]?.file == null) await upload(id);
    final file = _pages[id]?.file;
    if (file == null) throw Exception('The page has to be uploaded first.');
    isFavorite
        ? await FavoritesService.instance.addToFavorites(file)
        : await FavoritesService.instance.removeFromFavorites(file);
    await CollectionService.instance.sync();
    await refresh();
  }

  /// Uploads a picture for a page, and returns its ID.
  Future<DatabaseFile> addPicture(
    File picture,
    String page, {
    String? name,
  }) async {
    final file = _pages[page]?.file;
    final folder =
        (file == null ? null : await _folderOf(file)) ??
        await CollectionService.instance.getOrCreateUncategorizedCollection();
    final added = await FileUploader.instance.upload(
      picture,
      folder,
      fileName: name,
      metadata: {
        pageKey: {'kind': 'part', 'parent': page},
      },
    );
    await CollectionService.instance.sync();
    return added;
  }

  /// A new page with [table] and [title], with nothing uploaded yet.
  static PageContent fresh({String title = '', bool isTable = false}) =>
      PageContent(title: title, table: isTable ? SmartTable.fresh() : null);
}
