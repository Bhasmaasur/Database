import 'dart:math' as math;

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:database/pages/ui/emoji.dart';
import 'package:database/pages/ui/page_symbol.dart';
import 'package:material_ui/material_ui.dart';

/// Lets the user pick an icon for a page. Returns an empty text to take it away, and null if
/// nothing was picked.
Future<String?> pickIcon(BuildContext context, {bool canRemove = true}) =>
    showBottomSheetComponent<String>(
      context: context,
      builder: (_) => _IconSheet(canRemove: canRemove),
    );

class _IconSheet extends StatefulWidget {
  const _IconSheet({required this.canRemove});

  final bool canRemove;

  @override
  State<_IconSheet> createState() => _IconSheetState();
}

class _IconSheetState extends State<_IconSheet> {
  static final _all = [
    (
      'Symbols',
      [for (final symbol in PageSymbol.values) (symbol.id, symbol.words)],
    ),
    for (final (name, icons) in emojiGroups)
      (
        name,
        [
          for (final icon in icons.split('|'))
            (
              icon.substring(0, icon.indexOf(' ')),
              icon.substring(icon.indexOf(' ') + 1),
            ),
        ],
      ),
  ];

  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// The first emoji in what was typed, if it is no word.
  String? get _typed {
    final text = _search.text.trim();
    if (text.isEmpty) return null;
    final first = text.characters.first;
    return first.runes.any((rune) => rune > 0x2000) ? first : null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final words = _search.text.trim().toLowerCase();
    final typed = _typed;
    final groups = typed != null
        ? [
            ('Yours', [(typed, '')]),
          ]
        : [
            for (final (name, icons) in _all)
              (
                name,
                [
                  for (final icon in icons)
                    if (words.isEmpty ||
                        icon.$2
                            .split(' ')
                            .any((word) => word.startsWith(words)))
                      icon,
                ],
              ),
          ].where((group) => group.$2.isNotEmpty).toList();
    return BottomSheetComponent(
      title: 'Icon',
      isKeyboardAware: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextInputComponent(
            controller: _search,
            hintText: 'Search, or type any emoji',
            autocorrect: false,
            isClearable: true,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: math.min(330, MediaQuery.sizeOf(context).height * .38),
            child: groups.isEmpty
                ? Center(
                    child: Text(
                      'Nothing found',
                      style: TextStyles.body.copyWith(color: colors.textLight),
                    ),
                  )
                : CustomScrollView(
                    slivers: [
                      for (final (name, icons) in groups) ...[
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
                            child: Text(
                              name,
                              style: TextStyles.miniBold.copyWith(
                                color: colors.textLight,
                              ),
                            ),
                          ),
                        ),
                        SliverGrid.builder(
                          gridDelegate:
                              const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 46,
                              ),
                          itemCount: icons.length,
                          itemBuilder: (context, i) => Semantics(
                            button: true,
                            label: icons[i].$2,
                            child: LiquidPress(
                              onTap: () =>
                                  Navigator.of(context).pop(icons[i].$1),
                              child: Center(
                                child: IconView(icon: icons[i].$1, size: 32),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
      actions: [
        if (widget.canRemove)
          ButtonComponent(
            label: 'No icon',
            variant: ButtonComponentVariant.secondary,
            shouldSurfaceExecutionStates: false,
            onTap: () => Navigator.of(context).pop(''),
          ),
      ],
    );
  }
}

/// The covers that the app draws by itself.
enum PageCover {
  dawn([Color(0xFFFFB199), Color(0xFFFF6A88), Color(0xFF8E5BFF)]),
  sea([Color(0xFF9BE8FF), Color(0xFF2F9BFF), Color(0xFF1246C7)]),
  meadow([Color(0xFFE4F9A5), Color(0xFF62C96B), Color(0xFF158A7A)]),
  night([Color(0xFF7D86FF), Color(0xFF3B2F8F), Color(0xFF12123A)]),
  sand([Color(0xFFFFF0CF), Color(0xFFF6BE73), Color(0xFFD97D54)]),
  berry([Color(0xFFFFC6E7), Color(0xFFE24FA3), Color(0xFF7A1F8C)]),
  mist([Color(0xFFF6F8FC), Color(0xFFC8D3E6), Color(0xFF8DA0C0)]),
  coal([Color(0xFF6B6F7A), Color(0xFF33353D), Color(0xFF131418)]);

  const PageCover(this.colors);

  final List<Color> colors;
}

/// Soft lights in the colours of a cover, like light through glass.
class CoverPainter extends CustomPainter {
  const CoverPainter(this.cover);

  final PageCover cover;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final [light, middle, deep] = cover.colors;
    canvas
      ..save()
      ..clipRect(rect)
      ..drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [middle, deep],
          ).createShader(rect),
      );
    void glow(Alignment at, double radius, Color color) {
      final center = at.withinRect(rect);
      canvas.drawCircle(
        center,
        radius * size.longestSide,
        Paint()
          ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
              .createShader(
                Rect.fromCircle(
                  center: center,
                  radius: radius * size.longestSide,
                ),
              ),
      );
    }

    glow(const Alignment(-.9, -1.4), .62, light);
    glow(const Alignment(.75, 1.3), .5, middle);
    glow(const Alignment(.9, -1.2), .4, light.withValues(alpha: .7));
    canvas.restore();
  }

  @override
  bool shouldRepaint(CoverPainter oldDelegate) => oldDelegate.cover != cover;
}

/// Lets the user pick a cover. Returns its name, `picture` for one from the phone, an empty text to
/// take it away, and null if nothing was picked.
Future<String?> pickCover(BuildContext context, {required bool hasCover}) =>
    showBottomSheetComponent<String>(
      context: context,
      builder: (context) => BottomSheetComponent(
        title: 'Cover',
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 4,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.35,
              children: [
                for (final cover in PageCover.values)
                  Semantics(
                    button: true,
                    label: 'Cover ${cover.name}',
                    child: LiquidPress(
                      onTap: () => Navigator.of(context).pop(cover.name),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: CustomPaint(painter: CoverPainter(cover)),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            MenuGroupComponent(
              items: [
                SettingsItem(
                  icon: HugeIcons.strokeRoundedImage02,
                  tint: context.componentColors.green,
                  title: 'Picture from this phone',
                  onTap: () => Navigator.of(context).pop('picture'),
                ),
                if (hasCover)
                  SettingsItem(
                    icon: HugeIcons.strokeRoundedDelete02,
                    tint: context.componentColors.warning,
                    title: 'No cover',
                    showChevron: false,
                    onTap: () => Navigator.of(context).pop(''),
                  ),
              ],
            ),
          ],
        ),
      ),
    );

/// The icon of a page, or a sheet of paper if it has none.
class PageIcon extends StatelessWidget {
  const PageIcon({
    super.key,
    required this.icon,
    this.isTable = false,
    this.size = 22,
  });

  final String icon;
  final bool isTable;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size * 1.25,
    child: Center(
      child: icon.isEmpty
          ? HugeIcon(
              icon: isTable
                  ? HugeIcons.strokeRoundedGridTable
                  : HugeIcons.strokeRoundedNote01,
              size: size,
              color: context.componentColors.textLight,
              strokeWidth: 1.8,
            )
          : IconView(icon: icon, size: size * 1.18),
    ),
  );
}

/// One of the app's own symbols, or an emoji, in a square of [size].
class IconView extends StatelessWidget {
  const IconView({super.key, required this.icon, required this.size});

  final String icon;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: switch (PageSymbol.of(icon)) {
      final symbol? => RepaintBoundary(
        child: CustomPaint(painter: SymbolTilePainter(symbol)),
      ),
      null => FittedBox(
        child: Text(icon, style: const TextStyle(fontSize: 40, height: 1.15)),
      ),
    },
  );
}

/// The name of a page with its icon in front of it, in one line of text.
TextSpan namedSpan(String icon, String name, {required double size}) =>
    TextSpan(
      children: [
        if (icon.isNotEmpty)
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: EdgeInsetsDirectional.only(end: size * .35),
              child: IconView(icon: icon, size: size * 1.2),
            ),
          ),
        TextSpan(text: name.isEmpty ? 'Untitled' : name),
      ],
    );
