import 'package:vault_lock_screen/auth_util.dart';
import 'package:vault_ui/utils/toast_util.dart';
import 'package:material_ui/material_ui.dart';

Future<void> showLocalAuthenticationUnavailableMessage(
  BuildContext context,
  LocalAuthenticationUnavailableException exception,
) async => showToast(context, exception.userMessage);
