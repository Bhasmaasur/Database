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
  bool ready = false;
  bool invalid = false;
  @override
  Future<void> download(AppRelease release) {
    return done.future;
  }

  @override
  Future<({String state, AppRelease? release})> status() async => (
    state: ready ? 'ready' : 'running',
    release: ready ? AppRelease.newer(release('1.11.0'), '1.10.3') : null,
  );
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
  });

  test(
    'share in-flight checks, preserve unseen results and recheck on restart',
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
      first.presented(next);
      expect(await first.check(), isNull);
      expect(calls, 1);
      expect(await checker().check(), next);
      expect(calls, 2);
      await first.toggle();
      expect(checker().automatic, isFalse);
      expect(await first.check(), isNull);
      expect(await first.check(manual: true), next);
      expect(calls, 3);
    },
  );

  testWidgets('a covered result waits for unlock and appears once', (tester) async {
    SharedPreferences.setMockInitialValues({
      'updates.next': DateTime.now().add(const Duration(hours: 23)).millisecondsSinceEpoch,
    });
    final prefs = await SharedPreferences.getInstance();
    final response = Completer<AppRelease?>();
    var calls = 0;
    final updates = AppUpdates(prefs, '1.10.3', fetch: (_) {
      calls++;
      return response.future;
    });
    updateScreenLocked.value = false;
    addTearDown(() => updateScreenLocked.value = true);
    await tester.pumpWidget(MaterialApp(
      theme: ComponentTheme.lightTheme(app: ComponentApp.database),
      localizationsDelegates: StringsLocalizations.localizationsDelegates,
      home: const Scaffold(),
    ));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(Scaffold));
    expect(ModalRoute.of(context)?.isCurrent, isTrue);
    expect(tester.binding.lifecycleState, AppLifecycleState.resumed);
    final first = checkForUpdates(context, updates: updates);
    expect(calls, 1);
    updateScreenLocked.value = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    response.complete(next);
    await first;
    await tester.pumpAndSettle();
    expect(find.byType(AppUpdateDialog), findsNothing);
    expect(updates.hasPending, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    updateScreenLocked.value = false;
    final shown = checkForUpdates(context, updates: updates);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byType(AppUpdateDialog), findsOneWidget);
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    await shown;
    await checkForUpdates(context, updates: updates);
    expect(calls, 1);
    expect(find.byType(AppUpdateDialog), findsNothing);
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
            home: const Scaffold(),
          ),
        );
        await tester.pumpAndSettle();
        final context = tester.element(find.byType(Scaffold));
        updateScreenLocked.value = false;
        addTearDown(() {
          updateScreenLocked.value = true;
          updateRunning.value = false;
        });
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        unawaited(showDialog<void>(
          context: context,
          builder: (_) => AppUpdateDialog(release: next, transfer: transfer),
        ));
        await tester.pumpAndSettle();
        expect(find.byType(BackdropFilter), findsWidgets);
        await tester.tap(find.text('Download update'));
        await tester.pump();
        expect(find.text('Starting download…'), findsOneWidget);
        transfer.done.complete();
        await tester.pumpAndSettle();
        expect(find.byType(AppUpdateDialog), findsNothing);
        final prefs = await SharedPreferences.getInstance();
        final updates = AppUpdates(prefs, '1.10.3', fetch: (_) => throw StateError('offline'));
        await checkForUpdates(context, updates: updates, transfer: transfer);
        expect(find.byType(AppUpdateDialog), findsNothing);
        transfer.ready = true;
        final prompt = checkForUpdates(context, updates: updates, transfer: transfer);
        await tester.pumpAndSettle();
        expect(find.text('Update ready to install'), findsOneWidget);
        await tester.tap(find.text('Install'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Allow installs'), findsOneWidget);
        transfer.invalid = true;
        await tester.tap(find.text('Install'));
        await tester.pumpAndSettle();
        expect(find.textContaining('discarded'), findsOneWidget);
        expect(find.text('Install'), findsNothing);
        await tester.tap(find.text('Later'));
        await tester.pumpAndSettle();
        await prompt;
        expect(find.byType(AppUpdateDialog), findsNothing);
        expect(updateRunning.value, isFalse);
      },
    );
  }
}
