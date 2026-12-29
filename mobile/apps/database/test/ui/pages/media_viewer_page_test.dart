import "dart:async";

import "package:dbui_components/dbui_components.dart";
import "package:vault_strings/vault_strings.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:database/services/documents/document.dart";
import "package:database/services/documents/document_stream.dart";
import "package:database/ui/pages/media_viewer_page.dart";
import "package:database/ui/viewer/viewer_toolbar.dart";
import "package:database/vault/remote_store.dart";
import "package:material_ui/material_ui.dart";
import "package:video_player_platform_interface/video_player_platform_interface.dart";

import "../../vault/vault_test_util.dart";

/// The phone's player.
class _Player extends VideoPlayerPlatform {
  final calls = <String>[];
  final events = StreamController<VideoEvent>.broadcast();
  String? address;

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    address = options.dataSource.uri;
    Timer(const Duration(milliseconds: 20), () {
      events.add(
        VideoEvent(
          eventType: VideoEventType.initialized,
          duration: const Duration(minutes: 2),
          size: const Size(640, 360),
        ),
      );
    });
    return 1;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => events.stream;

  @override
  Future<void> play(int playerId) async => calls.add("play");

  @override
  Future<void> pause(int playerId) async => calls.add("pause");

  @override
  Future<void> seekTo(int playerId, Duration position) async =>
      calls.add("seek ${position.inSeconds}");

  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<void> dispose(int playerId) async => calls.add("dispose");

  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const ColoredBox(color: Colors.blue);
}

class _FilmStream extends DocumentStream {
  final Object? error;

  _FilmStream(this.error)
    : super(
        cipherSize: 1017,
        key: Uint8List(32),
        header: Uint8List(24),
        source: (_, {required offset, required length, onProgress, control}) =>
            throw UnimplementedError(),
      );

  @override
  Future<Uint8List> chunk(int index, {StreamProgress? onProgress}) async =>
      error == null ? Uint8List(1000) : throw error!;
}

class _Film extends Document {
  Object? error;

  _Film({this.error});

  @override
  String get name => "Birthday.mp4";

  @override
  Uint8List? get preview => null;

  @override
  Future<Uint8List> viewCopy({StreamProgress? onProgress}) =>
      throw UnimplementedError();

  @override
  Future<Uint8List> original({StreamProgress? onProgress}) =>
      throw UnimplementedError();

  @override
  Future<DocumentStream> stream() async => _FilmStream(error);
}

void main() {
  late _Player player;

  setUpAll(useHostLibraries);

  setUp(() {
    VideoPlayerPlatform.instance = player = _Player();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel("app.database.vault/phone_files"),
          (_) async => null,
        );
  });

  /// The film comes from a real, local server.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pumpViewer(WidgetTester tester, Document film) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ComponentTheme.lightTheme(app: ComponentApp.database),
        localizationsDelegates: StringsLocalizations.localizationsDelegates,
        supportedLocales: const [Locale("en")],
        home: MediaViewerPage(
          document: film,
          actions: ViewerActions(openExternally: (_) async {}),
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets("plays at once, from this phone's own address", (tester) async {
    await pumpViewer(tester, _Film());
    expect(player.calls.last, "play");
    expect(player.address, startsWith("http://127.0.0.1:"));
    expect(find.text("0:00 / 2:00"), findsOneWidget);

    await tester.tap(find.byTooltip("Pause"));
    await settle(tester);
    expect(player.calls.last, "pause");
    expect(find.byTooltip("Play"), findsOneWidget);

    await tester.tap(find.byTooltip("Play"));
    await settle(tester);
    expect(player.calls.last, "play");

    // Waiting for more of the film is not the same as being paused.
    player.events.add(VideoEvent(eventType: VideoEventType.bufferingStart));
    await settle(tester);
    expect(find.byTooltip("Pause"), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await settle(tester);
    expect(player.calls.last, "dispose");
  });

  testWidgets("starts over after the end", (tester) async {
    await pumpViewer(tester, _Film());
    player.events.add(VideoEvent(eventType: VideoEventType.completed));
    await settle(tester);
    player.calls.clear();
    await tester.tap(find.byTooltip("Play"));
    await settle(tester);
    expect(player.calls.take(2), ["seek 0", "play"]);
    await tester.pumpWidget(const SizedBox());
    await settle(tester);
  });

  testWidgets("says when there is no connection, and tries again", (
    tester,
  ) async {
    final film = _Film(error: const StoreUnreachable("No connection"));
    await pumpViewer(tester, film);
    expect(find.text("No connection"), findsOneWidget);
    expect(player.calls, isEmpty);
    film.error = null;
    await tester.tap(find.text("Retry"));
    await settle(tester);
    expect(player.calls.last, "play");
    await tester.pumpWidget(const SizedBox());
    await settle(tester);
  });
}
