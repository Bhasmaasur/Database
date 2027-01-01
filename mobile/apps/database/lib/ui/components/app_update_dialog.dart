import 'dart:async';
import 'dart:io';

import 'package:database/service_locator.dart';
import 'package:database/services/app_updates.dart';
import 'package:database/ui/components/app_logo.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_lock_screen/ui/app_lock.dart';
import 'package:vault_strings/vault_strings.dart';
import 'package:vault_ui/utils/toast_util.dart' show showToast;

final appUpdates = AppUpdates(
  ServiceLocator.instance.prefs,
  ServiceLocator.instance.packageInfo.version,
);

bool _showing = false;

/// Watches the foreground route, including the first page before sign-in.
class UpdateWatch extends StatefulWidget {
  const UpdateWatch({super.key, required this.child, this.checker});
  final Widget child;
  final AppUpdates? checker;
  @override
  State<UpdateWatch> createState() => _UpdateWatchState();
}

class _UpdateWatchState extends State<UpdateWatch> {
  Timer? _timer;
  AppLifecycleListener? _lifecycle;
  bool _current = false;
  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid || widget.checker != null) {
      _lifecycle = AppLifecycleListener(onResume: _schedule, onPause: _stop);
    }
  }

  void _stop() => _timer?.cancel();

  void _schedule() {
    _stop();
    if (!_current || _lifecycle == null) return;
    _timer = Timer(const Duration(seconds: 2), _tick);
  }

  void _tick() {
    if (!mounted || !_current) return;
    _timer = Timer(const Duration(minutes: 1), _tick);
    unawaited(checkForUpdates(context, checker: widget.checker));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = ModalRoute.isCurrentOf(context) == true;
    if (_current != active) {
      _current = active;
      _schedule();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
  @override
  void dispose() {
    _stop();
    _lifecycle?.dispose();
    super.dispose();
  }
}

Future<void> checkForUpdates(
  BuildContext context, {
  bool manual = false,
  AppUpdates? checker,
}) async {
  final updates = checker ?? appUpdates;
  bool visible() =>
      context.mounted &&
      ModalRoute.isCurrentOf(context) == true &&
      !(AppLock.of(context)?.isHidingContent ?? false) &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  if (_showing || !visible()) return;
  AppRelease? release;
  try {
    release = await updates.check(manual: manual);
  } catch (_) {
    if (context.mounted && manual && visible()) {
      showToast(context, 'Could not check for updates. Try again later.');
    }
    return;
  }
  if (!context.mounted ||
      _showing ||
      !visible() ||
      (!manual && !updates.automatic)) {
    return;
  }
  if (release == null) {
    if (manual) {
      showToast(context, 'No newer stable release found.');
    }
    return;
  }
  _showing = true;
  try {
    await showDialog<void>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: .32),
      builder: (_) => AppUpdateDialog(release: release!),
    );
    if (context.mounted) await updates.presented(release);
  } finally {
    _showing = false;
  }
}

class AppUpdateDialog extends StatefulWidget {
  const AppUpdateDialog({super.key, required this.release, this.transfer});
  final AppRelease release;
  final UpdateDownload? transfer;

  @override
  State<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<AppUpdateDialog> {
  late final _transfer = widget.transfer ?? UpdateDownload();
  int? _percent;
  bool _ready = false;
  bool _verifying = false;
  String? _notice;

  @override
  void dispose() {
    _transfer.cancel();
    super.dispose();
  }

  Future<void> _download() async {
    if (_percent != null) return;
    setState(() {
      _notice = null;
      _percent = 0;
    });
    try {
      await _transfer.download(widget.release, (value) {
        if (mounted) setState(() => _percent = value);
      });
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) {
        setState(
          () => _notice =
              'Download failed. Check your connection and available storage.',
        );
      }
    } finally {
      if (mounted) setState(() => _percent = null);
    }
  }

  Future<void> _install() async {
    if (_verifying) return;
    setState(() {
      _notice = null;
      _verifying = true;
    });
    try {
      final result = await _transfer.install(widget.release);
      if (!mounted) return;
      if (result == 'installer') {
        Navigator.pop(context);
      } else {
        _notice =
            'Allow installs from Database in Android settings, then return and tap Install.';
      }
    } catch (e) {
      if (e is PlatformException && e.code == 'INVALID_APK') {
        _ready = false;
        _notice = 'This update could not be verified. The APK was discarded.';
      } else {
        _notice = 'Unable to start installation. Try again.';
      }
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final strings = context.strings;
    final percent = _percent;
    final release = widget.release;
    final size = (release.size / 1000000).toStringAsFixed(1);
    return PopScope(
      canPop: !_verifying,
      child: Dialog(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 368),
          child: RawGlass(
            radius: 32,
            stationary: true,
            look: GlassLook.of(context, GlassKind.panel),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 26, 24, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AppLogo(size: 64),
                  const SizedBox(height: 18),
                  Text(
                    strings.updateAvailable,
                    textAlign: TextAlign.center,
                    style: TextStyles.display2.copyWith(color: colors.textBase),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Database ${release.version}  ·  $size MB',
                    textAlign: TextAlign.center,
                    style: TextStyles.body.copyWith(color: colors.textBase),
                  ),
                  const SizedBox(height: 22),
                  if (_notice case final notice?)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(
                        notice,
                        textAlign: TextAlign.center,
                        style: TextStyles.body.copyWith(color: colors.textBase),
                      ),
                    ),
                  if (percent != null || _verifying) ...[
                    LinearProgressIndicator(
                      value: percent == null ? null : percent / 100,
                      color: colors.primary,
                      borderRadius: BorderRadius.circular(5),
                      minHeight: 6,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _verifying ? 'Verifying update…' : '$percent%',
                      style: TextStyles.bodyBold.copyWith(
                        color: colors.textBase,
                      ),
                    ),
                  ] else
                    ButtonComponent(
                      label: _ready
                          ? 'Install'
                          : strings.downloadApplicationUpdate,
                      shouldSurfaceExecutionStates: false,
                      onTap: _ready ? _install : _download,
                    ),
                  if (!_verifying)
                    TextButton(
                      onPressed: () {
                        _transfer.cancel();
                        Navigator.pop(context);
                      },
                      child: Text(
                        percent != null ? strings.cancel : 'Later',
                        style: TextStyles.large.copyWith(
                          color: colors.textBase,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
