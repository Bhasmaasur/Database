@Timeout(Duration(minutes: 5))
library;

import 'dart:io';

import 'package:dbui_components/dbui_components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:database/main.dart' as app;
import 'package:database/services/app_colors.dart';
import 'package:database/ui/settings/pages/theme_settings_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../vault/fake_drive_app.dart';
import 'app_driver.dart';

/// Needs the same as drive_folder_test.dart.
void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('colours of the user', (tester) async {
    final phone = await AppDriver.start(tester);
    FakeDriveApp().install();
    Future<void> tap(Object what) => phone.tap(what, last: true);
    Finder swatch(ColorPart part, String name) =>
        find.byKey(ValueKey('${part.name} $name'));
    ThemeData theme() =>
        Theme.of(tester.element(find.byType(ThemeSettingsPage)));
    ColorTokens colors() => theme().extension<ComponentColorTokens>()!.colors;

    Future<void> open(ColorPart part) => tap(
      find.descendant(
        of: find.byType(SegmentedComponent<ColorPart>),
        matching: find.text(switch (part) {
          ColorPart.app => 'App',
          ColorPart.text => 'Text',
          ColorPart.background => 'Background',
        }),
      ),
    );

    Future<void> pick(ColorPart part, String name) async {
      await open(part);
      await tester.ensureVisible(swatch(part, name));
      await tester.tap(swatch(part, name));
      await phone.wait(700);
    }

    Future<void> openAppearance() async {
      await phone.openSettings();
      await tap('Appearance');
      await phone.see('Automatic');
    }

    /// The home screen, the menu, a folder and the sheets, in the colours that are picked now.
    Future<void> lookAround(String name) async {
      await phone.shot('${name}_appearance');
      await phone.back();
      await phone.shot('${name}_menu');
      await phone.back();
      await phone.wait(600);
      await phone.shot('${name}_home');
      await tap(find.byTooltip('Add item'));
      await phone.shot('${name}_add');
      await phone.back();
      await phone.wait(500);
      await tap('January.txt');
      await phone.shot('${name}_file');
      await phone.back();
      await phone.wait(500);
      await tester.longPress(find.text('January.txt').last);
      await phone.wait(700);
      await phone.shot('${name}_selected');
      await tap('Delete');
      await phone.shot('${name}_delete');
      await phone.back();
      await phone.wait(500);
      await phone.back();
      await phone.wait(500);
      await openAppearance();
    }

    app.main();
    await phone.shot('welcome');
    await phone.tap('Use Google Drive instead');
    await phone.tap('Choose folder', last: true);
    await phone.see('Set password');
    await phone.type(0, 'first password 1');
    await phone.type(1, 'first password 1');
    await phone.tap(find.widgetWithText(InkWell, 'Set password'), last: true);
    await phone.tap('Continue');
    await phone.see('Upload important files');
    await phone.shot('empty_home');
    final file = File('${phone.directory.path}/January.txt')
      ..writeAsStringSync('Paid.\n' * 100);
    pickNext([file]);
    await tap('Upload important files');
    await tap('Save');
    await phone.see('January');
    await tap(find.byTooltip('Add item'));
    await tap('New folder');
    await phone.type(-1, 'Bills');
    await tap('Create folder');
    await phone.see('Bills');

    await openAppearance();
    expect(find.text('Use the original colours'), findsNothing);
    await phone.shot('original_appearance');

    // Light ones
    await pick(ColorPart.app, '#17A34A');
    await pick(ColorPart.text, '#14532D');
    await pick(ColorPart.background, '#FFF3DB');
    expect(colors().primary, const Color(0xFF17A34A));
    expect(colors().textBase, const Color(0xFF14532D));
    expect(theme().scaffoldBackgroundColor, const Color(0xFFFFF3DB));
    await lookAround('green');

    // A dark background in the light theme. The dark green text would vanish on it.
    await pick(ColorPart.background, '#0F1B2D');
    expect(theme().brightness, Brightness.dark);
    expect(colors().textBase, isNot(const Color(0xFF14532D)));
    await open(ColorPart.text);
    expect(find.textContaining('a little lighter'), findsOneWidget);
    await phone.shot('dark_with_old_text');
    await pick(ColorPart.text, 'original');
    await pick(ColorPart.app, '#F5740B');
    await lookAround('navy');

    // One of their own
    await pick(ColorPart.background, 'original');
    await pick(ColorPart.app, 'own');
    await phone.shot('own_colour');
    final hues = tester.getRect(find.byKey(const ValueKey('hues')));
    final drag = await tester.startGesture(hues.center);
    await drag.moveTo(hues.centerLeft + Offset(hues.width * .92, 0));
    await drag.up();
    final shades = tester.getRect(find.byKey(const ValueKey('shades')));
    await tester.tapAt(shades.topLeft + Offset(shades.width * .8, 20));
    await phone.wait(700);
    await phone.shot('own_colour_picked');
    final own = colors().primary;
    expect(HSVColor.fromColor(own).hue, closeTo(331, 3));
    expect(HSVColor.fromColor(own).saturation, closeTo(.8, .02));
    await tap('Done');
    await phone.wait(500);
    await phone.shot('own_colour_on_page');

    // It is still there the next time
    final kept = await SharedPreferences.getInstance();
    expect(kept.getInt('colors.app'), own.toARGB32());

    // And back
    await tester.scrollUntilVisible(
      find.text('Use the original colours'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tap('Use the original colours');
    await phone.wait(500);
    expect(AppColors.instance.isEmpty, isTrue);
    expect(colors().primary, ColorTokens.forApp(ComponentApp.database).primary);
    expect(find.text('Use the original colours'), findsNothing);
  });
}
