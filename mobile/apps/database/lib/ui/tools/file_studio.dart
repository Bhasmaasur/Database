import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:database/pages/page_print.dart';
import 'package:database/services/documents/document.dart';
import 'package:database/services/documents/document_kind.dart';
import 'package:database/services/documents/document_stream.dart';
import 'package:database/services/pdf/pdf_engine.dart';
import 'package:database/services/workbench/office.dart';
import 'package:database/ui/tools/clip_page.dart';
import 'package:database/ui/tools/result_page.dart';
import 'package:database/ui/tools/tool_file.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

const officeKinds = {
  '.docx',
  '.xlsx',
  '.pptx',
  '.odt',
  '.ods',
  '.odp',
  '.epub',
};

Future<File> writtenCopy(List<int> bytes, String extension) async {
  final target = File(
    newPdfPath('copy.${extension.replaceAll(RegExp('[^a-zA-Z0-9]'), '')}'),
  );
  await target.parent.create(recursive: true);
  return target.writeAsBytes(bytes);
}

Future<File> printText(String title, String text) async {
  final print = PagePrint(pageTitle: (_) => '', picture: (_) => null);
  final items = PagePrint.plain(print, title, text, 12);
  return PdfEngine.instance.compose(
    items,
    icons: await PrintIcon.drawAll(print.icons),
    title: title,
    name: 'text.pdf',
  );
}

Future<void> fileStudio(
  BuildContext context,
  ToolFile source, {
  bool raw = false,
  VoidCallback? external,
}) async {
  final stored = source.stored;
  final document =
      stored != null && DocumentKind.of(source.name) == DocumentKind.other
      ? StoredDocument(stored)
      : null;
  try {
    if (document != null) {
      final ext = p.extension(source.name).toLowerCase();
      final result = await runJob(context, 'Opening…', (progress) async {
        final stream = await document.stream();
        Object data = 'bytes';
        // The ZIP reader needs a complete archive. Keep the existing size
        // limit, but parse it from authenticated memory instead of a temp file.
        if (!raw &&
            officeKinds.contains(ext) &&
            stream.size <= 16 * 1024 * 1024) {
          final bytes = await stream.bytes(onProgress: progress);
          data = await _officeFromBytes(bytes, ext);
        } else if (!raw && stream.size <= 2 * 1024 * 1024) {
          final bytes = await stream.bytes(onProgress: progress);
          try {
            final text = utf8.decode(bytes);
            if (!text.contains('\x00')) {
              data = (
                text,
                bytes.length >= 3 &&
                    bytes[0] == 239 &&
                    bytes[1] == 187 &&
                    bytes[2] == 191,
              );
            }
          } on FormatException {
            // Use the byte viewer.
          }
        }
        final first = data == 'bytes'
            ? await stream.readAt(0, math.min(256, stream.size))
            : null;
        return (data, stream, first);
      });
      if (result == null || !context.mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _Studio(
            source,
            null,
            result.$1,
            external,
            stream: result.$2,
            first: result.$3,
          ),
        ),
      );
      return;
    }
    final file = await runJob(
      context,
      'Opening…',
      (progress) => source.content(onProgress: progress),
    );
    if (file == null || !context.mounted) return;
    final kind = DocumentKind.of(source.name);
    final ext = p.extension(source.name).toLowerCase();
    if (!raw && (kind == DocumentKind.video || kind == DocumentKind.audio)) {
      var showBytes = false;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (ctx) => ClipPage(
            source: source,
            file: file,
            onBytes: () {
              showBytes = true;
              Navigator.of(ctx).pop();
            },
          ),
        ),
      );
      if (showBytes != true || !context.mounted) return;
    }
    final data = await runJob(context, 'Reading…', (_) async {
      if (!raw && kind == DocumentKind.image) return 'image';
      if (!raw && await file.length() <= 16 * 1024 * 1024) {
        if (officeKinds.contains(ext)) {
          return await Isolate.run(() {
            try {
              return OfficeFile(file.readAsBytesSync(), ext.substring(1));
            } catch (_) {
              return 'bytes';
            }
          });
        }
        if (await file.length() <= 2 * 1024 * 1024 &&
            kind != DocumentKind.video &&
            kind != DocumentKind.audio) {
          try {
            final bytes = await file.readAsBytes();
            final text = utf8.decode(bytes);
            if (!text.contains('\x00')) {
              return (
                text,
                bytes.length >= 3 &&
                    bytes[0] == 239 &&
                    bytes[1] == 187 &&
                    bytes[2] == 191,
              );
            }
          } on FormatException catch (_) {}
        }
      }
      return 'bytes';
    });
    if (data == null || !context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _Studio(source, file, data, external),
      ),
    );
  } finally {
    document?.close();
    source.close();
  }
}

Future<Object> _officeFromBytes(Uint8List bytes, String ext) => Isolate.run(() {
  try {
    return OfficeFile(bytes, ext.substring(1));
  } catch (_) {
    return 'bytes';
  }
});

class _Studio extends StatefulWidget {
  const _Studio(
    this.source,
    this.file,
    this.data,
    this.external, {
    this.stream,
    this.first,
  });
  final ToolFile source;
  final File? file;
  final DocumentStream? stream;
  final Uint8List? first;
  final Object data;
  final VoidCallback? external;
  @override
  State<_Studio> createState() => _StudioState();
}

class _StudioState extends State<_Studio> {
  late final _input = TextEditingController(
    text: widget.data is (String, bool)
        ? (widget.data as (String, bool)).$1
        : '',
  );
  final _edits = <int, String>{};
  final _patch = <int, int>{};
  int _offset = 0;
  late final _length = widget.stream?.size ?? widget.file!.lengthSync();
  late Uint8List _page = widget.first ?? _read();
  int _turn = 0;
  bool _mirror = false, _gray = false, _square = false;
  String _search = '';
  bool _changed = false;
  static const _chunk = 256;
  Uint8List _read() {
    final input = widget.file!.openSync();
    try {
      return (input..setPositionSync(_offset)).readSync(_chunk);
    } finally {
      input.closeSync();
    }
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  String get _title => widget.source.title;
  String get _ext => p.extension(widget.source.name);
  String _hex(int n) => n.toRadixString(16).padLeft(2, '0').toUpperCase();
  Future<void> _save({bool pdf = false}) async {
    final data = widget.data;
    final ext = pdf
        ? '.pdf'
        : data == 'image'
        ? '.png'
        : _ext;
    final target = await runJob(context, 'Preparing copy…', (_) async {
      if (pdf) {
        final text = data is OfficeFile
            ? [
                for (final (i, row) in data.rows.indexed)
                  '${data.kind == 'xlsx' || data.kind == 'pptx' ? '${row.label}    ' : ''}${_edits[i] ?? row.text}',
              ].join('\n')
            : _input.text;
        return printText(_title, text);
      }
      if (data is OfficeFile) {
        final changes = Map.of(_edits);
        return writtenCopy(await _writeOffice(data, changes), ext);
      }
      if (data is (String, bool)) {
        return writtenCopy([
          if (data.$2) ...[239, 187, 191],
          ...utf8.encode(_input.text),
        ], ext);
      }
      if (data == 'image') {
        final file = await PdfEngine.instance.prepareImage(widget.file!);
        try {
          final bytes = await _transform(
            file.path,
            _turn,
            _mirror,
            _gray,
            _square,
          );
          return await writtenCopy(bytes, ext);
        } finally {
          if (file.path != widget.file!.path) {
            await ToolResult(file, '').delete();
          }
        }
      }
      final original = widget.file ?? await widget.source.content();
      final copy = await original.copy((await writtenCopy([], ext)).path);
      final out = await copy.open(mode: FileMode.append);
      try {
        for (final entry in _patch.entries) {
          await out.setPosition(entry.key);
          await out.writeByte(entry.value);
        }
      } finally {
        await out.close();
      }
      if (await copy.length() != _length) {
        throw const PdfProblem('The file size changed unexpectedly.');
      }
      return copy;
    });
    if (target == null || !mounted) return;
    await showResults(
      context,
      [ToolResult(target, '$_title copy$ext')],
      original: widget.source.stored,
      closesPage: true,
      note: pdf ? 'Text layout' : null,
    );
  }

  Future<void> _edit(
    int index,
    String text,
    String label, {
    bool hex = false,
  }) async {
    final field = TextEditingController(text: text)
      ..selection = TextSelection(baseOffset: 0, extentOffset: text.length);
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(label),
        content: TextField(
          controller: field,
          autofocus: true,
          maxLines: hex ? 1 : 6,
          maxLength: hex ? 2 : null,
          decoration: InputDecoration(hintText: hex ? '00 – FF' : 'Text'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              if (hex && !RegExp(r'^[\da-fA-F]{2}$').hasMatch(field.text)) {
                return;
              }
              Navigator.pop(ctx, field.text);
            },
            child: const Text('Done'),
          ),
        ],
      ),
    );
    if (value == null || !mounted) return;
    setState(() {
      if (hex) {
        _patch[index] = int.parse(value, radix: 16);
      } else {
        _edits[index] = value;
      }
      _changed = true;
    });
  }

  Widget _office(OfficeFile doc, double inset) {
    final shown = doc.rows.indexed
        .where(
          (item) =>
              (_edits[item.$1] ?? item.$2.text).toLowerCase().contains(_search),
        )
        .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'Find text',
              isDense: true,
            ),
            onChanged: (s) => setState(() => _search = s.toLowerCase()),
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: EdgeInsets.fromLTRB(16, 0, 16, inset + 24),
            itemCount: shown.length + 1,
            itemBuilder: (ctx, i) {
              if (i == 0) {
                return _hint(
                  'Tap text to edit. The preview shows content only. Edited paragraphs use their first text style. Formulas are read-only.',
                );
              }
              final (index, row) = shown[i - 1];
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  vertical: 4,
                  horizontal: 6,
                ),
                title: Text(
                  row.label,
                  style: TextStyles.mini.copyWith(
                    color: ctx.componentColors.primary,
                  ),
                ),
                subtitle: Text(
                  _edits[index] ?? row.text,
                  style: TextStyles.body.copyWith(
                    color: ctx.componentColors.textBase,
                  ),
                ),
                onTap: row.write == null
                    ? null
                    : () => _edit(index, _edits[index] ?? row.text, row.label),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _hint(String message) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Text(
      message,
      style: TextStyles.mini.copyWith(color: context.componentColors.textLight),
    ),
  );
  Widget _bytes(double inset) {
    Future<void> move(int value) async {
      final stream = widget.stream;
      if (stream == null) {
        setState(() {
          _offset = value;
          _page = _read();
        });
        return;
      }
      final next = await runJob(
        context,
        'Reading…',
        (_) => stream.readAt(value, math.min(_chunk, _length - value)),
      );
      if (mounted && next != null) {
        setState(() {
          _offset = value;
          _page = next;
        });
      }
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(16, 0, 16, inset + 24),
      children: [
        _hint(
          'Raw file  ·  $_length bytes\nNo layout preview in this mode. Changing bytes can make a file unreadable. Only a copy will be saved.',
        ),
        Row(
          children: [
            TextButton(
              onPressed: _offset == 0 ? null : () => move(_offset - _chunk),
              child: const Text('Back'),
            ),
            Expanded(
              child: Text(
                '${_length == 0 ? 0 : _offset + 1} – ${_offset + _page.length}',
                textAlign: TextAlign.center,
              ),
            ),
            TextButton(
              onPressed: _offset + _chunk >= _length
                  ? null
                  : () => move(_offset + _chunk),
              child: const Text('Next'),
            ),
          ],
        ),
        TextField(
          key: ValueKey(_offset),
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(hintText: 'Jump to byte number'),
          onSubmitted: (s) {
            final n = int.tryParse(s) ?? 0;
            if (n >= 1 && n <= _length) move((n - 1) ~/ _chunk * _chunk);
          },
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < _page.length; i += 8)
          Row(
            children: [
              for (var j = i; j < i + 8; j++)
                Expanded(
                  child: j >= _page.length
                      ? const SizedBox.shrink()
                      : TextButton(
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(0, 42),
                          ),
                          onPressed: () => _edit(
                            _offset + j,
                            _hex(_patch[_offset + j] ?? _page[j]),
                            'Byte ${_offset + j + 1}',
                            hex: true,
                          ),
                          child: Text(
                            _hex(_patch[_offset + j] ?? _page[j]),
                            style: TextStyle(
                              fontFamily: 'monospace',
                              color: _patch.containsKey(_offset + j)
                                  ? context.componentColors.primary
                                  : context.componentColors.textBase,
                            ),
                          ),
                        ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _image(double inset) {
    Widget photo = Image.file(
      widget.file!,
      cacheWidth: 1200,
      fit: BoxFit.contain,
      errorBuilder: (_, e, s) => const Text('Preview unavailable'),
    );
    if (_square) {
      photo = AspectRatio(
        aspectRatio: 1,
        child: ClipRect(
          child: FittedBox(fit: BoxFit.cover, child: photo),
        ),
      );
    }
    if (_gray) {
      photo = ColorFiltered(
        colorFilter: const ColorFilter.matrix([
          .3,
          .59,
          .11,
          0,
          0,
          .3,
          .59,
          .11,
          0,
          0,
          .3,
          .59,
          .11,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ]),
        child: photo,
      );
    }
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 12, 16, inset + 20),
      children: [
        SizedBox(
          height: MediaQuery.sizeOf(context).height * .4,
          child: Center(
            child: RotatedBox(
              quarterTurns: _turn,
              child: Transform.flip(flipX: _mirror, child: photo),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            ActionChip(
              label: const Text('Rotate'),
              onPressed: () => setState(() {
                _turn = (_turn + 1) % 4;
                _changed = true;
              }),
            ),
            FilterChip(
              label: const Text('Mirror'),
              selected: _mirror,
              onSelected: (v) => setState(() {
                _mirror = v;
                _changed = true;
              }),
            ),
            FilterChip(
              label: const Text('Square crop'),
              selected: _square,
              onSelected: (v) => setState(() {
                _square = v;
                _changed = true;
              }),
            ),
            FilterChip(
              label: const Text('Grayscale'),
              selected: _gray,
              onSelected: (v) => setState(() {
                _gray = v;
                _changed = true;
              }),
            ),
          ],
        ),
        _hint('Exports a still PNG. Large pictures may be resized.'),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    return ToolFrame(
      title: widget.source.name,
      canPop: !_changed,
      actions: [
        if (data is OfficeFile || data is (String, bool))
          RoundButtonComponent(
            icon: const HugeIcon(icon: HugeIcons.strokeRoundedDoc01),
            tooltip: 'Export text to PDF',
            onTap: () => _save(pdf: true),
          ),
        if (widget.external != null)
          RoundButtonComponent(
            icon: const HugeIcon(icon: HugeIcons.strokeRoundedArrowUpRight01),
            tooltip: 'Open original in another app',
            onTap: widget.external!,
          ),
      ],
      actionLabel: 'Save a copy',
      onAction: _save,
      body: Builder(
        builder: (ctx) {
          final inset = ToolInset.of(ctx);
          if (data is OfficeFile) return _office(data, inset);
          if (data == 'image') return _image(inset);
          if (data == 'bytes') return _bytes(inset);
          return Padding(
            padding: EdgeInsets.fromLTRB(18, 8, 18, inset + 14),
            child: TextField(
              controller: _input,
              expands: true,
              maxLines: null,
              textAlignVertical: TextAlignVertical.top,
              onChanged: (_) =>
                  _changed ? null : setState(() => _changed = true),
              decoration: const InputDecoration(border: InputBorder.none),
            ),
          );
        },
      ),
    );
  }
}

Future<Uint8List> _writeOffice(OfficeFile doc, Map<int, String> changes) =>
    Isolate.run(() => doc.save(changes));
Future<Uint8List> _transform(
  String path,
  int turns,
  bool mirror,
  bool gray,
  bool square,
) => Isolate.run(() {
  final bytes = File(path).readAsBytesSync();
  final info = img.findDecoderForData(bytes)?.startDecode(bytes);
  if (info == null || info.width * info.height > 24000000) {
    throw const PdfProblem('Try a smaller picture.');
  }
  var photo = img.bakeOrientation(img.decodeImage(bytes, frame: 0)!);
  if (mirror) photo = img.flipHorizontal(photo);
  if (turns != 0) photo = img.copyRotate(photo, angle: turns * 90);
  if (gray) photo = img.grayscale(photo);
  if (square) {
    final side = photo.width < photo.height ? photo.width : photo.height;
    photo = img.copyCrop(
      photo,
      x: (photo.width - side) ~/ 2,
      y: (photo.height - side) ~/ 2,
      width: side,
      height: side,
    );
  }
  return img.encodePng(photo);
});
