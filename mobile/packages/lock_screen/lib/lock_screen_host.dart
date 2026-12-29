import 'package:vault_frb/lock.dart';
import 'package:flutter/widgets.dart';

export 'package:vault_frb/lock.dart' show LockPolicy;

class LockScreenData {
  const LockScreenData({this.logoutThisDevice});

  final Future<void> Function(BuildContext)? logoutThisDevice;
}

abstract class LockScreenHost {
  LockPolicy get lockPolicy;

  LockScreenData? get lockScreenData;

  bool isLoggedIn();

  /// Whether logging out would delete the only copy of the user's data. If so, wrong attempts
  /// only make the user wait longer.
  bool get holdsOnlyCopy;

  /// What logging out means right now.
  String logoutWarning(BuildContext context);

  Future<void> logout();
}
