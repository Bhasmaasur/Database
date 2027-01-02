import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

class VaultScreenCover {
  VaultScreenCover._();

  static const _channel = MethodChannel('dbui_screen_cover');
  static bool _hidden = true;
  static int _recoveryWindows = 0;

  static Future<void> _apply() => _channel.invokeMethod<void>(
    _hidden || _recoveryWindows > 0 ? 'enable' : 'disable',
  );

  static Future<void> setHidden(bool hidden) {
    _hidden = hidden;
    return _apply();
  }

  static Future<void> enterRecovery() {
    _recoveryWindows++;
    return _apply();
  }

  static Future<void> leaveRecovery() {
    assert(_recoveryWindows > 0);
    _recoveryWindows--;
    return _apply();
  }
}

/// Wait for Android before building secret content. Keep protection through
/// exit animations, including overlapping recovery routes.
mixin RecoveryWindow<T extends StatefulWidget> on State<T> {
  final bool _android = defaultTargetPlatform == TargetPlatform.android;
  late final Future<void> _protected;

  @override
  void initState() {
    super.initState();
    if (_android) _protected = VaultScreenCover.enterRecovery();
  }

  @override
  void dispose() {
    if (_android) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(VaultScreenCover.leaveRecovery());
      });
    }
    super.dispose();
  }

  Widget buildProtected(BuildContext context);

  @override
  Widget build(BuildContext context) {
    if (!_android) return buildProtected(context);
    return FutureBuilder<void>(
      future: _protected,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('Unable to protect this screen.'));
        }
        return snapshot.connectionState == ConnectionState.done
            ? buildProtected(context)
            : const SizedBox.shrink();
      },
    );
  }
}
