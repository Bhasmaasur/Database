import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:database/pages/model/block.dart';
import 'package:database/pages/model/smart_table.dart';
import 'package:database/pages/page_store.dart';
import 'package:database/pages/ui/block_menu.dart';
import 'package:database/pages/ui/editor_session.dart';
import 'package:database/pages/ui/page_screen.dart';
import 'package:database/services/db/vault_db.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/ui/tools/file_picker_page.dart';
import 'package:database/ui/tools/tool_file.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:database/utils/file_util.dart';
import 'package:database/utils/safe_links.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vault_ui/utils/toast_util.dart';

/// What the blocks of the page with the ID [page] can do in this app.
class StoreHost implements PageHost {
  const StoreHost(this.page);

  final String page;

  static final _store = PageStore.instance;

  @override
  ({String name, String icon})? pageName(String id) =>
      switch (_store.page(id)) {
        final page? => (name: page.name, icon: page.icon),
        null => null,
      };

  @override
  List<({String id, String name, String icon})> findPages(String words) {
    final query = words.trim().toLowerCase();
    return [
      for (final other in _store.pages)
        if (other.id != page && other.name.toLowerCase().contains(query))
          (id: other.id, name: other.name, icon: other.icon),
    ].take(8).toList();
  }

  @override
  Future<void> openPage(BuildContext context, String page) =>
      openPageScreen(context, page);

  @override
  Future<bool> releasePages(BuildContext context, List<String> pages) async {
    final inside = [
      for (final id in pages)
        if (_store.page(id)?.parent == page) id,
    ];
    if (inside.isEmpty) return true;
    final names = inside.length == 1
        ? '“${_store.page(inside.single)!.name}”'
        : '${inside.length} pages';
    final trashes = await showBottomSheetComponent<bool>(
      context: context,
      builder: (context) => BottomSheetComponent(
        title: 'Delete $names too?',
        message:
            'What is in the trash can be restored for 30 days. If you keep '
            '${inside.length == 1 ? 'it, it becomes a page' : 'them, they become pages'} '
            'outside of this one.',
        actions: [
          ButtonComponent(
            label: 'Move to trash',
            variant: ButtonComponentVariant.critical,
            shouldSurfaceExecutionStates: false,
            onTap: () => Navigator.of(context).pop(true),
          ),
          ButtonComponent(
            label: 'Keep',
            variant: ButtonComponentVariant.secondary,
            shouldSurfaceExecutionStates: false,
            onTap: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
    if (trashes == null || !context.mounted) return false;
    final isDone = await runJob(context, 'Working…', (_) async {
      for (final id in inside) {
        await (trashes ? _store.trash(id) : _store.move(id, null));
      }
      return true;
    });
    return isDone ?? false;
  }

  @override
  Future<void> openLink(BuildContext context, String link) async {
    if (link.startsWith('page:')) return openPage(context, link.substring(5));
    final address = Uri.tryParse(link);
    if (address == null ||
        !const {'http', 'https', 'mailto', 'tel'}.contains(address.scheme)) {
      return showToast(context, 'This link cannot be opened');
    }
    final target = const {'mailto', 'tel'}.contains(address.scheme)
        ? address
        : await confirmSecureLink(context, address);
    if (target == null || !context.mounted) return;
    final isOpen = await launchUrl(
      target,
      mode: LaunchMode.externalApplication,
    ).catchError((_) => false);
    if (!isOpen && context.mounted) {
      showToast(context, 'No app can open this link');
    }
  }

  @override
  Future<void> openFile(BuildContext context, Block block) async {
    final file = switch (block.count('file')) {
      final id? => await VaultDB.instance.getFile(id),
      null => null,
    };
    if (!context.mounted) return;
    if (file == null) {
      return showToast(context, 'This file is not here any more');
    }
    await FileUtil.openFile(context, file);
  }

  @override
  Listenable get news => _store;

  @override
  Future<SmartTable>? tableIn(String page) {
    final info = _store.page(page);
    if (info == null || !info.isTable) return null;
    final (changed, known) = _tables[page] ?? (null, null);
    if (changed == info.changed) return known;
    final table = _store.open(page).then((content) => content.table!);
    // Asked for again the next time
    table.ignore();
    unawaited(table.then<void>((_) {}, onError: (_) => _tables.remove(page)));
    _tables[page] = (info.changed, table);
    return table;
  }

  static final Map<String, (DateTime, Future<SmartTable>)> _tables = {};

  @override
  Future<List<Block>> makeBlocks(
    BuildContext context,
    BlockType type, {
    bool isSmartTable = false,
  }) async {
    switch (type) {
      case BlockType.page:
        final child = PageStore.fresh(isTable: isSmartTable);
        _store.save(child, parent: page);
        // Once the link to it is there
        Timer.run(() {
          if (context.mounted) unawaited(openPageScreen(context, child.id));
        });
        return [
          Block(type: BlockType.page, data: {'page': child.id}),
        ];
      case BlockType.image || BlockType.file:
        final isImage = type == BlockType.image;
        final files = await pickToolFiles(
          context,
          title: isImage ? 'Add images' : 'Add files',
          kinds: isImage ? imageKinds : const {},
          kindName: isImage ? 'images' : 'files',
          many: true,
        );
        if (files.isEmpty || !context.mounted) return const [];
        final blocks = <Block>[];
        for (final file in files) {
          final added = await store(context, file);
          if (added == null) break;
          blocks.add(
            Block(
              type: type,
              data: {
                'file': added.uploadedFileID,
                'name': file.name,
                'size': ?added.fileSize,
              },
            ),
          );
          if (!context.mounted) break;
        }
        return blocks;
      case BlockType.bookmark:
        final url = await askForLink(context, title: 'Web bookmark');
        if (url == null || url.isEmpty) return const [];
        final title = await titleOf(url);
        return [
          Block(type: BlockType.bookmark, data: {'url': url, 'title': ?title}),
        ];
      default:
        return [Block(type: type)];
    }
  }

  /// The file as it is in the vault. One from the phone is uploaded, and belongs to the page then.
  Future<DatabaseFile?> store(BuildContext context, ToolFile file) async {
    if (file.stored case final stored?) return stored;
    return runJob(
      context,
      'Uploading…',
      (_) async =>
          _store.addPicture(await file.content(), page, name: file.name),
    );
  }

  /// What a website calls itself, if it says so quickly.
  static Future<String?> titleOf(String url) async {
    final address = Uri.tryParse(url);
    if (address == null ||
        !address.isScheme('https') ||
        !isWebDestination(address)) {
      return null;
    }
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      return await () async {
        final request = await client.getUrl(address);
        request.followRedirects = false;
        request.headers.set(HttpHeaders.acceptHeader, 'text/html');
        final response = await request.close();
        if (response.statusCode != 200) return null;
        final html = StringBuffer();
        await for (final part in response.transform(
          const Utf8Decoder(allowMalformed: true),
        )) {
          html.write(part);
          if (html.length > 200000 || part.contains('</title>')) break;
        }
        final match = RegExp(
          r'<title[^>]*>([^<]{1,300})</title>',
          caseSensitive: false,
        ).firstMatch('$html');
        final title = match?[1]
            ?.replaceAll(RegExp(r'\s+'), ' ')
            .replaceAll('&amp;', '&')
            .replaceAll('&quot;', '"')
            .replaceAll('&#39;', "'")
            .replaceAll('&#x27;', "'")
            .replaceAll('&lt;', '<')
            .replaceAll('&gt;', '>')
            .trim();
        return title == null || title.isEmpty ? null : title;
      }().timeout(const Duration(seconds: 6));
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}
