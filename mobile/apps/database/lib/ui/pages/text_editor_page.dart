import 'dart:async';
import 'dart:io';

import 'package:database/services/collections/collections_service.dart';
import 'package:database/services/documents/document.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/services/files/upload/file_upload_service.dart';
import 'package:database/services/files/working_copies.dart';
import 'package:database/services/workbench/studio_formats.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_ui/utils/toast_util.dart';

/// Changes a text file.
class TextEditorPage extends StatefulWidget {
  const TextEditorPage({super.key, required this.file});

  final DatabaseFile file;

  @override
  State<TextEditorPage> createState() => _TextEditorPageState();
}

class _TextEditorPageState extends State<TextEditorPage> {
  StudioText? _original;

  final _text = TextEditingController();
  String? _before;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final file = StoredDocument(widget.file);
    final text = await runJob(context, 'Opening…', (progress) async {
      try {
        final stream = await file.stream();
        if (stream.size > studioLimit('.txt')) return null;
        final data = await studioData(
          await stream.bytes(onProgress: progress),
          '.txt',
        );
        if (data is! StudioText) return null;
        _original = data;
        return data.text;
      } finally {
        file.close();
      }
    });
    if (!mounted) return;
    if (text == null) {
      showToast(
        context,
        'This file is too large or unusual to be changed here',
      );
      Navigator.of(context).pop();
      return;
    }
    setState(() => _before = _text.text = text);
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final done = await runJob(context, 'Saving…', (_) async {
      final copy = File(newUploadPath('text.txt'));
      await copy.parent.create(recursive: true);
      try {
        await copy.writeAsBytes(await _original!.encodeAsync(_text.text));
        await FileUploader.instance.replace(widget.file, copy);
        await CollectionService.instance.sync();
      } finally {
        await deleteWorkingCopy(copy);
      }
      return true;
    });
    if (done == null || !mounted) return;
    setState(() => _before = _text.text);
    showShortToast(context, 'Saved');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final isChanged = _before != null && _text.text != _before;
    return ToolFrame(
      title: widget.file.displayName,
      canPop: !isChanged,
      actionLabel: isChanged ? 'Save' : null,
      onAction: isChanged ? _save : null,
      actions: [if (isChanged) GlassTextButton(label: 'Save', onTap: _save)],
      body: _before == null
          ? const SizedBox.expand()
          : Builder(
              builder: (context) => TextField(
                contextMenuBuilder: (_, state) => GlassTextMenu(state: state),
                controller: _text,
                autocorrect: false,
                enableSuggestions: false,
                smartQuotesType: SmartQuotesType.disabled,
                smartDashesType: SmartDashesType.disabled,
                expands: true,
                maxLines: null,
                textAlignVertical: TextAlignVertical.top,
                keyboardType: TextInputType.multiline,
                style: TextStyles.body.copyWith(
                  color: colors.textBase,
                  height: 1.5,
                ),
                decoration: InputDecoration(
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.fromLTRB(
                    20,
                    8,
                    20,
                    40 + ToolInset.of(context),
                  ),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
    );
  }
}
