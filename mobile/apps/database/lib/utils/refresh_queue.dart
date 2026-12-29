import 'dart:async';

/// Serialize one screen's reads. A burst during a running read needs only one
/// trailing refresh, which also covers events received during the first read.
class RefreshQueue {
  Future<void>? _active;
  bool _again = false;

  Future<void> run(Future<void> Function() read) {
    final active = _active;
    if (active != null) {
      _again = true;
      return active;
    }
    final done = Completer<void>();
    _active = done.future;
    Future<void> drain() async {
      try {
        do {
          _again = false;
          await read();
        } while (_again);
        done.complete();
      } catch (error, trace) {
        done.completeError(error, trace);
      } finally {
        _active = null;
      }
    }

    unawaited(drain());
    return done.future;
  }
}
