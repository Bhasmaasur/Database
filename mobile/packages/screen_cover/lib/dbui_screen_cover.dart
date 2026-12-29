import "package:flutter/services.dart";

class VaultScreenCover {
  VaultScreenCover._();

  static const MethodChannel _channel = MethodChannel("dbui_screen_cover");

  static Future<void> enable() => _channel.invokeMethod("enable");

  static Future<void> disable() => _channel.invokeMethod("disable");
}
