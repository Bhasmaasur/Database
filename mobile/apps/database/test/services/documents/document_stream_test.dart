import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:database/services/documents/document.dart';
import 'package:database/services/documents/document_server.dart';
import 'package:database/services/documents/document_stream.dart';
import 'package:database/services/files/working_copies.dart';
import 'package:database/src/rust/api/stream_api.dart';
import 'package:database/src/rust/frb_generated.dart';
import 'package:database/vault/remote_store.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show ExternalLibrary;
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_crypto_api/vault_crypto_api.dart';

import '../../test_utils/configuration_test_util.dart';
import '../../vault/vault_test_util.dart';

const chunkSize = DocumentStream.chunkSize;

/// A film of three and a half chunks, encrypted as it is in the cloud.
class Film extends Document {
  final Uint8List content;
  final File encrypted;
  final Uint8List key;
  final FileSeal seal;

  /// What was fetched so far.
  final fetched = <({int offset, int length})>[];
  bool isOffline = false;

  Film(this.content, this.encrypted, this.key, this.seal);

  static Future<Film> make(Directory directory, int size) async {
    final random = Random(4);
    final content = Uint8List(size);
    for (var i = 0; i < size; ++i) {
      content[i] = random.nextInt(256);
    }
    final plain = File('${directory.path}/plain')..writeAsBytesSync(content);
    final encrypted = File('${directory.path}/encrypted');
    final key = CryptoUtil.generateKey();
    final seal = await encryptFile(
      source: plain.path,
      target: encrypted.path,
      key: key,
    );
    return Film(content, encrypted, key, seal);
  }

  DocumentStream open({bool isOld = false}) => DocumentStream(
    cipherSize: encrypted.lengthSync(),
    key: key,
    header: seal.header,
    macs: isOld ? null : seal.macs,
    source:
        (
          target, {
          required offset,
          required length,
          onProgress,
          control,
        }) async {
          if (isOffline) throw const SocketException('offline');
          expect(offset % DocumentStream.step, 0);
          fetched.add((offset: offset, length: length));
          final file = await encrypted.open();
          await file.setPosition(offset);
          await target.writeAsBytes(await file.read(length));
          await file.close();
          onProgress?.call(length, length);
        },
  );

  late final _stream = open();

  @override
  String get name => 'film.mp4';

  @override
  Uint8List? get preview => null;

  @override
  Future<Uint8List> viewCopy({StreamProgress? onProgress}) =>
      throw UnimplementedError();

  @override
  Future<Uint8List> original({StreamProgress? onProgress}) => _stream.bytes();

  @override
  Future<DocumentStream> stream() async => _stream;

  int get fetchedBytes => fetched.fold(0, (sum, part) => sum + part.length);
}

void main() {
  late Directory directory;
  late Film film;

  setUpAll(() async {
    await useHostLibraries();
    const profile = String.fromEnvironment(
      'HOST_RUST_PROFILE',
      defaultValue: 'release',
    );
    if (profile != 'release' && profile != 'debug') {
      throw ArgumentError('Invalid test profile');
    }
    await DatabaseRust.init(
      externalLibrary: ExternalLibrary.open(
        '../../../rust/target/$profile/libdatabase_frb.so',
      ),
    );
  });

  setUp(() async {
    HttpOverrides.global = null;
    directory = await setupDatabaseConfigurationForTest('document_stream');
    film = await Film.make(directory, chunkSize * 3 + chunkSize ~/ 2);
  });

  tearDown(() async {
    clearDatabaseConfigurationTestHandlers();
    await directory.delete(recursive: true);
  });

  List<int> part(int start, int end) => film.content.sublist(start, end);

  Future<List<int>> read(DocumentStream stream, int start, int end) async => [
    await for (final piece in stream.range(start, end)) ...piece,
  ];

  test('reads everything, and leaves nothing on the phone', () async {
    final stream = film.open();
    expect(stream.size, film.content.length);
    final progress = <int>[];
    expect(
      await stream.bytes(onProgress: (done, _) => progress.add(done)),
      film.content,
    );
    expect(progress.last, film.content.length);
    expect(progress, orderedEquals([...progress]..sort()));
    expect(File(newStreamPath()).parent.listSync(), isEmpty);
  });

  test('starts in the middle without fetching what is before', () async {
    final stream = film.open();
    const start = chunkSize * 2 + 1000;
    expect(await read(stream, start, start + 5000), part(start, start + 5000));
    expect(film.fetchedBytes, lessThan(chunkSize * 1.2));
  });

  test('an older file needs only a few more bytes for that', () async {
    final stream = film.open(isOld: true);
    const start = chunkSize * 3 + 1000;
    expect(await read(stream, start, start + 5000), part(start, start + 5000));
    expect(film.fetched, hasLength(4));
    expect(film.fetchedBytes, lessThan(chunkSize));
    // From there back to the start
    expect(await read(stream, 10, 20), part(10, 20));
    expect(await stream.bytes(), film.content);
  });

  test('PDF seeks fetch only the required authenticated chunks', () async {
    final stream = film.open();
    const start = chunkSize * 2 + 1000;
    expect(await stream.readAt(start, 2048), part(start, start + 2048));
    expect(await stream.readAt(start, 512), part(start, start + 512));
    expect(film.fetched, hasLength(1));
    expect(
      await stream.readAt(chunkSize * 2 - 17, 256),
      part(chunkSize * 2 - 17, chunkSize * 2 + 239),
    );
    expect(film.fetched, hasLength(2));
    await expectLater(stream.readAt(stream.size - 1, 2), throwsRangeError);
    expect(File(newStreamPath()).parent.listSync(), isEmpty);
    stream.close();
    await expectLater(stream.readAt(0, 1), throwsA(isA<TransferCancelled>()));
  });

  test('reads across chunks', () async {
    final stream = film.open();
    const start = chunkSize - 100, end = chunkSize * 2 + 100;
    expect(await read(stream, start, end), part(start, end));
  });

  test('a changed file is refused', () async {
    final bytes = film.encrypted.readAsBytesSync();
    bytes[chunkSize + 500] ^= 1;
    film.encrypted.writeAsBytesSync(bytes);
    final stream = film.open();
    expect(await stream.chunk(0), part(0, chunkSize));
    await expectLater(
      stream.chunk(1),
      throwsA(isA<DocumentDamagedException>()),
    );
  });

  test('a file that was cut off is refused', () async {
    final file = await film.encrypted.open(mode: FileMode.append);
    await file.truncate((chunkSize + 17) * 2);
    await file.close();
    final stream = film.open(isOld: true);
    await expectLater(stream.bytes(), throwsA(isA<DocumentDamagedException>()));
  });

  test('tries again after the connection was gone', () async {
    final stream = film.open();
    film.isOffline = true;
    await expectLater(stream.chunk(1), throwsA(isA<SocketException>()));
    film.isOffline = false;
    expect(await stream.chunk(1), part(chunkSize, chunkSize * 2));
  });

  group('for the player', () {
    late Uri address;
    final client = HttpClient();

    setUp(() async => address = await DocumentServer.instance.add(film));
    tearDown(() => DocumentServer.instance.remove(address));

    Future<(HttpClientResponse, List<int>)> get(
      Uri uri, {
      String? range,
      String method = 'GET',
    }) async {
      final request = await client.openUrl(method, uri);
      if (range != null) request.headers.set('range', range);
      final response = await request.close();
      return (response, [await for (final piece in response) ...piece]);
    }

    test('all of it', () async {
      final (response, body) = await get(address);
      expect(response.statusCode, 200);
      expect(response.headers.contentType?.mimeType, 'video/mp4');
      expect(response.headers.value('accept-ranges'), 'bytes');
      expect(response.contentLength, film.content.length);
      expect(body, film.content);
    });

    test('from the middle, the end, and without a content', () async {
      const from = chunkSize + 5;
      final size = film.content.length;
      var (response, body) = await get(address, range: 'bytes=$from-');
      expect(response.statusCode, 206);
      expect(
        response.headers.value('content-range'),
        'bytes $from-${size - 1}/$size',
      );
      expect(body, part(from, size));
      (response, body) = await get(address, range: 'bytes=10-19');
      expect(body, part(10, 20));
      (response, body) = await get(address, range: 'bytes=-7');
      expect(body, part(size - 7, size));
      (response, body) = await get(address, range: 'bytes=$size-');
      expect(response.statusCode, 416);
      (response, body) = await get(address, method: 'HEAD');
      expect(response.statusCode, 200);
      expect(response.contentLength, size);
      expect(body, isEmpty);
    });

    test('nothing for those who do not know the address', () async {
      final (response, body) = await get(address.replace(path: '/film.mp4'));
      expect(response.statusCode, 404);
      expect(body, isEmpty);
      expect(address.host, '127.0.0.1');
      expect(address.pathSegments.single, hasLength(64));
    });

    test('nobody is there once the film is closed', () async {
      await DocumentServer.instance.remove(address);
      await expectLater(get(address), throwsA(isA<SocketException>()));
      address = await DocumentServer.instance.add(film);
    });

    test('a player that stops reading does no harm', () async {
      final request = await client.getUrl(address);
      final response = await request.close();
      await response.first;
      (await get(address, range: 'bytes=0-9')).$2;
      final (_, body) = await get(address, range: 'bytes=0-9');
      expect(body, part(0, 10));
    });

    test('a broken connection ends the answer early', () async {
      await (await film.stream()).chunk(0);
      film.isOffline = true;
      await expectLater(get(address), throwsA(isA<HttpException>()));
    });
  });
}
