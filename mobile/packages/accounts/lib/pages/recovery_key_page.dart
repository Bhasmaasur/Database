import 'dart:convert';
import 'dart:io' as io;

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:dbui_screen_cover/dbui_screen_cover.dart';
import 'package:file_saver/file_saver.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:vault_configuration/base_configuration.dart';
import 'package:vault_pure_utils/vault_pure_utils.dart';
import 'package:vault_strings/vault_strings.dart';
import 'package:vault_ui/theme/vault_theme.dart';
import 'package:vault_ui/utils/toast_util.dart';
import 'package:vault_utils/vault_utils.dart';

class RecoveryKeyPage extends StatefulWidget {
  final BaseConfiguration config;
  final bool? showAppBar;
  final String recoveryKey;
  final String doneText;
  final Function()? onDone;
  final bool? isDismissible;
  final String? title;
  final String? text;
  final String? subText;

  const RecoveryKeyPage(
    this.config,
    this.recoveryKey,
    this.doneText, {
    super.key,
    this.showAppBar,
    this.onDone,
    this.isDismissible,
    this.title,
    this.text,
    this.subText,
  });

  @override
  State<RecoveryKeyPage> createState() => _RecoveryKeyPageState();
}

class _RecoveryKeyPageState extends State<RecoveryKeyPage> with PrivateScreen {
  bool _hasTriedToSave = false;
  late final io.File _recoveryKeyFile;

  @override
  void initState() {
    super.initState();
    _recoveryKeyFile = io.File(
      "${widget.config.getTempDirectory()}database-recovery-key.txt",
    );
  }

  @override
  Widget build(BuildContext context) {
    final String recoveryKey = widget.config.recoveryKeyToMnemonic(
      widget.recoveryKey,
    );
    final colorScheme = getVaultColorScheme(context);
    final textTheme = getVaultTextTheme(context);

    Future<void> copy() async {
      await Clipboard.setData(ClipboardData(text: recoveryKey));
      if (context.mounted) {
        showShortToast(context, context.strings.recoveryKeyCopiedToClipboard);
        setState(() {
          _hasTriedToSave = true;
        });
      }
    }

    return PageGlow(
      ground: colorScheme.backgroundBase,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: widget.showAppBar != false ? const PlainBarComponent() : null,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 28),
                        Text(
                          context.strings.recoveryKey,
                          style: TextStyles.display1.copyWith(
                            color: colorScheme.textBase,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          widget.text ??
                              context.strings.recoveryKeyOnForgotPassword,
                          style: TextStyles.body.copyWith(
                            color: colorScheme.textMuted,
                          ),
                        ),
                        const SizedBox(height: 24),
                        Container(
                          decoration: BoxDecoration(
                            color: colorScheme.primary700,
                            borderRadius: BorderRadius.circular(22),
                          ),
                          child: Builder(
                            builder: (context) {
                              final text = Text(
                                recoveryKey,
                                textAlign: TextAlign.justify,
                                style: textTheme.body.copyWith(
                                  color: context.componentColors.onPrimary,
                                  fontFamily: 'monospace',
                                  letterSpacing: 0.5,
                                  height: 1.5,
                                ),
                              );

                              final keyContent = PlatformDetector.isMobile()
                                  ? GestureDetector(
                                      onTap: () async => await copy(),
                                      child: text,
                                    )
                                  : SelectableRegion(
                                      focusNode: FocusNode(),
                                      selectionControls:
                                          PlatformUtil.selectionControls,
                                      child: text,
                                    );

                              return Stack(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      22,
                                      24,
                                      64,
                                      24,
                                    ),
                                    child: keyContent,
                                  ),
                                  Positioned(
                                    right: 0,
                                    top: 0,
                                    child: IconButton(
                                      onPressed: () async => await copy(),
                                      icon: HugeIcon(
                                        icon: HugeIcons.strokeRoundedCopy01,
                                        color:
                                            context.componentColors.onPrimary,
                                        size: 24,
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          widget.subText ??
                              context.strings.recoveryKeySaveDescription,
                          style: TextStyles.body.copyWith(
                            color: colorScheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _saveOptions(context, recoveryKey),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _saveOptions(BuildContext context, String recoveryKey) {
    final colorScheme = getVaultColorScheme(context);
    final List<Widget> childrens = [];

    childrens.add(
      ButtonComponent(
        onTap: () async {
          await showShareSheet(
            context,
            context.strings.recoveryKey,
            saveAction: () async {
              await _saveRecoveryKey(recoveryKey);
            },
            sendAction: () async {
              await _shareRecoveryKey(recoveryKey);
            },
          );
        },
        label: context.strings.saveKey,
        shouldSurfaceExecutionStates: false,
      ),
    );

    childrens.add(const SizedBox(height: 12));

    childrens.add(
      TextButton(
        onPressed: () async {
          await _saveKeys();
        },
        style: TextButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        ),
        child: Text(
          _hasTriedToSave ? widget.doneText : context.strings.continueLabel,
          style: TextStyles.large.copyWith(color: colorScheme.primary700),
        ),
      ),
    );

    return childrens;
  }

  Future _saveRecoveryKey(String recoveryKey) async {
    final bytes = utf8.encode(recoveryKey);
    final time = DateTime.now().millisecondsSinceEpoch;

    await FileSaverUtil.saveFile(
      "database_recovery_key_$time",
      "txt",
      bytes,
      MimeType.text,
    );

    if (mounted) {
      showToast(context, context.strings.recoveryKeySaved);
      setState(() {
        _hasTriedToSave = true;
      });
    }
  }

  Future _shareRecoveryKey(String recoveryKey) async {
    if (_recoveryKeyFile.existsSync()) {
      await _recoveryKeyFile.delete();
    }
    _recoveryKeyFile.writeAsStringSync(recoveryKey);
    await shareFiles([
      XFile(_recoveryKeyFile.path, mimeType: 'text/plain'),
    ], context: mounted ? context : null);
    Future.delayed(const Duration(milliseconds: 500), () {
      if (mounted) {
        setState(() {
          _hasTriedToSave = true;
        });
      }
    });
  }

  Future<void> _saveKeys() async {
    Navigator.of(context).pop();
    if (_recoveryKeyFile.existsSync()) {
      await _recoveryKeyFile.delete();
    }
    widget.onDone!();
  }
}
