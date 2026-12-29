part of 'workshop.dart';

/// Keep model and passage vectors off the UI thread and index each page once.
void _searchWorker((SendPort, TransferableTypedData?) init) {
  final port = ReceivePort();
  Potion? model;
  try {
    final data = init.$2?.materialize();
    if (data != null) model = Potion(data.asByteData());
  } on Object {
    /* retain keyword matching */
  }
  final index = PassageIndex(model);
  init.$1.send((port.sendPort, model != null));
  port.listen((dynamic message) {
    if (message is Map<int, String>) {
      for (final page in message.entries) {
        index.put(page.key, page.value);
      }
    } else if (message is (int, String)) {
      try {
        init.$1.send((message.$1, index.answer(message.$2)));
      } on Object {
        init.$1.send((message.$1, 'Try a shorter name or phrase.'));
      }
    }
  });
}

class AskPage extends StatefulWidget {
  const AskPage(this.file, {super.key, this.document});
  final ToolFile file;
  final OpenPdf? document;
  @override
  State<AskPage> createState() => _AskState();
}

class _AskState extends State<AskPage> {
  final _controller = TextEditingController();
  final _events = ReceivePort();
  Isolate? _worker;
  SendPort? _send;
  final _questions = <String>[];
  final _answers = <int, String>{};
  final _clock = Stopwatch()..start();
  bool _done = false, _hasText = false, _ai = false, _paused = false;
  int _lastRefresh = 0, _skipped = 0;
  String _status = 'Opening on this phone…';
  double? _progress;
  Completer<void>? _resume;
  OpenPdf? _unlocked;
  late final ToolFile _file = widget.file;
  late final bool _ownsFile = widget.document == null;
  late final Future<void> _reading;

  @override
  void initState() {
    super.initState();
    _reading = _read();
  }

  @override
  void dispose() {
    _resume?.complete();
    _events.close();
    _worker?.kill(priority: Isolate.immediate);
    if (_ownsFile) {
      final file = _file;
      unawaited(
        _reading.whenComplete(() async {
          await _unlocked?.close();
          file.close();
        }),
      );
    }
    _controller.dispose();
    super.dispose();
  }

  Future<void> _startWorker() async {
    TransferableTypedData? data;
    try {
      data = TransferableTypedData.fromList([
        await rootBundle.load('assets/models/potion.bin'),
      ]);
    } on Object {
      /* retain keyword search */
    }
    if (!mounted) return;
    final ready = Completer<void>();
    _events.listen((dynamic reply) {
      if (reply is (SendPort, bool)) {
        _send = reply.$1;
        _ai = reply.$2;
        ready.complete();
      } else if (mounted && reply is (int, String)) {
        setState(() => _answers[reply.$1] = reply.$2);
      }
    });
    final worker = await Isolate.spawn(_searchWorker, (_events.sendPort, data));
    if (!mounted) {
      worker.kill(priority: Isolate.immediate);
      return;
    }
    _worker = worker;
    await ready.future.timeout(const Duration(seconds: 12));
  }

  void _update(String message, {double? progress}) {
    if (!mounted) return;
    setState(() {
      _status = message;
      _progress = progress;
    });
  }

  void _refresh({bool all = false}) {
    if (!_hasText || _questions.isEmpty || !mounted) return;
    if (!all &&
        _lastRefresh > 0 &&
        _clock.elapsedMilliseconds - _lastRefresh < 1400) {
      return;
    }
    _lastRefresh = _clock.elapsedMilliseconds + 1;
    for (int i = _questions.length - 1; i >= 0; i--) {
      if (!all && i != _questions.length - 1 && _answers.containsKey(i)) {
        continue;
      }
      _send?.send((i, _questions[i]));
    }
  }

  void _add(Map<int, String> pages) {
    if (pages.isEmpty || !mounted) return;
    _hasText = true;
    _send?.send(pages);
    _refresh();
  }

  Future<void> _pausePoint() async {
    if (_paused && mounted) {
      _resume = Completer<void>();
      await _resume!.future;
      _resume = null;
    }
  }

  Future<void> _read() async {
    Directory? folder;
    ScanReader? reader;
    try {
      final file =
          widget.document?.file ??
          await _file.content(
            onProgress: (n, total) {
              if (total > 0) {
                _update('Opening file…', progress: (n / total).clamp(0, 1));
              }
            },
          );
      if (!mounted) return;
      await _startWorker();
      if (!mounted) return;
      final source = <String, Object?>{
        'path': file.path,
        'password': widget.document?.password,
      };
      int total = 1, from = 0;
      final scans = <int, String>{};
      while (mounted && from < total) {
        await _pausePoint();
        if (!mounted) return;
        TextBatch batch;
        try {
          batch = await readBatch(source, from);
        } on PdfProblem {
          if (!mounted || !_ownsFile || _unlocked != null || from != 0) rethrow;
          _unlocked = await openPdf(context, _file);
          if (_unlocked == null) {
            throw const PdfProblem(
              'Could not open the PDF. Check its password.',
            );
          }
          source['password'] = _unlocked!.password;
          continue;
        }
        if (!mounted) return;
        total = batch.total;
        final pages = <int, String>{};
        for (final (content, image) in batch.pages) {
          if (content.isNotEmpty) pages[from] = content;
          if (content.length < 40 || image && content.length < 180) {
            scans[from] = content;
          }
          from++;
        }
        _add(pages);
        _update('Reading text · $from of $total', progress: from / total);
      }
      if (!mounted) return;
      if (scans.isNotEmpty) {
        _refresh(all: true);
        folder = File(newPdfPath('page')).parent;
        await folder.create(recursive: true);
        reader = ScanReader();
        final numbers = scans.keys.toList();
        for (int i = 0; i < numbers.length && mounted; i += 3) {
          await _pausePoint();
          if (!mounted) return;
          final group = numbers.skip(i).take(3).toList();
          _update(
            'Reading scans · ${i + 1} of ${numbers.length}',
            progress: i / numbers.length,
          );
          await PdfEngine.instance.run<Object?>('local.scanBatch', {
            ...source,
            'pages': group,
            'folder': folder.path,
          });
          for (final n in group) {
            await _pausePoint();
            if (!mounted) return;
            final image = File(p.join(folder.path, '$n.png'));
            try {
              if (!await image.exists()) {
                _skipped++;
                continue;
              }
              final lines = await reader.lines(image);
              if (lines.isNotEmpty) {
                _add({
                  n: [scans[n], for (final row in lines) row[4]].join('\n'),
                });
              } else if (scans[n]!.isEmpty) {
                _skipped++;
              }
            } on Object {
              _skipped++;
            } finally {
              if (await image.exists()) await image.delete();
            }
          }
        }
      }
      _update(
        !_hasText
            ? 'No readable text found. Try a clearer scan.'
            : _skipped > 0
            ? '$_skipped scans could not be read. Showing available text.'
            : '${_ai ? "On-device AI" : "Keyword search"} · $total ${total == 1 ? "page" : "pages"}',
      );
    } on Object catch (e) {
      _update(
        _hasText
            ? 'Reading stopped. Showing available text.'
            : e is PdfProblem
            ? e.message
            : 'Could not read this PDF. Reopen it or try a smaller file.',
      );
    } finally {
      if (mounted) {
        setState(() => _done = true);
        _refresh(all: true);
      }
      await reader?.close();
      if (folder != null && await folder.exists()) {
        await folder.delete(recursive: true);
      }
    }
  }

  void _ask() {
    final q = _controller.text.trim();
    if (q.isEmpty || (_done && !_hasText)) return;
    _controller.clear();
    setState(() => _questions.add(q));
    if (_hasText) _send?.send((_questions.length - 1, q));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const PlainBarComponent(title: 'Ask a PDF'),
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _paused && !_done ? 'Paused · $_status' : _status,
                    style: TextStyles.mini.copyWith(
                      color: context.componentColors.textLight,
                    ),
                  ),
                ),
                if (!_done && _progress != null)
                  TextButton(
                    onPressed: () {
                      setState(() => _paused = !_paused);
                      if (!_paused) {
                        _resume?.complete();
                        _resume = null;
                      }
                    },
                    child: Text(_paused ? 'Resume' : 'Pause'),
                  ),
              ],
            ),
          ),
          if (!_done && !_paused) LinearProgressIndicator(value: _progress),
          Expanded(
            child: _questions.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(22),
                    children: const [
                      Text(
                        'Ask now. Matching passages include page numbers and update as more pages are read.',
                      ),
                    ],
                  )
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(16),
                    itemCount: _questions.length,
                    itemBuilder: (c, i) {
                      final id = _questions.length - 1 - i;
                      final answer =
                          _answers[id] ??
                          (_done && !_hasText
                              ? _status
                              : _hasText
                              ? 'Finding passages…'
                              : 'Waiting for readable text…');
                      return Container(
                        decoration: BoxDecoration(
                          color: c.componentColors.fillLight,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(16),
                        child: SelectableText('${_questions[id]}\n\n$answer'),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: TextField(
              controller: _controller,
              decoration: InputDecoration(
                hintText: 'Ask about this PDF',
                suffixIcon: IconButton(
                  tooltip: 'Ask',
                  onPressed: _ask,
                  icon: const HugeIcon(icon: HugeIcons.strokeRoundedArrowUp01),
                ),
              ),
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _ask(),
            ),
          ),
        ],
      ),
    ),
  );
}
