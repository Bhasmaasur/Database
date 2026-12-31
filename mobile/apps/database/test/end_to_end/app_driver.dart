import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:database/main.dart' as app;
import 'package:database/src/rust/frb_generated.dart';
import 'package:database/ui/components/app_logo.dart';
import 'package:database/ui/opening/opening_animation.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show ExternalLibrary;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sqflite/sqflite.dart' show databaseFactory;

import '../vault/vault_test_util.dart';

const rustDirectory = '../../../rust/target';

/// Answers for a plugin that only exists on a phone.
void mockPlugin(String channel, Object? Function(MethodCall call) answer) =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          MethodChannel(channel),
          (call) async => answer(call),
        );

/// Real plugins, except for those that only exist on a phone.
Future<Directory> preparePhone() async {
  await useHostLibraries();
  mockSecureStorage();
  final root = await Directory.systemTemp.createTemp('database_app_');
  // Each simulated phone owns its vault. Concurrent tests and failed runs
  // must never share the default SQLite database.
  await databaseFactory.setDatabasesPath('${root.path}/databases');
  mockPlugin('plugins.flutter.io/path_provider', (call) {
    final directory = Directory('${root.path}/${call.method}')
      ..createSync(recursive: true);
    return directory.path;
  });
  pickNext(const []);
  mockPlugin('app.database.vault/previews', _makePreview);
  SharedPreferences.setMockInitialValues({});
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.empty();
  PackageInfo.setMockInitialValues(
    appName: 'Database',
    packageName: 'app.database.vault',
    version: '1.0.0',
    buildNumber: '1',
    buildSignature: '',
  );
  await _loadFonts();
  await DatabaseRust.init(
    externalLibrary: ExternalLibrary.open(
      '$rustDirectory/release/libdatabase_frb.so',
    ),
  );
  app.isRustInitialized = true;
  return root;
}

Future<void> _loadFonts() async {
  final manifest =
      jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final entry in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(entry['family'] as String);
    for (final font in entry['fonts'] as List) {
      loader.addFont(rootBundle.load((font as Map)['asset'] as String));
    }
    await loader.load();
  }
  // The app also names fonts that it does not bring along. Phones show their own instead.
  final roboto = await File(
    '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/'
    'Roboto-Medium.ttf',
  ).readAsBytes();
  for (final family in ['Inter-SemiBold', 'Inter-Medium']) {
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.sublistView(roboto)));
    await loader.load();
  }
}

/// Pictures only. Everything else needs a phone.
Future<Object?> _makePreview(MethodCall call) async {
  if (call.method == 'isMetered') return false;
  final arguments = call.arguments as Map;
  if (arguments['kind'] != 'image') return null;
  final content =
      arguments['bytes'] as Uint8List? ??
      File((arguments['path'] ?? arguments['uri']) as String).readAsBytesSync();
  Future<Uint8List> fit(int side) async {
    final codec = await ui.instantiateImageCodec(content, targetWidth: side);
    return _png((await codec.getNextFrame()).image);
  }

  final large = arguments['large'] as int?;
  return {
    'small': await fit(arguments['small'] as int),
    'large': large == null ? null : await fit(large ~/ 2),
  };
}

Future<Uint8List> _png(ui.Image image) async {
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

/// A photo of hills, with as much noise as a camera has.
Future<File> takePhoto(String path) async {
  const width = 1600, height = 1200;
  final random = Random(1);
  final pixels = Uint8List(width * height * 4);
  for (var y = 0, i = 0; y < height; y++) {
    for (var x = 0; x < width; x++, i += 4) {
      final sun = (x - 1150) * (x - 1150) + (y - 330) * (y - 330) < 130 * 130;
      final far = y > 700 + 130 * sin(x / 210);
      final near = y > 860 + 90 * sin(x / 160 + 2);
      final color = near
          ? 0x2f6b3a
          : far
          ? 0x6ea56b
          : sun
          ? 0xffe27a
          : 0x8ec5ee;
      for (var part = 0; part < 3; part++) {
        pixels[i + part] =
            (((color >> (16 - 8 * part)) & 255) + random.nextInt(12) - 6).clamp(
              0,
              255,
            );
      }
      pixels[i + 3] = 255;
    }
  }
  final codec = await ui.ImageDescriptor.raw(
    await ui.ImmutableBuffer.fromUint8List(pixels),
    width: width,
    height: height,
    pixelFormat: ui.PixelFormat.rgba8888,
  ).instantiateCodec();
  return File(path)
    ..writeAsBytesSync(await _png((await codec.getNextFrame()).image));
}

/// Picks these files whenever the app opens the phone's file picker.
void pickNext(List<File> files) =>
    mockPlugin('app.database.vault/phone_files', (call) {
      final arguments = call.arguments;
      switch (call.method) {
        case 'pick':
          return [
            for (final file in files)
              {'uri': file.path, 'name': file.uri.pathSegments.last},
          ];
        case 'takeShared':
          return const <Object>[];
        case 'fetch':
          final target = File((arguments as Map)['path'] as String)
            ..createSync(recursive: true);
          File(arguments['uri'] as String).copySync(target.path);
      }
      return null;
    });

/// Whatever the app has on the phone besides its databases and logs.
List<String> copiesOnPhone(Directory phone) => [
  for (final file in phone.listSync(recursive: true).whereType<File>())
    if (!RegExp(r'\.db(-\w+)?$|/logs/').hasMatch(file.path) &&
        file.path.substring(phone.path.length + 1).contains('/'))
      file.path.substring(phone.path.length + 1),
];

/// Uses the app as a person would: by what is on the screen.
class AppDriver {
  final WidgetTester tester;
  final Directory directory;
  final Directory screenshots;
  int _shot = 0;

  AppDriver._(this.tester, this.directory, this.screenshots);

  static Future<AppDriver> start(WidgetTester tester) async {
    WidgetsApp.debugAllowBannerOverride = false;
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.binding.setSurfaceSize(const Size(1080, 2340) / 2.625);
    return AppDriver._(
      tester,
      await preparePhone(),
      Directory(Platform.environment['SCREENSHOTS'] ?? 'build/screenshots')
        ..createSync(recursive: true),
    );
  }

  Future<void> wait([int milliseconds = 300]) =>
      tester.pump(Duration(milliseconds: milliseconds));

  /// The opening covers the app, and a tap on it only skips it.
  final _opening = find.byWidgetPredicate(
    (widget) => widget is CustomPaint && widget.painter is LogoOpening,
  );

  Future<void> see(Object what, {int seconds = 30}) async {
    final finder = _find(what);
    final until = DateTime.now().add(Duration(seconds: seconds));
    while (finder.evaluate().isEmpty || _opening.evaluate().isNotEmpty) {
      if (DateTime.now().isAfter(until)) {
        await shot('MISSING');
        fail('Not on screen: $what. There is: ${texts()}');
      }
      await wait(100);
    }
    await wait(400);
  }

  Future<void> gone(Object what, {int seconds = 30}) async {
    final finder = _find(what);
    final until = DateTime.now().add(Duration(seconds: seconds));
    while (finder.evaluate().isNotEmpty) {
      if (DateTime.now().isAfter(until)) fail('Still on screen: $what');
      await wait(100);
    }
    await wait(400);
  }

  Finder _find(Object what) => switch (what) {
    final String text => find.textContaining(text, findRichText: true),
    final Finder finder => finder,
    _ => throw ArgumentError.value(what),
  };

  List<String> texts() => [
    for (final element in find.byType(RichText).evaluate())
      (element.widget as RichText).text.toPlainText(),
  ];

  /// Texts are also looked for in the tips of buttons that only have a symbol.
  Future<void> tap(Object what, {bool last = false}) async {
    if (what is String) {
      final isTip = find.byTooltip(what);
      final until = DateTime.now().add(const Duration(seconds: 30));
      while (_find(what).evaluate().isEmpty &&
          isTip.evaluate().isEmpty &&
          DateTime.now().isBefore(until)) {
        await wait(100);
      }
      if (_find(what).evaluate().isEmpty && isTip.evaluate().isNotEmpty) {
        return tap(isTip, last: last);
      }
    }
    await see(what);
    final finder = _find(what);
    final target = last ? finder.last : finder.first;
    await tester.ensureVisible(target);
    await wait();
    // Fingers stay down for a moment.
    final finger = await tester.startGesture(tester.getCenter(target));
    await wait(60);
    await finger.up();
    // Until the next page has slid in.
    await wait(700);
  }

  /// Something that can be done with the one file that is selected, which may be in the menu.
  Future<void> act(String name) async {
    if (find.text(name).evaluate().isEmpty) await tap(find.text('More'));
    await tap(name, last: true);
  }

  /// Fields are counted from the top, or with a negative number from the end.
  Future<void> type(int field, String text) async {
    final fields = find.byType(EditableText);
    final finder = fields.at(
      field < 0 ? fields.evaluate().length + field : field,
    );
    await tester.ensureVisible(finder);
    await tester.showKeyboard(finder);
    await tester.enterText(finder, text);
    await wait();
  }

  /// One of the main pages, by its name in the bar at the bottom.
  Future<void> openTab(String name) => tap(
    find.descendant(
      of: find.byType(FloatingBarComponent),
      matching: find.byWidgetPredicate(
        (widget) => widget is Tooltip && widget.message == name,
      ),
    ),
  );

  Future<void> openSettings() => openTab('Settings');

  /// By the card at the top of the settings.
  Future<void> openBackup() => tap(find.byType(AppLogo));

  /// Hands the open document over to another app.
  Future<void> openInAnotherApp() async {
    await tap(find.byTooltip('More'));
    await tap('Open in another app');
    await wait(1500);
  }

  Future<void> back() async {
    await tester.binding.handlePopRoute();
    await wait(600);
  }

  Future<void> shot(String name) async {
    await wait(200);
    expect(
      texts().where(
        (text) => RegExp(
          r'\b(vault_|dbui_|locker)\b',
          caseSensitive: false,
        ).hasMatch(text),
      ),
      isEmpty,
      reason: 'The app has a name of its own',
    );
    final view = tester.binding.renderViews.first;
    final layer = view.debugLayer! as OffsetLayer;
    final image = await layer.toImage(view.paintBounds);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final number = '${++_shot}'.padLeft(2, '0');
    await File(
      '${screenshots.path}/${number}_$name.png',
    ).writeAsBytes(bytes!.buffer.asUint8List());
    debugPrint('Screenshot: $number $name');
  }
}
