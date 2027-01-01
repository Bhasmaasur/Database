import 'dart:async';

import 'package:database/services/app_updates.dart';
import 'package:database/ui/components/app_update_dialog.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vault_strings/vault_strings.dart';

Map<String, dynamic> release(
  String version, {
  bool beta = false,
  bool draft = false,
}) => {
  'tag_name': 'v$version',
  'prerelease': beta,
  'draft': draft,
  'assets': [
    {'name': 'source.zip'},
    {
      'name': 'Database-$version.apk',
      'state': 'uploaded',
      'size': 250000000,
      'digest': 'sha256:${'c' * 64}',
      'browser_download_url': 'https://untrusted.invalid/app.apk',
    },
  ],
};

class _Transfer extends UpdateDownload {
  final done = Completer<void>();
  bool cancelled = false;
  bool invalid = false;
  @override
  Future<void> download(AppRelease release, void Function(int) progress) {
    progress(42);
    return done.future;
  }

  @override
  void cancel() => cancelled = true;
  @override
  Future<String> install(AppRelease release) async {
    if (invalid) throw PlatformException(code: 'INVALID_APK');
    return 'permission';
  }
}

void main() {
  final next = AppRelease.newer(release('1.11.0'), '1.10.3')!;
  test('only newer stable versions with trusted APK metadata qualify', () {
    expect(
      next.url.toString(),
      'https://github.com/Bhasmaasur/Database/releases/download/v1.11.0/Database-1.11.0.apk',
    );
    expect(AppRelease.newer(release('1.9.9'), '1.10.3'), isNull);
    expect(AppRelease.newer(release('1.11.0'), '1.11.0'), isNull);
    expect(AppRelease.newer(release('2.0.0', beta: true), '1.11.0'), isNull);
    expect(AppRelease.newer(release('2.0.0', draft: true), '1.11.0'), isNull);
    expect(
      () => AppRelease.newer(release('1.11.1-beta.1'), '1.11.0'),
      throwsFormatException,
    );
    final broken = release('2.0.0');
    broken['assets'][1]['digest'] = 'sha256:abcd';
    expect(() => AppRelease.newer(broken, '1.11.0'), throwsFormatException);
    expect(
      UpdateDownload.trusted(
        Uri.parse('https://release-assets.githubusercontent.com/a'),
      ),
      isTrue,
    );
    for (final url in [
      'http://github.com',
      'https://github.com.bad.invalid',
      'https://a@github.com',
      'https://github.com:8080',
    ]) {
      expect(UpdateDownload.trusted(Uri.parse(url)), isFalse);
    }
  });

  test(
    'launches share a request and throttle across restarts, manual checks bypass',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      int calls = 0;
      AppUpdates checker() => AppUpdates(
        prefs,
        '1.10.3',
        fetch: (_) async {
          calls++;
          return next;
        },
      );
      final first = checker();
      await Future.wait([first.check(), first.check()]);
      expect(await first.check(), next);
      await first.presented(next);
      expect(await checker().check(), isNull);
      expect(calls, 1);
      await first.toggle();
      expect(checker().automatic, isFalse);
      expect(await first.check(manual: true), next);
      expect(calls, 2);
    },
  );

  test(
    'a missed popup survives restart and Later only snoozes that version',
    () async {
      SharedPreferences.setMockInitialValues({
        'updates.next': DateTime.now()
            .add(const Duration(days: 1))
            .millisecondsSinceEpoch,
      });
      final prefs = await SharedPreferences.getInstance();
      var latest = next;
      AppUpdates open() =>
          AppUpdates(prefs, '1.10.3', fetch: (_) async => latest);
      expect(await open().check(), next);
      final restarted = open();
      expect(await restarted.check(), next);
      await restarted.presented(next);
      await prefs.remove('updates.next.v2');
      expect(await open().check(), isNull);
      latest = AppRelease.newer(release('1.13.0'), '1.10.3')!;
      await prefs.remove('updates.next.v2');
      expect(await open().check(), latest);
    },
  );

  testWidgets('returning Home shows a missed update exactly once', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final completed = Completer<AppRelease?>();
    var checks = 0;
    final checker = AppUpdates(
      prefs,
      '1.10.3',
      fetch: (_) {
        checks++;
        return completed.future;
      },
    );
    final nav = GlobalKey<NavigatorState>();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        theme: ComponentTheme.lightTheme(app: ComponentApp.database),
        localizationsDelegates: StringsLocalizations.localizationsDelegates,
        home: UpdateWatch(checker: checker, child: const Scaffold()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    expect(checks, 1);
    unawaited(
      nav.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const Scaffold()),
      ),
    );
    await tester.pumpAndSettle();
    completed.complete(next);
    await tester.pumpAndSettle();
    expect(find.byType(AppUpdateDialog), findsNothing);
    nav.currentState!.pop();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.byType(AppUpdateDialog), findsOneWidget);
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    expect(find.byType(AppUpdateDialog), findsNothing);
    expect(checks, 1);
    await tester.pumpWidget(const SizedBox());
  });

  for (final dark in [false, true]) {
    testWidgets(
      'glass update prompt, progress, permission and failed verification (dark=$dark)',
      (tester) async {
        final transfer = _Transfer();
        await tester.pumpWidget(
          MaterialApp(
            theme: dark
                ? ComponentTheme.darkTheme(app: ComponentApp.database)
                : ComponentTheme.lightTheme(app: ComponentApp.database),
            localizationsDelegates: StringsLocalizations.localizationsDelegates,
            home: Scaffold(
              body: AppUpdateDialog(release: next, transfer: transfer),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(BackdropFilter), findsWidgets);
        await tester.tap(find.text('Download update'));
        await tester.pump();
        expect(find.text('42%'), findsOneWidget);
        transfer.done.complete();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Install'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Allow installs'), findsOneWidget);
        transfer.invalid = true;
        await tester.tap(find.text('Install'));
        await tester.pumpAndSettle();
        expect(find.textContaining('discarded'), findsOneWidget);
        expect(find.text('Install'), findsNothing);
        await tester.pumpWidget(const SizedBox());
        expect(transfer.cancelled, isTrue);
      },
    );
  }
}
