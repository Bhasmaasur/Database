part of 'workshop.dart';

Future<void> createLocal(BuildContext context, PdfTool tool) async {
  if (const {
    PdfTool.invoice,
    PdfTool.pos,
    PdfTool.rich,
    PdfTool.board,
    PdfTool.share,
  }.contains(tool)) {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => tool == PdfTool.share || tool == PdfTool.board
            ? NearbyPage(tool)
            : _CreatePage(tool),
      ),
    );
    return;
  }
  final kinds = switch (tool) {
    PdfTool.fromCsv => {'.csv'},
    PdfTool.excel => {'.xlsx'},
    PdfTool.slides => {'.pptx'},
    PdfTool.ebook => {'.epub'},
    PdfTool.markdown => {'.md', '.markdown', '.txt'},
    PdfTool.fromHtml => {'.html', '.htm'},
    PdfTool.transcribe => mediaKinds,
    PdfTool.fromTiff => {'.tiff', '.tif'},
    _ => throw ArgumentError(tool),
  };
  final files = await pickToolFiles(
    context,
    title: tool.title,
    kinds: kinds,
    kindName: tool == PdfTool.transcribe
        ? 'audio or video with English speech'
        : kinds.join(' or '),
  );
  if (files.isEmpty || !context.mounted) return;
  final source = files.single;
  try {
    final result = await runJob(
      context,
      tool == PdfTool.transcribe
          ? 'Transcribing English speech…'
          : 'Converting…',
      (progress) async {
        final input = await source.content(onProgress: progress);
        if (tool == PdfTool.transcribe) {
          final pcm = await _target('audio.pcm');
          final model = p.join(
            (await getApplicationSupportDirectory()).path,
            'speech-en-015',
          );
          try {
            await PdfEngine.instance.run<Object?>('voice.decode', {
              'path': input.path,
              'model': model,
              'out': pcm.path,
            });
            final text = await transcribe(model, pcm.path);
            if (text.trim().isEmpty) {
              throw const PdfProblem('No English speech recognized.');
            }
            return await printText(source.title, text);
          } finally {
            deleteLater([pcm]);
          }
        }
        if (await input.length() > 32 * 1024 * 1024) {
          throw const PdfProblem('Choose a file under 32 MB.');
        }
        if (tool == PdfTool.fromTiff) {
          final folder = (await _target('frames')).parent;
          try {
            return await imagePages(await _frames(input, folder));
          } finally {
            await folder.delete(recursive: true);
          }
        }
        if (tool == PdfTool.markdown) {
          return _markdown(source.title, await input.readAsString());
        }
        final body = await _layout(input, tool);
        if (body.trim().isEmpty) {
          throw const PdfProblem('No printable content found.');
        }
        return _print(body);
      },
    );
    if (result != null && context.mounted) {
      await showResults(
        context,
        [ToolResult(result, '${source.title}.pdf')],
        original: source.stored,
        note: switch (tool) {
          PdfTool.transcribe =>
            'Offline English transcript. Check names and numbers.',
          PdfTool.slides ||
          PdfTool.excel ||
          PdfTool.ebook ||
          PdfTool.fromHtml => 'Reformatted text and tables',
          _ => null,
        },
      );
    }
  } finally {
    source.close();
  }
}

Future<List<File>> _frames(File input, Directory folder) => Isolate.run(() {
  final decoder = img.TiffDecoder();
  final info = decoder.startDecode(input.readAsBytesSync());
  if (info == null ||
      decoder.numFrames() == 0 ||
      decoder.numFrames() > 120 ||
      info.images.any((i) => i.width * i.height > 24000000)) {
    throw const PdfProblem('Unsupported TIFF or too many pixels.');
  }
  return [
    for (int i = 0; i < decoder.numFrames(); i++)
      File(p.join(folder.path, '$i.png'))
        ..writeAsBytesSync(img.encodePng(decoder.decodeFrame(i)!)),
  ];
});

Future<File> _markdown(String title, String body) => PageExport.write(
  PageContent(title: title, blocks: Markdown.read(body)),
  PageFormat.pdf,
);
Future<File> _print(String body) => PdfEngine.instance.write(
  '''<!doctype html><html><head><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'"><style>
body{font:15px/1.55 sans-serif;color:#182439;overflow-wrap:anywhere}table{width:100%;border-collapse:collapse;table-layout:fixed;font-size:13px}th,td{padding:8px;text-align:left;border-bottom:1px solid #dce0e7}th{background:#edf4ff;color:#18427a}tr{break-inside:avoid}h1{letter-spacing:-1px}h2{color:#0060d3}pre{white-space:pre-wrap}section+section{break-before:page}.amount{text-align:right}</style></head><body>$body</body></html>''',
  name: 'document.pdf',
);

String _table(List<List<String>> rows) {
  final html = StringBuffer('<table>');
  for (final (i, row) in rows.indexed) {
    final cell = i == 0 ? 'th' : 'td';
    html.write('<tr>');
    for (final item in row) {
      html.write('<$cell>${esc(item)}</$cell>');
    }
    html.write('</tr>');
  }
  return '$html</table>';
}

Future<String> _layout(File input, PdfTool tool) => Isolate.run(() {
  if (tool == PdfTool.fromHtml) return safeBody(input.readAsStringSync());
  if (tool == PdfTool.fromCsv) {
    return _table(Csv.read(input.readAsStringSync()));
  }
  final doc = OfficeFile(input.readAsBytesSync(), switch (tool) {
    PdfTool.excel => 'xlsx',
    PdfTool.slides => 'pptx',
    _ => 'epub',
  });
  if (tool == PdfTool.ebook) {
    return doc.rows.map((r) => '<p>${esc(r.text)}</p>').join();
  }
  final groups = <String, List<OfficeRow>>{};
  for (final r in doc.rows) {
    (groups[r.label.split(' · ').first] ??= []).add(r);
  }
  final result = StringBuffer();
  for (final group in groups.entries) {
    result.write('<section><h2>${esc(group.key)}</h2>');
    if (tool == PdfTool.excel) {
      final records = <String, Map<String, String>>{};
      final cols = <String>{};
      for (final r in group.value) {
        final match = RegExp(
          r'([A-Z]+)(\d+)',
        ).firstMatch(r.label.split(' · ')[1]);
        if (match == null) continue;
        cols.add(match[1]!);
        (records[match[2]!] ??= {})[match[1]!] = r.text;
      }
      final keys = cols.toList()
        ..sort(
          (a, b) => a.length == b.length
              ? a.compareTo(b)
              : a.length.compareTo(b.length),
        );
      if (keys.length * records.length > 200000) {
        throw const PdfProblem('Choose a smaller spreadsheet.');
      }
      for (int i = 0; i < keys.length; i += 7) {
        final subset = keys.skip(i).take(7);
        result.write(
          _table([
            ['', ...subset],
            for (final row in records.entries)
              [row.key, for (final key in subset) row.value[key] ?? ''],
          ]),
        );
      }
    } else {
      for (final r in group.value) {
        result.write('<p>${esc(r.text)}</p>');
      }
    }
    result.write('</section>');
  }
  return result.toString();
});

class _CreatePage extends StatefulWidget {
  const _CreatePage(this.tool);
  final PdfTool tool;
  @override
  State<_CreatePage> createState() => _CreateState();
}

class _CreateState extends State<_CreatePage> {
  final title = TextEditingController(),
      body = TextEditingController(),
      seller = TextEditingController(),
      buyer = TextEditingController(),
      sellerId = TextEditingController(),
      buyerId = TextEditingController();
  final item = TextEditingController(),
      qty = TextEditingController(text: '1'),
      rate = TextEditingController(),
      tax = TextEditingController(text: '0');
  final lines = <(String, int, int, int)>[];
  bool interstate = false;
  bool get rich => widget.tool == PdfTool.rich;
  bool get invoice => widget.tool == PdfTool.invoice;
  int get subtotal => lines.fold(0, (s, r) => s + r.$2 * r.$3);
  int gst((String, int, int, int) r) => (r.$2 * r.$3 * r.$4 + 5000) ~/ 10000;
  int get taxes => lines.fold(0, (s, r) => s + gst(r));
  String money(int n) => (n / 100).toStringAsFixed(2);
  @override
  void dispose() {
    for (final c in [
      title,
      body,
      seller,
      buyer,
      sellerId,
      buyerId,
      item,
      qty,
      rate,
      tax,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget field(
    TextEditingController c,
    String label, {
    bool number = false,
    int? rows = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: c,
      minLines: rows == null ? 8 : 1,
      maxLines: rows,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : rows == 1
          ? TextInputType.text
          : TextInputType.multiline,
      decoration: InputDecoration(
        labelText: label,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
  );
  void wrap(String before, [String after = '']) {
    final s = body.selection;
    final start = s.isValid ? s.start : body.text.length,
        end = s.isValid ? s.end : start;
    final value = body.text;
    body.value = TextEditingValue(
      text: value.replaceRange(
        start,
        end,
        '$before${value.substring(start, end)}$after',
      ),
      selection: TextSelection.collapsed(offset: end + before.length),
    );
  }

  bool add() {
    final count = int.tryParse(qty.text) ?? 0;
    int parse(String s) => RegExp(r'^\d{1,8}(\.\d{1,2})?$').hasMatch(s)
        ? (double.parse(s) * 100).round()
        : -1;
    final cost = parse(rate.text), percent = parse(tax.text);
    if (item.text.trim().isEmpty ||
        count <= 0 ||
        count > 9999 ||
        cost < 0 ||
        percent < 0 ||
        percent > 10000) {
      showToolMessage(
        context,
        'Enter an item, whole quantity, price and tax rate from 0 to 100.',
      );
      return false;
    }
    setState(() {
      lines.add((item.text.trim(), count, cost, percent));
      item.clear();
      qty.text = '1';
      rate.clear();
    });
    return true;
  }

  @override
  Widget build(BuildContext context) => ToolFrame(
    title: widget.tool.title,
    actionLabel: 'Create PDF',
    onAction: save,
    body: Builder(
      builder: (ctx) => ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, ToolInset.of(ctx) + 22),
        children: [
          field(
            title,
            rich
                ? 'Document title'
                : invoice
                ? 'Invoice number'
                : 'Receipt number',
          ),
          if (rich) ...[
            Wrap(
              children: [
                for (final v in [
                  ('Heading', '## ', ''),
                  ('Bold', '**', '**'),
                  ('Italic', '*', '*'),
                  ('List', '- ', ''),
                ])
                  TextButton(
                    onPressed: () => wrap(v.$2, v.$3),
                    child: Text(v.$1),
                  ),
              ],
            ),
            field(body, 'Write in Markdown', rows: null),
            const Text(
              'Select words and apply formatting above. The PDF preview shows the final layout.',
            ),
          ] else ...[
            field(seller, 'Business name and address', rows: 3),
            if (invoice) ...[
              field(sellerId, 'Business GSTIN'),
              field(buyer, 'Customer and address', rows: 3),
              field(buyerId, 'Customer GSTIN, if applicable'),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: interstate,
                onChanged: (v) => setState(() => interstate = v),
                title: const Text('Interstate sale (IGST)'),
              ),
            ],
            for (final (i, r) in lines.indexed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(r.$1),
                subtitle: Text('${r.$2} × ₹${money(r.$3)}  ·  ${money(r.$4)}%'),
                trailing: TextButton(
                  onPressed: () => setState(() => lines.removeAt(i)),
                  child: const Text('Remove'),
                ),
              ),
            const SizedBox(height: 12),
            field(item, 'Product or service'),
            Row(
              children: [
                Expanded(child: field(qty, 'Qty', number: true)),
                const SizedBox(width: 6),
                Expanded(flex: 2, child: field(rate, 'Price ₹', number: true)),
                const SizedBox(width: 6),
                Expanded(child: field(tax, 'GST %', number: true)),
              ],
            ),
            OutlinedButton(onPressed: add, child: const Text('Add item')),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text(
                'Total   ₹${money(subtotal + taxes)}',
                style: TextStyles.h2,
              ),
            ),
            const Text(
              'Enter prices before tax. Check the rates and required details before issuing a receipt.',
            ),
          ],
        ],
      ),
    ),
  );
  Future<void> save() async {
    if (rich && body.text.trim().isEmpty) {
      showToolMessage(context, 'Enter some text first');
      return;
    }
    if (!rich &&
        (lines.isEmpty || item.text.isNotEmpty || rate.text.isNotEmpty) &&
        !add()) {
      return;
    }
    final name = rich
        ? 'Document'
        : invoice
        ? 'GST invoice'
        : 'Receipt';
    final result = await runJob(context, 'Creating…', (_) async {
      if (rich) return _markdown(title.text, body.text);
      final table = _table([
        ['Item', 'Qty', 'Price', 'GST %', 'Amount'],
        for (final r in lines)
          [
            r.$1,
            '${r.$2}',
            money(r.$3),
            money(r.$4),
            money(r.$2 * r.$3 + gst(r)),
          ],
      ]);
      final taxText = invoice && !interstate
          ? 'CGST  ${money(taxes ~/ 2)}<br>SGST  ${money(taxes - taxes ~/ 2)}'
          : '${invoice ? "IGST" : "GST"}  ${money(taxes)}';
      return _print(
        '<h1>${esc(seller.text)}</h1>${esc(sellerId.text)}<h2>$name  ${esc(title.text)}</h2>${DateTime.now().toIso8601String().substring(0, 10)}<p>${esc(buyer.text)}<br>${esc(buyerId.text)}</p>$table<div class="amount"><p>Subtotal  ${money(subtotal)}<br>$taxText</p><h2>Total INR  ${money(subtotal + taxes)}</h2></div>',
      );
    });
    if (result != null && mounted) {
      await showResults(context, [ToolResult(result, '$name.pdf')]);
    }
  }
}
