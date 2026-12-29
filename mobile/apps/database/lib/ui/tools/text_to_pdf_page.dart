import 'dart:convert';

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:database/pages/page_print.dart';
import 'package:database/services/pdf/pdf_engine.dart';
import 'package:database/ui/tools/file_picker_page.dart';
import 'package:database/ui/tools/result_page.dart';
import 'package:database/ui/tools/tool_file.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:material_ui/material_ui.dart';

/// Writes text to a PDF: typed here, or from a text file.
class TextToPdfPage extends StatefulWidget {
  const TextToPdfPage({super.key});

  @override
  State<TextToPdfPage> createState() => _TextToPdfPageState();
}

class _TextToPdfPageState extends State<TextToPdfPage> {
  final _title = TextEditingController();
  final _text = TextEditingController();
  double _size = 12;
  bool _isSerif = false;

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final files = await pickToolFiles(
      context,
      title: 'Text file',
      kinds: const {'.txt', '.md', '.csv', '.log', '.json', '.xml', '.srt'},
      kindName: 'text files',
    );
    if (files.isEmpty || !mounted) return;
    final file = files.single;
    final text = await runJob(
      context,
      'Opening…',
      (progress) async => utf8.decode(
        await (await file.content(onProgress: progress)).readAsBytes(),
        allowMalformed: true,
      ),
    );
    file.close();
    if (text == null || !mounted) return;
    setState(() {
      _text.text = text;
      if (_title.text.isEmpty) _title.text = file.title;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final isEmpty = _text.text.trim().isEmpty;
    InputDecoration plain(String hint) => InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: colors.textLighter),
      border: InputBorder.none,
      isCollapsed: true,
    );
    return ToolFrame(
      title: 'Text to PDF',
      canPop: isEmpty,
      actions: [
        RoundButtonComponent(
          icon: const HugeIcon(
            icon: HugeIcons.strokeRoundedFile01,
            strokeWidth: 1.9,
          ),
          tooltip: 'Open a text file',
          onTap: _open,
        ),
      ],
      settings: Column(
        children: [
          SegmentedComponent<bool>(
            segments: const [(false, 'Modern'), (true, 'Classic')],
            selected: _isSerif,
            onChanged: (value) => setState(() => _isSerif = value),
          ),
          const SizedBox(height: 10),
          SettingSlider(
            label: 'Size',
            value: _size,
            min: 8,
            max: 28,
            describe: (value) => '${value.round()}',
            onChanged: (value) => setState(() => _size = value),
          ),
        ],
      ),
      actionLabel: 'Make PDF',
      onAction: isEmpty ? null : _save,
      body: Builder(
        builder: (context) => ListView(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + ToolInset.of(context)),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              constraints: const BoxConstraints(minHeight: 340),
              decoration: BoxDecoration(
                color: colors.fillLight,
                borderRadius: BorderRadius.circular(Radii.button),
              ),
              child: Column(
                children: [
                  TextField(
                    contextMenuBuilder: (_, state) =>
                        GlassTextMenu(state: state),
                    controller: _title,
                    textCapitalization: TextCapitalization.sentences,
                    style: TextStyles.h1.copyWith(color: colors.textBase),
                    decoration: plain('Title'),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    contextMenuBuilder: (_, state) =>
                        GlassTextMenu(state: state),
                    controller: _text,
                    maxLines: null,
                    minLines: 10,
                    keyboardType: TextInputType.multiline,
                    textCapitalization: TextCapitalization.sentences,
                    style: TextStyles.body.copyWith(
                      color: colors.textBase,
                      height: 1.5,
                    ),
                    decoration: plain('Write or paste your text here'),
                    onChanged: (_) => setState(() {}),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final title = _title.text.trim();
    final name = '${title.isEmpty ? 'Text' : title}.pdf';
    final file = await runJob(context, 'Working…', (_) async {
      final print = PagePrint(pageTitle: (_) => '', picture: (_) => null);
      final items = PagePrint.plain(print, title, _text.text, _size);
      return PdfEngine.instance.compose(
        items,
        icons: await PrintIcon.drawAll(print.icons),
        title: title,
        font: _isSerif ? 'serif' : 'sans',
        name: 'text.pdf',
      );
    });
    if (file == null || !mounted) return;
    await showResults(context, [ToolResult(file, name)], closesPage: true);
  }
}
