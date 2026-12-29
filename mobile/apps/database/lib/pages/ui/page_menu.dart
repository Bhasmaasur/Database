import 'dart:async';

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:database/pages/model/page_content.dart';
import 'package:database/pages/page_export.dart';
import 'package:database/pages/page_store.dart';
import 'package:database/pages/ui/icon_picker.dart';
import 'package:database/ui/tools/result_page.dart';
import 'package:database/ui/tools/tool_file.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:database/utils/move_actions.dart';
import 'package:material_ui/material_ui.dart';

enum PageAction {
  favorite,
  icon,
  cover,
  style,
  lock,
  duplicate,
  move,
  export,
  info,
  delete,
}

Future<PageAction?> showPageMenu(
  BuildContext context, {
  required PageContent content,
  required PageInfo? info,
}) {
  final colors = context.componentColors;
  final isFavorite = info?.isFavorite ?? false;
  VaultPopupMenuOption<PageAction> option(
    PageAction action,
    String label,
    List<List<dynamic>> icon, {
    Color? color,
  }) => VaultPopupMenuOption(
    value: action,
    label: label,
    labelColor: color,
    leadingWidget: HugeIcon(icon: icon, size: 20, color: color),
  );
  return showVaultPopupMenu<PageAction>(
    context: context,
    menuWidth: 258,
    itemHeight: 45,
    options: [
      option(
        PageAction.favorite,
        isFavorite ? 'Not important' : 'Important',
        HugeIcons.strokeRoundedStar,
      ),
      if (!content.isLocked) ...[
        option(PageAction.icon, 'Icon', HugeIcons.strokeRoundedSmile),
        option(PageAction.cover, 'Cover', HugeIcons.strokeRoundedImage02),
        if (content.table == null)
          option(
            PageAction.style,
            'Text style',
            HugeIcons.strokeRoundedTextSquare,
          ),
      ],
      option(
        PageAction.lock,
        content.isLocked ? 'Unlock' : 'Lock',
        content.isLocked
            ? HugeIcons.strokeRoundedSquareUnlock02
            : HugeIcons.strokeRoundedSquareLock02,
      ),
      option(PageAction.duplicate, 'Duplicate', HugeIcons.strokeRoundedCopy01),
      option(PageAction.move, 'Move to', HugeIcons.strokeRoundedFolderTransfer),
      option(
        PageAction.export,
        'Share or export',
        HugeIcons.strokeRoundedShare03,
      ),
      option(
        PageAction.info,
        'About this page',
        HugeIcons.strokeRoundedInformationCircle,
      ),
      option(
        PageAction.delete,
        'Delete',
        HugeIcons.strokeRoundedDelete02,
        color: colors.warning,
      ),
    ],
  );
}

Future<void> showStyleSheet(
  BuildContext context, {
  required PageContent content,
  required ValueChanged<PageContent> onChanged,
}) => showBottomSheetComponent<void>(
  context: context,
  builder: (context) {
    var page = content;
    return StatefulBuilder(
      builder: (context, setState) {
        void change(PageContent next) {
          setState(() => page = next);
          onChanged(next);
        }

        return BottomSheetComponent(
          title: 'Text style',
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedComponent<PageFont>(
                segments: [
                  for (final font in PageFont.values) (font, font.label),
                ],
                selected: page.font,
                onChanged: (font) => change(page.copyWith(font: font)),
              ),
              const SizedBox(height: 14),
              MenuGroupComponent(
                items: [
                  SettingsItem(
                    title: 'Small text',
                    showChevron: false,
                    trailing: GlassSwitch(
                      value: page.isSmall,
                      onChanged: (value) =>
                          change(page.copyWith(isSmall: value)),
                    ),
                    onTap: () => change(page.copyWith(isSmall: !page.isSmall)),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  },
);

/// Asks for a folder or another page, and moves a page there.
Future<void> movePage(BuildContext context, String id) async {
  final store = PageStore.instance;
  final own = store.branch(id);
  final parent = store.page(store.page(id)?.parent)?.id;
  final chosen = await showBottomSheetComponent<_Target>(
    context: context,
    builder: (_) => _MoveSheet(
      pages: [
        for (final page in store.pages)
          if (!own.contains(page.id) && !page.isTable) page,
      ],
      parent: parent,
    ),
  );
  if (chosen == null || !context.mounted) return;
  if (!chosen.isFolder) {
    await runJob(context, 'Moving…', (_) => store.move(id, chosen.page));
    return;
  }
  // A page that was just written may not be anywhere yet.
  final file = await runJob(context, 'One moment…', (_) async {
    if (store.page(id)?.file == null) await store.upload(id);
    return store.page(id)?.file ??
        (throw Exception('The page has to be uploaded first.'));
  });
  if (file == null || !context.mounted) return;
  await MoveActions.moveFiles(
    context,
    [file],
    inner: parent == null
        ? null
        : (
            takeOut: () => store.move(id, null),
            putBack: () => store.move(id, parent),
          ),
  );
}

/// Another page, all pages for null, or a folder that is chosen next.
typedef _Target = ({bool isFolder, String? page});

class _MoveSheet extends StatefulWidget {
  const _MoveSheet({required this.pages, required this.parent});

  final List<PageInfo> pages;
  final String? parent;

  @override
  State<_MoveSheet> createState() => _MoveSheetState();
}

class _MoveSheetState extends State<_MoveSheet> {
  String _words = '';

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final pages = [
      for (final page in widget.pages)
        if (page.name.toLowerCase().contains(_words)) page,
    ];
    return BottomSheetComponent(
      title: 'Move to',
      isKeyboardAware: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextInputComponent(
            hintText: 'Search pages',
            autocorrect: false,
            isClearable: true,
            onChanged: (text) =>
                setState(() => _words = text.trim().toLowerCase()),
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .42,
            ),
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: [
                MenuGroupComponent(
                  items: [
                    if (_words.isEmpty)
                      SettingsItem(
                        icon: HugeIcons.strokeRoundedFolder01,
                        tint: colors.primary,
                        title: 'Folder',
                        subtitle: 'Choose a place on Home',
                        onTap: () => Navigator.of(
                          context,
                        ).pop((isFolder: true, page: null)),
                      ),
                    if (widget.parent != null)
                      SettingsItem(
                        icon: HugeIcons.strokeRoundedNotebook01,
                        tint: colors.primary,
                        title: 'All pages',
                        subtitle: 'Not in another page',
                        showChevron: false,
                        onTap: () => Navigator.of(
                          context,
                        ).pop((isFolder: false, page: null)),
                      ),
                    for (final page in pages)
                      MenuComponent(
                        title: page.name,
                        leading: PageIcon(icon: page.icon, size: 24),
                        trailing: page.id == widget.parent
                            ? Icon(Icons.check_rounded, color: colors.primary)
                            : null,
                        onTap: () => Navigator.of(
                          context,
                        ).pop((isFolder: false, page: page.id)),
                      ),
                  ],
                ),
                if (pages.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      'No other pages',
                      textAlign: TextAlign.center,
                      style: TextStyles.body.copyWith(color: colors.textLight),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Makes a file of the page. What happens with it is chosen on the next page.
Future<void> exportPage(BuildContext context, PageContent content) async {
  final format = await showBottomSheetComponent<PageFormat>(
    context: context,
    builder: (context) {
      final colors = context.componentColors;
      return BottomSheetComponent(
        title: 'Share or export',
        content: MenuGroupComponent(
          items: [
            for (final format in PageFormat.values)
              if (format != PageFormat.csv || content.table != null)
                SettingsItem(
                  icon: switch (format) {
                    PageFormat.pdf => HugeIcons.strokeRoundedFile01,
                    PageFormat.markdown => HugeIcons.strokeRoundedSourceCode,
                    PageFormat.csv => HugeIcons.strokeRoundedGridTable,
                  },
                  tint: switch (format) {
                    PageFormat.pdf => colors.warning,
                    PageFormat.markdown => colors.blue,
                    PageFormat.csv => colors.green,
                  },
                  title: format.label,
                  subtitle: format.about,
                  onTap: () => Navigator.of(context).pop(format),
                ),
          ],
        ),
      );
    },
  );
  if (format == null || !context.mounted) return;
  final file = await runJob(
    context,
    'Working…',
    (_) => PageExport.write(content, format),
  );
  if (file == null || !context.mounted) return;
  await showResults(context, [
    ToolResult(file, PageExport.nameOf(content, format)),
  ]);
}

Future<void> showPageInfo(
  BuildContext context,
  PageContent content,
  PageInfo? info,
) {
  final words = content
      .words(1 << 30)
      .split(RegExp(r'\s+'))
      .where((word) => word.contains(RegExp(r'[\p{L}\p{N}]', unicode: true)))
      .length;
  final letters = content.allBlocks.fold(
    0,
    (sum, block) => sum + block.text.length,
  );
  final changed = info?.changed;
  String two(int number) => '$number'.padLeft(2, '0');
  final minutes = (words / 200).ceil();
  return showBottomSheetComponent<void>(
    context: context,
    builder: (context) => BottomSheetComponent(
      title: 'About this page',
      content: MenuGroupComponent(
        dividerPadding: const EdgeInsetsDirectional.only(start: 16),
        items: [
          for (final (label, value) in [
            ('Words', '$words'),
            ('Letters', '$letters'),
            if (content.table case final table?)
              ('Entries', '${table.entries.length}'),
            ('Time to read', minutes <= 1 ? 'About 1 minute' : '$minutes min'),
            if (changed != null)
              (
                'Changed',
                '${two(changed.day)}.${two(changed.month)}.${changed.year}, '
                    '${two(changed.hour)}:${two(changed.minute)}',
              ),
            if (PageStore.instance.childrenOf(content.id) case final pages
                when pages.isNotEmpty)
              ('Pages in it', '${pages.length}'),
          ])
            SettingsItem(
              title: label,
              showChevron: false,
              trailing: Text(
                value,
                style: TextStyles.body.copyWith(
                  color: context.componentColors.textLight,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

Future<bool> confirmDeletingPage(BuildContext context, String id) async {
  final inside = PageStore.instance.branch(id).length - 1;
  return await showBottomSheetComponent<bool>(
        context: context,
        builder: (context) => BottomSheetComponent(
          title: 'Delete this page?',
          message: inside == 0
              ? 'It goes to the trash, where it can be restored for 30 days.'
              : 'It goes to the trash with ${inside == 1 ? 'the page' : 'the $inside pages'} '
                    'in it, and can be restored for 30 days.',
          actions: [
            ButtonComponent(
              label: 'Move to trash',
              variant: ButtonComponentVariant.critical,
              shouldSurfaceExecutionStates: false,
              onTap: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      ) ??
      false;
}
