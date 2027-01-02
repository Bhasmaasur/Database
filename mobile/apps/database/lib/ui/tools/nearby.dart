import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:database/services/pdf/pdf_engine.dart';
import 'package:database/ui/tools/file_picker_page.dart';
import 'package:database/ui/tools/file_studio.dart';
import 'package:database/ui/tools/pdf_tool.dart';
import 'package:database/ui/tools/result_page.dart';
import 'package:database/ui/tools/tool_file.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:database/ui/tools/workshop.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:vault_configuration/private_transfer.dart';
import 'package:vault_crypto_api/vault_crypto_api.dart';

typedef _Stroke = (int, List<Offset>);

class NearbyPage extends StatefulWidget {
  const NearbyPage(this.tool, {super.key});
  final PdfTool tool;
  @override
  State<NearbyPage> createState() => _NearState();
}

bool _private(InternetAddress address) {
  final b = address.rawAddress;
  return b.length == 4 &&
      (b.first == 10 ||
          (b.first == 192 && b[1] == 168) ||
          (b.first == 172 && b[1] >= 16 && b[1] <= 31));
}

const _limit = 8 * 1024 * 1024;
const _colors = [
  Color(0xff142339),
  Color(0xff007aff),
  Color(0xffff453a),
  Color(0xff279959),
  Color(0xff9448dd),
];

class _NearState extends State<NearbyPage> {
  ServerSocket? server;
  Socket? peer;
  bool get board => widget.tool == PdfTool.board;
  String status =
      'Connect two phones on the same trusted Wi-Fi. Keep the invitation private.';
  String? invite;
  Uint8List? key;
  bool ready = false, busy = false, receiving = false;
  final code = TextEditingController();
  final strokes = <_Stroke>[];
  int color = 0;
  _Stroke? drawing;
  Timer? timer;
  void stop() {
    timer?.cancel();
    unawaited(server?.close());
    server = null;
    peer?.destroy();
    peer = null;
    invite = null;
    key = null;
    ready = false;
    busy = false;
  }

  @override
  void dispose() {
    stop();
    code.dispose();
    super.dispose();
  }

  void disconnected([String message = 'Disconnected']) {
    stop();
    if (mounted) setState(() => status = message);
  }

  Future<void> connect(bool host) async {
    if (busy) return;
    setState(() {
      busy = true;
      status = 'Connecting…';
    });
    try {
      if (host) {
        final networks = await NetworkInterface.list(
          type: InternetAddressType.IPv4,
        );
        final local = networks
            .where(
              (e) => !e.name.startsWith('rmnet') && !e.name.startsWith('tun'),
            )
            .expand((e) => e.addresses)
            .firstWhere(_private);
        final socket = await ServerSocket.bind(local, 0);
        if (!mounted) {
          await socket.close();
          return;
        }
        server = socket;
        key = CryptoUtil.generateKey();
        invite = '${local.address}:${socket.port}:${base64Url.encode(key!)}';
        setState(
          () => status =
              'Paste this invitation on the other phone within two minutes.',
        );
        timer = Timer(
          const Duration(minutes: 2),
          () => disconnected('Invitation expired'),
        );
        socket.listen((s) {
          if (!mounted || peer != null || !_private(s.remoteAddress)) {
            s.destroy();
            return;
          }
          listen(s, true);
        }, onError: (_) => disconnected());
      } else {
        final parts = code.text.trim().split(':');
        final address = InternetAddress(parts[0]);
        if (!_private(address) || parts.length != 3) {
          throw const FormatException();
        }
        key = base64Url.decode(parts[2]);
        if (key!.length != 32) throw const FormatException();
        final socket = await Socket.connect(
          address,
          int.parse(parts[1]),
          timeout: const Duration(seconds: 8),
        );
        if (!mounted) {
          socket.destroy();
          return;
        }
        code.clear();
        listen(socket, false);
        send({'type': 'hello', 'board': board});
      }
    } catch (_) {
      disconnected('Check Wi-Fi and the invitation, then try again.');
    }
  }

  void listen(Socket socket, bool host) {
    peer = socket;
    timer?.cancel();
    timer = Timer(
      const Duration(seconds: 12),
      () => disconnected('Connection timed out'),
    );
    final buffer = BytesBuilder(copy: false);
    socket.listen(
      (chunk) {
        if (peer != socket) return;
        try {
          var start = 0;
          for (int i = 0; i < chunk.length; i++) {
            if (chunk[i] != 10) continue;
            buffer.add(Uint8List.sublistView(chunk, start, i));
            start = i + 1;
            final frame = ascii.decode(buffer.takeBytes()).split('.');
            final nonce = base64Decode(frame.first);
            if (frame.length != 2 || nonce.length != 24) {
              throw const FormatException();
            }
            final bytes = CryptoUtil.decryptSync(
              base64Decode(frame.last),
              key!,
              nonce,
            );
            final data = jsonDecode(utf8.decode(bytes)) as Map;
            if (!ready) {
              if (data['type'] != (host ? 'hello' : 'ok') ||
                  data['board'] != board) {
                throw const FormatException();
              }
              timer?.cancel();
              unawaited(server?.close());
              server = null;
              invite = null;
              if (host) send({'type': 'ok', 'board': board});
              setState(() {
                ready = true;
                busy = false;
                status = 'Connected  ·  ${socket.remoteAddress.address}';
              });
              if (board) {
                for (final s in strokes) {
                  broadcast(s);
                }
              }
            } else if (board && data['type'] == 'stroke') {
              final index = data['color'] as int;
              final raw = data['points'] as List;
              if (index < 0 ||
                  index >= _colors.length ||
                  raw.length > 4096 ||
                  strokes.length >= 5000) {
                throw const FormatException();
              }
              final points = raw
                  .cast<List>()
                  .map(
                    (xy) => Offset(
                      (xy[0] as num).clamp(0, 1).toDouble(),
                      (xy[1] as num).clamp(0, 1).toDouble(),
                    ),
                  )
                  .toList();
              setState(() => strokes.add((index, points)));
            } else if (board && data['type'] == 'clear') {
              setState(strokes.clear);
            } else if (!board && data['type'] == 'file' && !receiving) {
              final bytes = base64Decode(data['bytes'] as String);
              if (bytes.length > _limit) throw const FormatException();
              final name = p
                  .basename(data['name'] as String)
                  .replaceAll(RegExp(r'[^a-zA-Z0-9 _.-]'), '_');
              if (name.length > 200 ||
                  name.isEmpty ||
                  name == '.' ||
                  name == '..') {
                throw const FormatException();
              }
              unawaited(receive(name, bytes));
            }
          }
          buffer.add(Uint8List.sublistView(chunk, start));
          if (buffer.length > (board ? 512000 : 17000000)) {
            throw const FormatException();
          }
        } catch (_) {
          disconnected('Invitation or message could not be verified.');
        }
      },
      onDone: () {
        if (peer == socket) disconnected();
      },
      onError: (_) {
        if (peer == socket) disconnected();
      },
    );
  }

  void send(Map<String, dynamic> data) {
    final packet = CryptoUtil.encryptSync(utf8.encode(jsonEncode(data)), key!);
    peer!.write(
      '${base64Encode(packet.nonce!)}.${base64Encode(packet.encryptedData!)}\n',
    );
  }

  Future<void> receive(String name, Uint8List data) async {
    receiving = true;
    try {
      final file = await writtenCopy(data, p.extension(name));
      if (!mounted) {
        deleteLater([file]);
        return;
      }
      await showResults(context, [
        ToolResult(file, name),
      ], note: 'Received from a nearby phone');
    } catch (_) {
      if (mounted) showToolMessage(context, 'Could not receive file');
    } finally {
      receiving = false;
    }
  }

  Future<void> share() async {
    final socket = peer;
    final files = await pickToolFiles(
      context,
      title: 'Send a file',
      kinds: const {},
      kindName: 'files',
    );
    if (files.isEmpty) return;
    final source = files.single;
    try {
      if (!mounted) return;
      final sent = await runJob(context, 'Sending…', (progress) async {
        final file = await source.content(onProgress: progress);
        if (await file.length() > _limit) {
          throw const PdfProblem('Choose a file up to 8 MB.');
        }
        final data = await file.readAsBytes();
        if (peer != socket || socket == null) {
          throw const PdfProblem('Connection ended.');
        }
        send({
          'type': 'file',
          'name': source.name,
          'bytes': base64Encode(data),
        });
        await socket.flush();
        return true;
      });
      if (sent == true && mounted) showToolMessage(context, 'File sent');
    } finally {
      source.close();
    }
  }

  void broadcast(_Stroke s) {
    if (ready) {
      send({
        'type': 'stroke',
        'color': s.$1,
        'points': [
          for (final p in s.$2) [p.dx, p.dy],
        ],
      });
    }
  }

  Future<void> save() async {
    final pdf = await runJob(context, 'Saving…', (_) async {
      final image = await savePicture(
        const Size.square(400),
        1600,
        _Ink(strokes).paint,
      );
      try {
        return await imagePages([image]);
      } finally {
        deleteLater([image]);
      }
    });
    if (pdf != null && mounted) {
      await showResults(context, [ToolResult(pdf, 'Whiteboard.pdf')]);
    }
  }

  @override
  Widget build(BuildContext context) => ToolFrame(
    title: widget.tool.title,
    actionLabel: board ? 'Save PDF' : 'Send a file',
    onAction: board
        ? save
        : ready
        ? share
        : null,
    body: Builder(
      builder: (ctx) => ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, ToolInset.of(ctx) + 18),
        children: [
          if (board) ...[
            AspectRatio(
              aspectRatio: 1,
              child: LayoutBuilder(
                builder: (c, box) {
                  Offset point(Offset a) => Offset(
                    (a.dx / box.maxWidth).clamp(0, 1),
                    (a.dy / box.maxHeight).clamp(0, 1),
                  );
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: GestureDetector(
                      onPanStart: (d) => setState(() {
                        drawing = (color, [point(d.localPosition)]);
                        strokes.add(drawing!);
                      }),
                      onPanUpdate: (d) {
                        if (drawing != null && drawing!.$2.length < 4096) {
                          setState(
                            () => drawing!.$2.add(point(d.localPosition)),
                          );
                        }
                      },
                      onPanEnd: (_) {
                        if (drawing != null) broadcast(drawing!);
                        drawing = null;
                      },
                      child: CustomPaint(
                        painter: _Ink(strokes),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  );
                },
              ),
            ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final (i, c) in _colors.indexed)
                  InkWell(
                    onTap: () => setState(() => color = i),
                    child: Padding(
                      padding: const EdgeInsets.all(7),
                      child: CircleAvatar(
                        radius: color == i ? 16 : 11,
                        backgroundColor: c,
                      ),
                    ),
                  ),
                TextButton(
                  onPressed: () {
                    setState(strokes.clear);
                    if (ready) send({'type': 'clear'});
                  },
                  child: const Text('Clear'),
                ),
              ],
            ),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text(status),
          ),
          if (invite != null) ...[
            SelectableText(invite!),
            TextButton(
              onPressed: () async {
                await copyPrivateText(invite!);
              },
              child: const Text('Copy invitation'),
            ),
          ],
          if (ready || busy)
            OutlinedButton(
              onPressed: () => disconnected(),
              child: const Text('Disconnect'),
            )
          else ...[
            OutlinedButton(
              onPressed: () => connect(true),
              child: const Text('Create invitation'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: code,
              autocorrect: false,
              decoration: const InputDecoration(
                hintText: 'Paste an invitation',
              ),
            ),
            TextButton(
              onPressed: () => connect(false),
              child: const Text('Join'),
            ),
            Text(
              board
                  ? 'Joining shares the drawings on both screens.'
                  : 'Up to 8 MB per file. Save only documents you trust.',
            ),
          ],
        ],
      ),
    ),
  );
}

class _Ink extends CustomPainter {
  _Ink(this.strokes);
  final List<_Stroke> strokes;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(const Color(0xffffffff), BlendMode.src);
    final pen = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = size.width * .009;
    for (final stroke in strokes) {
      pen.color = _colors[stroke.$1];
      for (int i = 1; i < stroke.$2.length; i++) {
        canvas.drawLine(
          stroke.$2[i - 1] * size.width,
          stroke.$2[i] * size.width,
          pen,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Ink old) => true;
}
