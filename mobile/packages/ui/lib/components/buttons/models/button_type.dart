import 'package:vault_ui/components/buttons/button_widget.dart';
import 'package:vault_ui/theme/colors.dart';
import 'package:vault_ui/theme/text_style.dart';
import 'package:material_ui/material_ui.dart';

enum ButtonType {
  primary,
  secondary,
  neutral,
  trailingIcon,
  critical,
  tertiaryCritical,
  trailingIconPrimary,
  trailingIconSecondary,
  tertiary;

  bool get isPrimary =>
      this == ButtonType.primary || this == ButtonType.trailingIconPrimary;

  bool get hasTrailingIcon =>
      this == ButtonType.trailingIcon ||
      this == ButtonType.trailingIconPrimary ||
      this == ButtonType.trailingIconSecondary;

  bool get isSecondary =>
      this == ButtonType.secondary || this == ButtonType.trailingIconSecondary;

  bool get isCritical =>
      this == ButtonType.critical || this == ButtonType.tertiaryCritical;

  bool get isNeutral =>
      this == ButtonType.neutral || this == ButtonType.trailingIcon;

  Color defaultButtonColor(VaultColorScheme colorScheme) {
    if (isPrimary) {
      return colorScheme.primary400;
    }
    if (isSecondary) {
      return colorScheme.fillFaint;
    }
    if (this == ButtonType.neutral || this == ButtonType.trailingIcon) {
      return colorScheme.fillBase;
    }
    if (this == ButtonType.critical) {
      return colorScheme.warning700;
    }
    if (this == ButtonType.tertiaryCritical) {
      return Colors.transparent;
    }
    return Colors.transparent;
  }

  Color? pressedButtonColor(VaultColorScheme colorScheme) {
    if (isPrimary) {
      return colorScheme.primary700;
    }
    if (isSecondary) {
      return colorScheme.fillFaintPressed;
    }
    if (isNeutral) {
      return colorScheme.fillBasePressed;
    }
    if (this == ButtonType.critical) {
      return colorScheme.warning800;
    }
    return null;
  }

  Color? disabledButtonColor(
    VaultColorScheme colorScheme,
    ButtonSize buttonSize,
  ) {
    if (buttonSize == ButtonSize.small &&
        (this == ButtonType.primary ||
            this == ButtonType.neutral ||
            this == ButtonType.critical)) {
      return colorScheme.fillMuted;
    }
    if (isPrimary || this == ButtonType.critical || isNeutral) {
      return colorScheme.fillFaint;
    }
    return null;
  }

  Color defaultBorderColor(VaultColorScheme colorScheme, ButtonSize buttonSize) {
    if (this == ButtonType.tertiaryCritical && buttonSize == ButtonSize.large) {
      return colorScheme.warning700;
    }
    return Colors.transparent;
  }

  Color? pressedBorderColor({
    required VaultColorScheme colorScheme,
    required ButtonSize buttonSize,
  }) {
    if (this == ButtonType.tertiaryCritical && buttonSize == ButtonSize.large) {
      return colorScheme.warning700;
    }
    return null;
  }

  Color? disabledBorderColor(
    VaultColorScheme colorScheme,
    ButtonSize buttonSize,
  ) {
    if (this == ButtonType.tertiaryCritical && buttonSize == ButtonSize.large) {
      return colorScheme.strokeMuted;
    }
    return null;
  }

  Color defaultIconColor({
    required VaultColorScheme colorScheme,
    required VaultColorScheme inverseColorScheme,
  }) {
    if (isPrimary || this == ButtonType.critical) {
      return strokeBaseDark;
    }
    if (this == ButtonType.neutral || this == ButtonType.trailingIcon) {
      return inverseColorScheme.strokeBase;
    }
    if (this == ButtonType.tertiaryCritical) {
      return colorScheme.warning500;
    }
    return colorScheme.strokeBase;
  }

  Color? pressedIconColor(VaultColorScheme colorScheme, ButtonSize buttonSize) {
    if (this == ButtonType.tertiaryCritical) {
      return colorScheme.warning700;
    }
    if (this == ButtonType.tertiary && buttonSize == ButtonSize.small) {
      return colorScheme.fillBasePressed;
    }
    return null;
  }

  Color? disabledIconColor(VaultColorScheme colorScheme, ButtonSize buttonSize) {
    if (isPrimary ||
        isSecondary ||
        isNeutral ||
        buttonSize == ButtonSize.small) {
      return colorScheme.strokeMuted;
    }
    if (isCritical) {
      return colorScheme.strokeFaint;
    }
    return null;
  }

  TextStyle defaultLabelStyle({
    required VaultTextTheme textTheme,
    required VaultTextTheme inverseTextTheme,
  }) {
    if (isPrimary || this == ButtonType.critical) {
      return textTheme.bodyBold.copyWith(color: textBaseDark);
    }
    if (this == ButtonType.neutral || this == ButtonType.trailingIcon) {
      return inverseTextTheme.bodyBold;
    }
    if (this == ButtonType.tertiaryCritical) {
      return textTheme.bodyBold.copyWith(color: warning500);
    }
    return textTheme.bodyBold;
  }

  TextStyle? pressedLabelStyle(
    VaultTextTheme textTheme,
    VaultColorScheme colorScheme,
    ButtonSize buttonSize,
  ) {
    if (this == ButtonType.tertiaryCritical) {
      return textTheme.bodyBold.copyWith(color: colorScheme.warning700);
    }
    if (this == ButtonType.tertiary && buttonSize == ButtonSize.small) {
      return textTheme.bodyBold.copyWith(color: colorScheme.fillBasePressed);
    }
    return null;
  }

  TextStyle? disabledLabelStyle(
    VaultTextTheme textTheme,
    VaultColorScheme colorScheme,
  ) {
    return textTheme.bodyBold.copyWith(color: colorScheme.textFaint);
  }

  Color? checkIconColor(VaultColorScheme colorScheme) {
    if (isSecondary) {
      return colorScheme.primary500;
    }
    return null;
  }
}
