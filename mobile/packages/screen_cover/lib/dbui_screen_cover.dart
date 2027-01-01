import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

class VaultScreenCover {
  VaultScreenCover._();
  static const _channel = MethodChannel('dbui_screen_cover');
  static bool _preference = true;
  static int _privateScreens = 0;

  static Future<void> _apply() => _channel.invokeMethod(
    _preference || _privateScreens > 0 ? 'enable' : 'disable',
  );

  static Future<void> enable() {
    _preference = true;
    return _apply();
  }

  static Future<void> disable() {
    _preference = false;
    return _apply();
  }

  static Future<void> _change(int delta) async {
    _privateScreens += delta;
    assert(_privateScreens >= 0);
    if (!_preference) await _apply();
  }
}

/// A nested account screen must never restore screenshots over its parent.
mixin PrivateScreen<T extends StatefulWidget> on State<T> {
  late final bool _protect;
  @override
  void initState() {
    super.initState();
    _protect = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    if (_protect) unawaited(VaultScreenCover._change(1));
  }

  @override
  void dispose() {
    if (_protect) unawaited(VaultScreenCover._change(-1));
    super.dispose();
  }
}
