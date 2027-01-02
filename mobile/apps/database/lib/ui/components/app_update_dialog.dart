import 'package:database/service_locator.dart';
import 'package:database/services/app_updates.dart';
import 'package:database/ui/components/app_logo.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_strings/vault_strings.dart';
import 'package:vault_ui/utils/toast_util.dart' show showToast;

final appUpdates = AppUpdates(
  ServiceLocator.instance.prefs,
  ServiceLocator.instance.packageInfo.version,
);

final updateScreenLocked = ValueNotifier<bool>(true);
bool _showing = false;
final updateRunning = ValueNotifier<bool>(false);
String? _deferredDigest;
Future<({String state, AppRelease? release})>? _reading;


Future<void> checkForUpdates(
  BuildContext context, {
  bool manual = false,
  AppUpdates? updates,
  UpdateDownload? transfer,
}) async {
  final service = updates ?? appUpdates;
  bool visible() =>
      !updateScreenLocked.value &&
      context.mounted &&
      ModalRoute.of(context)?.isCurrent == true &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  if (_showing || !visible()) return;
  AppRelease? release;
  var ready = false;
  try {
    if (updates == null || transfer != null) {
      final status = await (_reading ??= (transfer ?? UpdateDownload())
          .status().whenComplete(() => _reading = null));
      updateRunning.value = status.state == 'running';
      if (!context.mounted || !visible() || _showing) return;
      if (updateRunning.value) {
        if (manual) showToast(context, 'Update downloading in the background.');
        return;
      }
      if (status.state == 'failed') {
        showToast(context, 'Update download or verification failed. Please retry.');
        manual = true;
      }
      release = status.release;
      ready = release != null;
      if (release != null && !manual && _deferredDigest == release.sha256) return;
    }
    release ??= await service.check(manual: manual);
  } catch (_) {
    if (context.mounted && manual && visible()) {
      showToast(context, 'Could not check for updates. Try again later.');
    }
    return;
  }
  if (!context.mounted ||
      _showing ||
      !visible() ||
      (!ready && !manual && !service.automatic)) {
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
    final dialog = showDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: .32),
      builder: (_) => AppUpdateDialog(
        release: release!, ready: ready, transfer: transfer,
      ),
    );
    if (ready) _deferredDigest = release.sha256;
    service.presented(release);
    await dialog;
  } finally {
    _showing = false;
  }
}

class AppUpdateDialog extends StatefulWidget {
  const AppUpdateDialog({super.key, required this.release, this.transfer, this.ready = false});
  final AppRelease release;
  final UpdateDownload? transfer;
  final bool ready;

  @override
  State<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<AppUpdateDialog> {
  late final _transfer = widget.transfer ?? UpdateDownload();
  bool _starting = false;
  late bool _ready = widget.ready;
  bool _verifying = false;
  String? _notice;

  Future<void> _download() async {
    if (_starting) return;
    setState(() {
      _notice = null;
      _starting = true;
    });
    try {
      await _transfer.download(widget.release);
      _deferredDigest = null;
      updateRunning.value = true;
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          _starting = false;
          _notice = 'Could not start the download. Check Android Download Manager.';
        });
      }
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
    final release = widget.release;
    final size = (release.size / 1000000).toStringAsFixed(1);
    return PopScope(
      canPop: !_verifying && !_starting,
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
            look: GlassLook.of(
              context,
              GlassKind.panel,
              clarity: GlassClarity.clear,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 26, 24, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RawGlass(
                    radius: 26,
                    stationary: true,
                    look: GlassLook.of(context, GlassKind.control,
                        clarity: GlassClarity.clear),
                    child: const Padding(
                      padding: EdgeInsets.all(12),
                      child: AppLogo(size: 52),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    _ready ? 'Update ready to install' : strings.updateAvailable,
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
                  if (_starting || _verifying) ...[
                    LinearProgressIndicator(
                      color: colors.primary,
                      borderRadius: BorderRadius.circular(5),
                      minHeight: 6,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _verifying ? 'Verifying update…' : 'Starting download…',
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
                  if (!_verifying && !_starting)
                    TextButton(
                      onPressed: () {
                        Navigator.pop(context);
                      },
                      child: Text(
                        'Later',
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
