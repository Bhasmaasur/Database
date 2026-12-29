import 'dart:async';

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:vault_pure_utils/vault_pure_utils.dart';
import 'package:flutter/services.dart';
import 'package:database/pages/model/block.dart';
import 'package:database/pages/model/smart_table.dart';
import 'package:database/pages/ui/editor_session.dart';
import 'package:database/pages/ui/icon_picker.dart';
import 'package:database/pages/ui/page_style.dart';
import 'package:database/pages/ui/table_values.dart';
import 'package:database/services/db/vault_db.dart';
import 'package:database/services/documents/document.dart';
import 'package:database/utils/file_icon_utils.dart';
import 'package:material_ui/material_ui.dart';

/// Pictures of the vault by the ID of their file, for pages. The last ones are kept in memory.
class PagePictures {
  PagePictures._();

  static final Map<int, Future<Uint8List?>> _loading = {};

  static Future<Uint8List?> of(int file) {
    final known = _loading.remove(file);
    if (known != null) return _loading[file] = known;
    while (_loading.length > 24) {
      _loading.remove(_loading.keys.first);
    }
    return _loading[file] = _load(file);
  }

  static Future<Uint8List?> _load(int id) async {
    final file = await VaultDB.instance.getFile(id);
    if (file == null) return null;
    final document = StoredDocument(file);
    try {
      return await (document.hasViewCopy
          ? document.viewCopy()
          : document.original());
    } catch (_) {
      // Tried again the next time
      unawaited(_loading.remove(id));
      rethrow;
    } finally {
      document.close();
    }
  }

  /// The small picture that is there without the internet.
  static Future<Uint8List?> small(int id) async {
    final file = await VaultDB.instance.getFile(id);
    return file == null ? null : StoredDocument.decodePreview(file);
  }

  static void clear() => _loading.clear();
}

/// A picture of the vault: first the small one, then the real one.
class VaultPicture extends StatefulWidget {
  const VaultPicture({
    super.key,
    required this.file,
    this.fit = BoxFit.contain,
    this.placeholder,
  });

  final int file;
  final BoxFit fit;
  final Widget? placeholder;

  @override
  State<VaultPicture> createState() => _VaultPictureState();
}

class _VaultPictureState extends State<VaultPicture> {
  Uint8List? _small;
  Uint8List? _full;
  bool _isMissing = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(VaultPicture oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file == widget.file) return;
    _small = _full = null;
    _isMissing = false;
    unawaited(_load());
  }

  Future<void> _load() async {
    final file = widget.file;
    final small = await PagePictures.small(file);
    if (!mounted || file != widget.file) return;
    if (small != null) setState(() => _small = small);
    try {
      final full = await PagePictures.of(file);
      if (!mounted || file != widget.file) return;
      setState(() {
        _full = full;
        _isMissing = full == null;
      });
    } catch (_) {
      if (mounted) setState(() => _isMissing = _small == null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final bytes = _full ?? _small;
    if (bytes == null) {
      return widget.placeholder ??
          ColoredBox(
            color: colors.fillLight,
            child: SizedBox(
              height: 150,
              child: Center(
                child: _isMissing
                    ? Text(
                        'This picture could not be loaded',
                        style: TextStyles.mini.copyWith(
                          color: colors.textLight,
                        ),
                      )
                    : const LoadingComponent(),
              ),
            ),
          );
    }
    return Image.memory(
      bytes,
      fit: widget.fit,
      gaplessPlayback: true,
      width: double.infinity,
      errorBuilder: (_, _, _) => const SizedBox(height: 60),
    );
  }
}

/// What is behind the title of a page, or on top of its card.
class CoverView extends StatelessWidget {
  const CoverView({super.key, required this.cover});

  final String cover;

  @override
  Widget build(BuildContext context) {
    if (cover.startsWith('file:')) {
      final file = int.tryParse(cover.substring(5));
      if (file != null) {
        return VaultPicture(
          file: file,
          fit: BoxFit.cover,
          placeholder: ColoredBox(color: context.componentColors.fillDark),
        );
      }
    }
    final drawn = PageCover.values.asNameMap()[cover] ?? PageCover.mist;
    return CustomPaint(painter: CoverPainter(drawn), size: Size.infinite);
  }
}

class PictureBlock extends StatelessWidget {
  const PictureBlock({super.key, required this.session, required this.block});

  final EditorSession session;
  final Block block;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () => unawaited(session.host.openFile(context, block)),
    child: Semantics(
      image: true,
      label: block.word('name') ?? 'Image',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 520),
          child: VaultPicture(file: block.count('file') ?? -1),
        ),
      ),
    ),
  );
}

/// A row on a soft card, for files, links and pages.
class _CardRow extends StatelessWidget {
  const _CardRow({
    required this.style,
    required this.leading,
    required this.title,
    required this.onTap,
    this.subtitle,
  });

  final PageStyle style;
  final Widget leading;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => LiquidPress(
    onTap: onTap,
    growth: 2,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: style.colors.fillLight,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 11, 14, 11),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyles.bodyBold.copyWith(
                      color: style.colors.textBase,
                    ),
                  ),
                  if (subtitle case final subtitle?)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyles.mini.copyWith(
                        color: style.colors.textLight,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class FileBlock extends StatelessWidget {
  const FileBlock({super.key, required this.session, required this.block});

  final EditorSession session;
  final Block block;

  @override
  Widget build(BuildContext context) => _CardRow(
    style: session.style,
    leading: SizedBox.square(
      dimension: 38,
      child: FileIconUtils.getFileIcon(context, block.word('name') ?? ''),
    ),
    title: block.word('name') ?? 'File',
    subtitle: switch (block.count('size')) {
      final size? => formatBytes(size),
      null => null,
    },
    onTap: () => unawaited(session.host.openFile(context, block)),
  );
}

class BookmarkBlock extends StatelessWidget {
  const BookmarkBlock({super.key, required this.session, required this.block});

  final EditorSession session;
  final Block block;

  @override
  Widget build(BuildContext context) {
    final url = block.word('url') ?? '';
    final host = Uri.tryParse(url)?.host ?? '';
    return _CardRow(
      style: session.style,
      leading: SymbolTile(
        icon: HugeIcons.strokeRoundedLink04,
        color: session.style.colors.blue,
        size: 36,
      ),
      title: block.word('title') ?? (host.isEmpty ? url : host),
      subtitle: url.replaceFirst(RegExp('^https?://(www[.])?'), ''),
      onTap: () => unawaited(session.host.openLink(context, url)),
    );
  }
}

/// A link to a page, mostly to one that is in this one. Of a smart table, the first entries are
/// shown as well.
class PageLinkBlock extends StatelessWidget {
  const PageLinkBlock({super.key, required this.session, required this.block});

  final EditorSession session;
  final Block block;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session.host.news,
    builder: (context, _) {
      final id = block.word('page') ?? '';
      final page = session.host.pageName(id);
      final table = session.host.tableIn(id);
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: page == null
            ? null
            : () => unawaited(session.host.openPage(context, id)),
        child: Semantics(
          button: true,
          child: table == null
              ? _link(page)
              : _TablePreview(
                  session: session,
                  link: _link(page, isTable: true),
                  table: table,
                ),
        ),
      );
    },
  );

  Widget _link(({String name, String icon})? page, {bool isTable = false}) {
    final colors = session.style.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          PageIcon(icon: page?.icon ?? '', isTable: isTable, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              page?.name ?? 'This page is not here any more',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: session.style.body.copyWith(
                fontWeight: page == null ? null : FontWeight.w600,
                color: page == null ? colors.textLight : null,
                decoration: page == null ? null : TextDecoration.underline,
                decorationColor: colors.textBase.withValues(alpha: .22),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TablePreview extends StatelessWidget {
  const _TablePreview({
    required this.session,
    required this.link,
    required this.table,
  });

  final EditorSession session;
  final Widget link;
  final Future<SmartTable> table;

  static const _rows = 5;

  @override
  Widget build(BuildContext context) {
    final colors = session.style.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.fillLight,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            link,
            FutureBuilder(
              future: table,
              builder: (context, snapshot) {
                final table = snapshot.data;
                if (table == null) return const SizedBox(height: 8);
                final layout = table.layouts.first;
                final entries = table.shown(layout);
                final fields = [
                  for (final field in table.fields)
                    if (!layout.hidden.contains(field.id)) field,
                ].take(2).toList();
                if (entries.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      'No entries yet',
                      style: TextStyles.mini.copyWith(color: colors.textLight),
                    ),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final entry in entries.take(_rows))
                      Container(
                        height: 36,
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(
                              color: colors.textBase.withValues(alpha: .08),
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 5,
                              child: Text.rich(
                                namedSpan(entry.icon, entry.name, size: 14.5),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyles.body.copyWith(
                                  fontSize: 14.5,
                                  color: colors.textBase,
                                ),
                              ),
                            ),
                            for (final field in fields) ...[
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 3,
                                child: Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: valueView(
                                    context,
                                    field,
                                    entry,
                                    size: 13,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    if (entries.length > _rows)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '${entries.length - _rows} more',
                          style: TextStyles.mini.copyWith(
                            color: colors.textLight,
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// The headings of the page. Tapping one goes there.
class ContentsBlock extends StatelessWidget {
  const ContentsBlock({super.key, required this.session});

  final EditorSession session;

  @override
  Widget build(BuildContext context) {
    final style = session.style;
    final headings = [
      for (final block in session.editor.blocks)
        if (block.type.isHeading && block.text.text.trim().isNotEmpty) block,
    ];
    if (headings.isEmpty) {
      return Text(
        'The headings of this page will be listed here',
        style: style.body.copyWith(color: style.colors.textLighter),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final heading in headings)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => session.goTo(heading.id),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                (heading.type.headingLevel - 1) * 18,
                4,
                0,
                4,
              ),
              child: Text(
                heading.text.text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style.body.copyWith(
                  color: style.colors.textLight,
                  decoration: TextDecoration.underline,
                  decorationColor: style.colors.textBase.withValues(alpha: .2),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
