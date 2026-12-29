import 'dart:async';

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:database/pages/model/block.dart';
import 'package:database/pages/model/styled_text.dart';
import 'package:database/pages/ui/editor_session.dart';
import 'package:database/pages/ui/page_style.dart';
import 'package:material_ui/material_ui.dart';

/// What a block can become or what can be added, with a sign and words to find it by.
class BlockChoice {
  const BlockChoice(
    this.type,
    this.icon,
    this.color,
    this.about,
    this.words, {
    this.isSmartTable = false,
  });

  final BlockType type;
  final List<List<dynamic>> icon;
  final Color Function(ColorTokens colors) color;
  final String about;
  final String words;

  /// A page too, but one that is a table.
  final bool isSmartTable;

  String get label => isSmartTable ? 'Smart table' : type.label;

  bool matches(String query) {
    final text = query.toLowerCase().trim();
    return text.isEmpty ||
        label.toLowerCase().contains(text) ||
        words.split(' ').any((word) => word.startsWith(text));
  }
}

Color _blue(ColorTokens colors) => colors.blue;
Color _green(ColorTokens colors) => colors.green;
Color _orange(ColorTokens colors) => colors.accentOrange;
Color _purple(ColorTokens colors) => colors.purple;
Color _teal(ColorTokens colors) => colors.accentTeal;
Color _red(ColorTokens colors) => colors.warning;

final blockChoices = [
  const BlockChoice(
    BlockType.text,
    HugeIcons.strokeRoundedText,
    _blue,
    'Just write',
    'plain paragraph',
  ),
  const BlockChoice(
    BlockType.heading1,
    HugeIcons.strokeRoundedHeading01,
    _blue,
    'Large',
    'h1 title #',
  ),
  const BlockChoice(
    BlockType.heading2,
    HugeIcons.strokeRoundedHeading02,
    _blue,
    'Medium',
    'h2 subtitle ##',
  ),
  const BlockChoice(
    BlockType.heading3,
    HugeIcons.strokeRoundedHeading03,
    _blue,
    'Small',
    'h3 ###',
  ),
  const BlockChoice(
    BlockType.todo,
    HugeIcons.strokeRoundedCheckmarkSquare01,
    _green,
    'Tick things off',
    'todo task check checkbox []',
  ),
  const BlockChoice(
    BlockType.bullet,
    HugeIcons.strokeRoundedLeftToRightListBullet,
    _orange,
    'A simple list',
    'bullet points -',
  ),
  const BlockChoice(
    BlockType.number,
    HugeIcons.strokeRoundedLeftToRightListNumber,
    _orange,
    'One after the other',
    'ordered 1.',
  ),
  const BlockChoice(
    BlockType.toggle,
    HugeIcons.strokeRoundedArrowRight01,
    _orange,
    'Hides what is in it',
    'toggle collapse hide >',
  ),
  const BlockChoice(
    BlockType.page,
    HugeIcons.strokeRoundedNote01,
    _purple,
    'A page in this one',
    'page subpage',
  ),
  const BlockChoice(
    BlockType.page,
    HugeIcons.strokeRoundedKanban,
    _purple,
    'Also a board or calendar',
    'database table board kanban calendar gallery smart tracker',
    isSmartTable: true,
  ),
  const BlockChoice(
    BlockType.callout,
    HugeIcons.strokeRoundedIdea01,
    _teal,
    'Stands out',
    'callout note tip important',
  ),
  const BlockChoice(
    BlockType.quote,
    HugeIcons.strokeRoundedQuoteDown,
    _teal,
    'Words of somebody',
    'quote citation',
  ),
  const BlockChoice(
    BlockType.divider,
    HugeIcons.strokeRoundedMinusSign,
    _teal,
    'A thin line',
    'divider line separator ---',
  ),
  const BlockChoice(
    BlockType.image,
    HugeIcons.strokeRoundedImage02,
    _green,
    'From this phone',
    'image picture photo',
  ),
  const BlockChoice(
    BlockType.file,
    HugeIcons.strokeRoundedAttachment01,
    _green,
    'From here or the phone',
    'file document pdf attachment video audio',
  ),
  const BlockChoice(
    BlockType.bookmark,
    HugeIcons.strokeRoundedLink04,
    _blue,
    'A link as a card',
    'web bookmark link url website',
  ),
  const BlockChoice(
    BlockType.table,
    HugeIcons.strokeRoundedGridTable,
    _purple,
    'Rows and columns',
    'table simple grid',
  ),
  const BlockChoice(
    BlockType.code,
    HugeIcons.strokeRoundedSourceCode,
    _red,
    'With its spaces',
    'code program ```',
  ),
  const BlockChoice(
    BlockType.contents,
    HugeIcons.strokeRoundedLeftToRightListDash,
    _red,
    'All headings',
    'table contents toc outline',
  ),
];

/// Lets the user choose a block. With [onlyText], those that text can become.
Future<BlockChoice?> chooseBlock(
  BuildContext context, {
  required String title,
  bool onlyText = false,
}) => showBottomSheetComponent<BlockChoice>(
  context: context,
  builder: (context) {
    final colors = context.componentColors;
    final choices = [
      for (final choice in blockChoices)
        if (!onlyText || choice.type.hasText) choice,
    ];
    return BottomSheetComponent(
      title: title,
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .58,
        ),
        child: GridView.builder(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisExtent: 60,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
          ),
          itemCount: choices.length,
          itemBuilder: (context, i) {
            final choice = choices[i];
            return LiquidPress(
              onTap: () => Navigator.of(context).pop(choice),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.fillLight,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  child: Row(
                    children: [
                      SymbolTile(
                        icon: choice.icon,
                        color: choice.color(colors),
                        size: 32,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              choice.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyles.miniBold.copyWith(
                                color: colors.textBase,
                                fontSize: 14,
                              ),
                            ),
                            Text(
                              choice.about,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyles.tiny.copyWith(
                                color: colors.textLight,
                                fontWeight: FontWeight.w400,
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
          },
        ),
      ),
    );
  },
);

/// A colour for text or for what is behind it, by the name of a [PageColor]. Null is no colour.
typedef ColorChoice = ({String? color, String? ground});

Future<ColorChoice?> chooseColor(
  BuildContext context,
  PageStyle style, {
  String? color,
  String? ground,
}) => showBottomSheetComponent<ColorChoice>(
  context: context,
  builder: (context) {
    final colors = context.componentColors;
    Widget grid({
      required String? selected,
      required Widget Function(PageColor? color) drop,
      required ColorChoice Function(PageColor? color) result,
    }) => GridView.count(
      crossAxisCount: 5,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 1.2,
      children: [
        for (final option in [null, ...PageColor.values])
          Semantics(
            button: true,
            selected: option?.name == selected,
            label: option?.label ?? 'No colour',
            child: LiquidPress(
              onTap: () => Navigator.of(context).pop(result(option)),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: option?.name == selected
                        ? colors.primary
                        : colors.textBase.withValues(alpha: .08),
                    width: option?.name == selected ? 2 : 1,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: drop(option),
                ),
              ),
            ),
          ),
      ],
    );
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: TextStyles.miniBold.copyWith(color: colors.textLight),
      ),
    );
    return BottomSheetComponent(
      title: 'Colour',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          label('Text'),
          grid(
            selected: color,
            result: (option) => (color: option?.name, ground: ground),
            drop: (option) => Center(
              child: Text(
                'A',
                style: TextStyles.h1.copyWith(
                  color: option == null ? colors.textBase : style.ink(option),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          label('Background'),
          grid(
            selected: ground,
            result: (option) => (color: color, ground: option?.name),
            drop: (option) => DecoratedBox(
              decoration: BoxDecoration(
                color: option == null ? null : style.ground(option),
                borderRadius: BorderRadius.circular(12),
              ),
              child: option == null
                  ? Center(
                      child: HugeIcon(
                        icon: HugeIcons.strokeRoundedCancel01,
                        size: 18,
                        color: colors.textLight,
                      ),
                    )
                  : null,
            ),
          ),
        ],
      ),
    );
  },
);

/// What can be done with one block, from the handle beside it.
Future<void> showBlockMenu(EditorSession session, String id) async {
  final context = session.pageContext;
  final editor = session.editor;
  final block = editor.block(id);
  if (block == null) return;
  final colors = context.componentColors;
  await showBottomSheetComponent<void>(
    context: context,
    builder: (sheet) {
      SettingsItem item(
        String title,
        List<List<dynamic>> icon,
        Color tint,
        FutureOr<void> Function() action, {
        bool isDangerous = false,
        bool showChevron = false,
      }) => SettingsItem(
        title: title,
        icon: icon,
        tint: tint,
        isDestructive: isDangerous,
        showChevron: showChevron,
        onTap: () {
          Navigator.of(sheet).pop();
          unawaited(Future.sync(action));
        },
      );
      return BottomSheetComponent(
        title: block.type.label,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MenuGroupComponent(
              items: [
                if (block.type.hasText)
                  item(
                    'Turn into',
                    HugeIcons.strokeRoundedArrowTurnBackward,
                    colors.primary,
                    () => turnBlocksInto(session, {id}),
                    showChevron: true,
                  ),
                item(
                  'Colour',
                  HugeIcons.strokeRoundedPaintBoard,
                  colors.purple,
                  () => colorBlocks(session, {id}),
                  showChevron: true,
                ),
                item(
                  'Duplicate',
                  HugeIcons.strokeRoundedCopy01,
                  colors.green,
                  () => editor.duplicate({id}),
                ),
                item(
                  'Copy',
                  HugeIcons.strokeRoundedClipboard,
                  colors.accentTeal,
                  () => session.copy({id}),
                ),
              ],
            ),
            const SizedBox(height: 12),
            MenuGroupComponent(
              items: [
                item(
                  'Move up',
                  HugeIcons.strokeRoundedArrowUp01,
                  colors.blue,
                  () => editor.moveBy({id}, isUp: true),
                ),
                item(
                  'Move down',
                  HugeIcons.strokeRoundedArrowDown01,
                  colors.blue,
                  () => editor.moveBy({id}, isUp: false),
                ),
                item(
                  'Select more blocks',
                  HugeIcons.strokeRoundedCheckmarkSquare01,
                  colors.accentOrange,
                  () => editor.select({id}),
                ),
                item(
                  'Delete',
                  HugeIcons.strokeRoundedDelete02,
                  colors.warning,
                  () => session.delete({id}),
                  isDangerous: true,
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
}

Future<void> turnBlocksInto(EditorSession session, Set<String> ids) async {
  final choice = await chooseBlock(
    session.pageContext,
    title: 'Turn into',
    onlyText: true,
  );
  if (choice != null) session.editor.turnInto(ids, choice.type);
}

Future<void> colorBlocks(EditorSession session, Set<String> ids) async {
  final block = session.editor.block(ids.firstOrNull);
  final choice = await chooseColor(
    session.pageContext,
    session.style,
    color: block?.color,
    ground: block?.ground,
  );
  if (choice == null) return;
  session.editor.color(ids, color: choice.color, ground: choice.ground);
}

/// Asks for an address. Returns an empty text to take a link away, and null if nothing changes.
Future<String?> askForLink(
  BuildContext context, {
  String? link,
  String title = 'Link',
}) => showBottomSheetComponent<String>(
  context: context,
  builder: (_) => _LinkSheet(link: link, title: title),
);

class _LinkSheet extends StatefulWidget {
  const _LinkSheet({required this.link, required this.title});

  final String? link;
  final String title;

  @override
  State<_LinkSheet> createState() => _LinkSheetState();
}

class _LinkSheetState extends State<_LinkSheet> {
  late final _address = TextEditingController(text: widget.link);

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  void _done() {
    final text = _address.text.trim();
    if (text.isEmpty) return;
    Navigator.of(context).pop(
      text.contains(RegExp('^[a-z]+:', caseSensitive: false))
          ? text
          : text.contains('@') && !text.contains('/')
          ? 'mailto:$text'
          : 'https://$text',
    );
  }

  @override
  Widget build(BuildContext context) => BottomSheetComponent(
    title: widget.title,
    isKeyboardAware: true,
    content: TextInputComponent(
      controller: _address,
      hintText: 'Address',
      keyboardType: TextInputType.url,
      textInputAction: TextInputAction.done,
      autocorrect: false,
      autofocus: true,
      isClearable: true,
      onChanged: (_) => setState(() {}),
      onSubmit: (_) => _done(),
    ),
    actions: [
      ButtonComponent(
        label: 'Done',
        isDisabled: _address.text.trim().isEmpty,
        shouldSurfaceExecutionStates: false,
        onTap: _done,
      ),
      if (widget.link != null)
        ButtonComponent(
          label: 'Remove link',
          variant: ButtonComponentVariant.secondary,
          shouldSurfaceExecutionStates: false,
          onTap: () => Navigator.of(context).pop(''),
        ),
    ],
  );
}

/// Days that can be written into the text after `@`.
List<(String, String)> daysFor(String words) {
  final now = DateTime.now();
  final query = words.toLowerCase().trim();
  String show(DateTime day) =>
      '${day.day} ${_months[day.month - 1]} ${day.year}';
  return [
    for (final (name, day) in [
      ('Today', now),
      ('Tomorrow', DateTime(now.year, now.month, now.day + 1)),
      ('Yesterday', DateTime(now.year, now.month, now.day - 1)),
      ('Next week', DateTime(now.year, now.month, now.day + 7)),
    ])
      if (name.toLowerCase().startsWith(query)) (name, show(day)),
    if (query.isEmpty || 'now'.startsWith(query) || 'time'.startsWith(query))
      (
        'Now',
        '${show(now)}, ${'${now.hour}'.padLeft(2, '0')}:${'${now.minute}'.padLeft(2, '0')}',
      ),
  ];
}

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// How text that points to a page looks.
StyledText pageMention(String id, String name) =>
    StyledText([Run(name, Look(link: 'page:$id')), const Run(' ')]);
