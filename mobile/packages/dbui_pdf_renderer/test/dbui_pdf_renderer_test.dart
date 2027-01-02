import "package:dbui_pdf_renderer/dbui_pdf_renderer.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel("io.dbui/pdf_renderer");
  final calls = <MethodCall>[];

  void respond(Future<Object?> Function(MethodCall call) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) {
          calls.add(call);
          return handler(call);
        });
  }

  void fail(String code, {String? message}) {
    respond(
      (call) async => throw PlatformException(code: code, message: message),
    );
  }

  setUp(calls.clear);

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test(
    'a range callback serves the requested offset only while open',
    () async {
      respond(
        (call) async => call.method == 'open'
            ? {
                'id': 9,
                'count': 1,
                'widths': [595.0],
                'heights': [842.0],
              }
            : null,
      );
      final doc = await VaultPdfRenderer.openRange(
        length: 8192,
        maxPages: 100,
        read: (offset, count) async {
          expect(offset, 4096);
          expect(count, 2);
          return Uint8List.fromList([11, 12]);
        },
      );
      final source = calls.single.arguments['source'];
      Future<Object?> read() async {
        const codec = StandardMethodCodec();
        ByteData? reply;
        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
              channel.name,
              codec.encodeMethodCall(
                MethodCall('read', {
                  'source': source,
                  'offset': 4096,
                  'count': 2,
                }),
              ),
              (data) => reply = data,
            );
        return codec.decodeEnvelope(reply!);
      }

      expect(await read(), [11, 12]);
      await doc.close();
      await expectLater(
        read(),
        throwsA(
          isA<PlatformException>().having(
            (error) => error.code,
            'code',
            'closed',
          ),
        ),
      );
    },
  );

  test("range opens without a file and measures distant pages once", () async {
    respond((call) async {
      if (call.method == 'open') {
        return {
          'id': 8,
          'count': 2000,
          'widths': [595.0],
          'heights': [842.0],
        };
      }
      if (call.method == 'pageSize') return [842.0, 595.0];
      return null;
    });
    final doc = await VaultPdfRenderer.openRange(
      length: 90000000,
      read: (offset, count) async => Uint8List(count),
      maxPages: 2000,
    );
    expect(calls.single.arguments['path'], isNull);
    expect(calls.single.arguments['bytes'], isNull);
    expect(doc.pageCount, 2000);
    expect(await doc.measure(0), isFalse);
    expect(await doc.measure(1999), isTrue);
    expect(await doc.measure(1999), isFalse);
    expect(doc.pageSizes.last, const Size(842, 595));
    expect(calls.last.arguments['page'], 2000);
    await doc.close();
    expect(calls.map((c) => c.method), ['open', 'pageSize', 'close']);
  });

  test("long local reads measure only unseen pages and cache sizes", () async {
    respond((call) async {
      if (call.method == 'open') {
        return {
          'id': 5,
          'count': 10000,
          'widths': List.filled(4, 595.0),
          'heights': List.filled(4, 842.0),
        };
      }
      if (call.method == 'pageSize') return [842.0, 595.0];
      return null;
    });
    final doc = await VaultPdfRenderer.open(
      '/tmp/long.pdf',
      maxPages: 10000,
      deferSizes: true,
    );
    expect(calls.single.arguments['deferSizes'], isTrue);
    expect(await doc.measure(3), isFalse);
    expect(await doc.measure(9999), isTrue);
    expect(await doc.measure(9999), isFalse);
    expect(doc.pageSizes.last, const Size(842, 595));
    await doc.close();
    expect(calls.map((c) => c.method), ['open', 'pageSize', 'close']);
  });

  test("open maps page sizes and renders through the document id", () async {
    respond((call) async {
      switch (call.method) {
        case "open":
          return {
            "id": 7,
            "widths": [595.0, 842.0],
            "heights": [842.0, 595.0],
          };
        case "render":
          return Uint8List.fromList([1, 2, 3]);
        default:
          return null;
      }
    });

    final document = await VaultPdfRenderer.open(
      "/tmp/a.pdf",
      password: "x",
      maxPages: 500,
    );
    expect(document.pageCount, 2);
    expect(document.pageSizes[1], const Size(842, 595));
    expect(calls.single.arguments, {
      "path": "/tmp/a.pdf",
      "password": "x",
      "maxPages": 500,
    });

    final bytes = await document.render(2, width: 100, height: 70);
    expect(bytes, [1, 2, 3]);
    expect(calls.last.arguments, {
      "id": 7,
      "page": 2,
      "width": 100,
      "height": 70,
    });

    await document.close();
    expect(calls.last.method, "close");
  });

  test("platform error codes become typed exceptions", () async {
    fail("password_required");
    await expectLater(
      VaultPdfRenderer.open("/tmp/a.pdf", maxPages: 500),
      throwsA(isA<PdfPasswordRequiredException>()),
    );

    fail("password_incorrect");
    await expectLater(
      VaultPdfRenderer.open("/tmp/a.pdf", password: "nope", maxPages: 500),
      throwsA(isA<PdfPasswordIncorrectException>()),
    );

    fail("password_unsupported");
    await expectLater(
      VaultPdfRenderer.open("/tmp/a.pdf", maxPages: 500),
      throwsA(isA<PdfPasswordUnsupportedException>()),
    );

    fail("invalid", message: "Unable to load");
    await expectLater(
      VaultPdfRenderer.open("/tmp/a.pdf", maxPages: 500),
      throwsA(
        isA<PdfException>().having(
          (e) => e.message,
          "message",
          "Unable to load",
        ),
      ),
    );
  });
}
