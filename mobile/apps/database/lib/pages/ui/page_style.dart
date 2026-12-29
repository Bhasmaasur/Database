import 'package:dbui_components/dbui_components.dart';
import 'package:database/pages/model/block.dart';
import 'package:database/pages/model/page_content.dart';
import 'package:database/pages/model/styled_text.dart';
import 'package:material_ui/material_ui.dart';

/// How the text of a page looks on this screen.
@immutable
class PageStyle {
  const PageStyle({
    required this.colors,
    required this.isDark,
    this.font = PageFont.modern,
    this.isSmall = false,
  });

  factory PageStyle.of(BuildContext context, PageContent page) => PageStyle(
    colors: context.componentColors,
    isDark: Theme.of(context).brightness == Brightness.dark,
    font: page.font,
    isSmall: page.isSmall,
  );

  final ColorTokens colors;
  final bool isDark;
  final PageFont font;
  final bool isSmall;

  /// They come with the app: many phones do not give their own ones to an app.
  static const serif = 'PageSerif';
  static const mono = 'PageMono';
  static const package = 'dbui_components';

  TextStyle _in(PageFont font, TextStyle style) => switch (font) {
    PageFont.modern => style,
    PageFont.serif => _plain(style, serif, 1.03),
    // Its letters are wide.
    PageFont.mono => _plain(style, mono, .92),
  };

  static TextStyle _plain(TextStyle style, String family, double scale) =>
      TextStyle(
        fontFamily: family,
        package: package,
        fontSize: style.fontSize! * scale,
        height: style.height! / scale,
        fontWeight: style.fontWeight,
        color: style.color,
      );

  TextStyle get body => _in(
    font,
    TextStyles.body.copyWith(
      fontSize: isSmall ? 14.5 : 16.5,
      height: 1.45,
      color: colors.textBase,
    ),
  );

  TextStyle get title => _in(
    font,
    TextStyles.display1.copyWith(
      fontSize: isSmall ? 27 : 31,
      height: 1.18,
      color: colors.textBase,
    ),
  );

  TextStyle _heading(double size) => _in(
    font,
    TextStyles.display2.copyWith(
      fontSize: isSmall ? size - 2.5 : size,
      height: 1.28,
      color: colors.textBase,
    ),
  );

  TextStyle forBlock(Block block) {
    var style = switch (block.type) {
      BlockType.heading1 => _heading(26),
      BlockType.heading2 => _heading(21.5),
      BlockType.heading3 => _heading(18),
      BlockType.quote => body.copyWith(fontSize: isSmall ? 15 : 17),
      BlockType.code => _plain(
        body,
        mono,
        1,
      ).copyWith(fontSize: isSmall ? 12.5 : 13.5, height: 1.5),
      _ => body,
    };
    if (block.type == BlockType.todo && block.isChecked) {
      style = style.copyWith(
        color: colors.textLight,
        decoration: TextDecoration.lineThrough,
        decorationColor: colors.textLight,
      );
    }
    final color = PageColor.of(block.color);
    return color == null ? style : style.copyWith(color: ink(color));
  }

  /// The space above a block.
  static double gapAbove(BlockType type) => switch (type) {
    BlockType.heading1 => 20,
    BlockType.heading2 => 16,
    BlockType.heading3 => 12,
    BlockType.callout ||
    BlockType.code ||
    BlockType.image ||
    BlockType.file ||
    BlockType.bookmark ||
    BlockType.table => 6,
    _ => 0,
  };

  Color ink(PageColor color) => isDark
      ? Color.lerp(Color(color.ink), Colors.white, .28)!
      : Color(color.ink);

  Color ground(PageColor color) => isDark
      ? Color.alphaBlend(
          Color(color.ink).withValues(alpha: .30),
          colors.backgroundBase,
        )
      : Color(color.ground);

  /// How letters look that are drawn as [look].
  TextStyle span(Look look, TextStyle base) {
    final color = PageColor.of(look.color);
    final ground = PageColor.of(look.ground);
    final isLink = look.link != null;
    final decorations = [
      if (base.decoration case final decoration?
          when decoration != TextDecoration.none)
        decoration,
      if (look.underline || isLink) TextDecoration.underline,
      if (look.strike) TextDecoration.lineThrough,
    ];
    return TextStyle(
      fontWeight: look.bold ? FontWeight.w700 : null,
      fontStyle: look.italic ? FontStyle.italic : null,
      fontFamily: look.code ? mono : null,
      package: look.code ? package : null,
      fontSize: look.code ? base.fontSize! * .9 : null,
      letterSpacing: look.code ? 0 : null,
      color: color != null
          ? ink(color)
          : look.code
          ? ink(PageColor.red)
          : isLink
          ? colors.primary
          : null,
      backgroundColor: ground != null
          ? this.ground(ground)
          : look.code
          ? colors.textBase.withValues(alpha: .07)
          : null,
      decoration: decorations.isEmpty
          ? null
          : TextDecoration.combine(decorations),
      decorationColor: isLink
          ? (color == null ? colors.primary : ink(color)).withValues(alpha: .4)
          : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PageStyle &&
      other.colors == colors &&
      other.isDark == isDark &&
      other.font == font &&
      other.isSmall == isSmall;

  @override
  int get hashCode => Object.hash(colors, isDark, font, isSmall);
}
