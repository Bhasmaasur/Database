import 'dart:convert';

import 'package:dbui_components/dbui_components.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:database/pages/model/page_content.dart';
import 'package:database/pages/model/styled_text.dart';
import 'package:database/pages/ui/page_style.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final families = <String>{};

  setUpAll(() async {
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final entry in manifest.cast<Map<String, dynamic>>()) {
      families.add(entry['family'] as String);
      final loader = FontLoader(entry['family'] as String);
      for (final font in entry['fonts'] as List) {
        loader.addFont(rootBundle.load((font as Map)['asset'] as String));
      }
      await loader.load();
    }
  });

  testWidgets('every text style brings its own letters', (tester) async {
    late ColorTokens colors;
    await tester.pumpWidget(
      MaterialApp(
        theme: ComponentTheme.lightTheme(),
        home: Builder(
          builder: (context) {
            colors = context.componentColors;
            return const SizedBox();
          },
        ),
      ),
    );
    double width(TextStyle style, String text) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      return painter.width;
    }

    final seen = <double>{};
    for (final font in PageFont.values) {
      final style = PageStyle(colors: colors, isDark: false, font: font);
      for (final text in [
        style.body,
        style.title,
        style.body.merge(style.span(const Look(code: true), style.body)),
      ]) {
        // A phone would show its usual letters for a name that it does not know.
        expect(families, contains(text.fontFamily), reason: '$font');
      }
      seen.add(width(style.body.copyWith(fontSize: 100), 'wake up, India ₹'));
      final isEven =
          (width(style.body, 'iiiiii') - width(style.body, 'MMMMMM')).abs() < 1;
      expect(isEven, font == PageFont.mono, reason: '$font');
    }
    expect(seen.length, PageFont.values.length);
  });
}
