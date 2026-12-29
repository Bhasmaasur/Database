import 'package:dbui_components/dbui_components.dart';
import 'package:vault_strings/vault_strings.dart';
import 'package:vault_ui/components/language_selector_list.dart';
import 'package:material_ui/material_ui.dart';

class LanguageSelectorPage extends StatelessWidget {
  const LanguageSelectorPage(
    this.supportedLocales,
    this.onLocaleChanged,
    this.currentLocale, {
    super.key,
  });

  final List<Locale> supportedLocales;
  final ValueChanged<Locale> onLocaleChanged;
  final Locale currentLocale;

  @override
  Widget build(BuildContext context) {
    return SettingsPageScaffold(
      title: context.strings.selectLanguage,
      children: [
        LanguageSelectorList(supportedLocales, onLocaleChanged, currentLocale),
        const SizedBox(height: 24),
      ],
    );
  }
}
