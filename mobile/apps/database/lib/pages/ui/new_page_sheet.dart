import 'dart:async';
import 'dart:convert';

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:database/pages/model/markdown.dart';
import 'package:database/pages/model/page_content.dart';
import 'package:database/pages/page_store.dart';
import 'package:database/pages/templates.dart';
import 'package:database/pages/ui/icon_picker.dart';
import 'package:database/pages/ui/page_screen.dart';
import 'package:database/services/collections/models/collection.dart';
import 'package:database/ui/tools/file_picker_page.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

enum _Kind { page, table, template, import }

/// Offers an empty page, a smart table, the templates, and a file to make a page of.
Future<void> showNewPageSheet(
  BuildContext context, {
  String? parent,
  Collection? folder,
}) async {
  final chosen = await showBottomSheetComponent<_Kind>(
    context: context,
    builder: (_) => const _NewPageSheet(),
  );
  if (chosen == null || !context.mounted) return;
  final content = await switch (chosen) {
    _Kind.page => Future.value(PageStore.fresh()),
    _Kind.table => Future.value(PageStore.fresh(isTable: true)),
    _Kind.template => _template(context),
    _Kind.import => _import(context),
  };
  if (content == null || !context.mounted) return;
  await openNewPage(context, content: content, parent: parent, folder: folder);
}

Future<PageContent?> _template(BuildContext context) async {
  final template = await showBottomSheetComponent<PageTemplate>(
    context: context,
    builder: (_) => const _TemplateSheet(),
  );
  return template?.make();
}

const _textKinds = {'.md', '.markdown', '.txt', '.csv', '.tsv'};

Future<PageContent?> _import(BuildContext context) async {
  final files = await pickToolFiles(
    context,
    title: 'Import',
    kinds: _textKinds,
    kindName: 'Markdown, text or CSV files',
  );
  if (files.isEmpty || !context.mounted) return null;
  final file = files.single;
  return runJob(context, 'Reading…', (_) async {
    try {
      final bytes = await (await file.content()).readAsBytes();
      final text = utf8.decode(bytes, allowMalformed: true);
      return readPage(text, file.name);
    } finally {
      file.close();
    }
  });
}

/// A page out of a text file with the name [name].
PageContent readPage(String text, String name) {
  final title = p.basenameWithoutExtension(name);
  if (const {'.csv', '.tsv'}.contains(p.extension(name).toLowerCase())) {
    final table = Csv.toTable(text);
    if (table != null) return PageContent(title: title, table: table);
  }
  final blocks = Markdown.read(text.replaceFirst('\uFEFF', ''));
  // A heading at the start is the title.
  if (blocks.isNotEmpty &&
      blocks.first.type.headingLevel == 1 &&
      blocks.where((block) => block.type.headingLevel == 1).length == 1) {
    return PageContent(
      title: blocks.first.text.text,
      blocks: blocks.sublist(1),
    );
  }
  return PageContent(title: title, blocks: blocks);
}

class _NewPageSheet extends StatelessWidget {
  const _NewPageSheet();

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return BottomSheetComponent(
      title: 'New page',
      content: MenuGroupComponent(
        items: [
          SettingsItem(
            icon: HugeIcons.strokeRoundedNoteEdit,
            tint: colors.primary,
            title: 'Empty page',
            subtitle: 'Text, lists, pictures, files and more',
            onTap: () => Navigator.of(context).pop(_Kind.page),
          ),
          SettingsItem(
            icon: HugeIcons.strokeRoundedGridTable,
            tint: colors.purple,
            title: 'Smart table',
            subtitle: 'Also as a board, list, calendar or gallery',
            subtitleMaxLines: 2,
            onTap: () => Navigator.of(context).pop(_Kind.table),
          ),
          SettingsItem(
            icon: HugeIcons.strokeRoundedDashboardSquare01,
            tint: colors.accentOrange,
            title: 'Templates',
            subtitle: 'Tasks, expenses, travel plan and more',
            subtitleMaxLines: 2,
            onTap: () => Navigator.of(context).pop(_Kind.template),
          ),
          SettingsItem(
            icon: HugeIcons.strokeRoundedUpload01,
            tint: colors.green,
            title: 'Import',
            subtitle: 'Markdown, text or CSV, also from Notion',
            subtitleMaxLines: 2,
            onTap: () => Navigator.of(context).pop(_Kind.import),
          ),
        ],
      ),
    );
  }
}

class _TemplateSheet extends StatelessWidget {
  const _TemplateSheet();

  @override
  Widget build(BuildContext context) => BottomSheetComponent(
    title: 'Templates',
    content: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .68,
      ),
      child: SingleChildScrollView(
        child: _TemplateGrid(
          onChosen: (template) => Navigator.of(context).pop(template),
        ),
      ),
    ),
  );
}

class _TemplateGrid extends StatelessWidget {
  const _TemplateGrid({required this.onChosen});

  final ValueChanged<PageTemplate> onChosen;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final scale = MediaQuery.textScalerOf(context);
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 4),
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 128,
        mainAxisExtent: 78 + scale.scale(26),
        mainAxisSpacing: 8,
        crossAxisSpacing: 4,
      ),
      itemCount: pageTemplates.length,
      itemBuilder: (context, i) {
        final template = pageTemplates[i];
        return Semantics(
          button: true,
          hint: template.about,
          child: LiquidPress(
            onTap: () => onChosen(template),
            child: Column(
              children: [
                DecoratedBox(
                  decoration: ShapeDecoration(
                    shape: const RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.all(Radius.circular(19)),
                    ),
                    shadows: [
                      BoxShadow(
                        color: template.symbol.deep.withValues(alpha: .26),
                        blurRadius: 12,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: IconView(icon: template.icon, size: 66),
                ),
                const SizedBox(height: 8),
                Text(
                  template.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyles.mini.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: colors.textBase,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
