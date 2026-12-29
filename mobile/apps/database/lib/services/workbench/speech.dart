import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'package:ffi/ffi.dart';

/// Consume signed little endian 16 kHz PCM without loading the recording into RAM.
Future<String> transcribe(String modelPath, String path) => Isolate.run(() {
  final lib = DynamicLibrary.open('libvosk.so');
  final load = lib
      .lookupFunction<
        Pointer<Void> Function(Pointer<Utf8>),
        Pointer<Void> Function(Pointer<Utf8>)
      >('vosk_model_new');
  final open = lib
      .lookupFunction<
        Pointer<Void> Function(Pointer<Void>, Float),
        Pointer<Void> Function(Pointer<Void>, double)
      >('vosk_recognizer_new');
  final feed = lib
      .lookupFunction<
        Int32 Function(Pointer<Void>, Pointer<Uint8>, Int32),
        int Function(Pointer<Void>, Pointer<Uint8>, int)
      >('vosk_recognizer_accept_waveform');
  final read = lib
      .lookupFunction<
        Pointer<Utf8> Function(Pointer<Void>),
        Pointer<Utf8> Function(Pointer<Void>)
      >('vosk_recognizer_result');
  final end = lib
      .lookupFunction<
        Pointer<Utf8> Function(Pointer<Void>),
        Pointer<Utf8> Function(Pointer<Void>)
      >('vosk_recognizer_final_result');
  final dispose = lib
      .lookupFunction<
        Void Function(Pointer<Void>),
        void Function(Pointer<Void>)
      >('vosk_recognizer_free');
  final unload = lib
      .lookupFunction<
        Void Function(Pointer<Void>),
        void Function(Pointer<Void>)
      >('vosk_model_free');
  final input = File(path).openSync();
  final dir = modelPath.toNativeUtf8();
  final buffer = malloc<Uint8>(8192);
  Pointer<Void> model = nullptr, recognizer = nullptr;
  try {
    model = load(dir);
    if (model == nullptr) throw StateError('Could not open speech model');
    recognizer = open(model, 16000);
    if (recognizer == nullptr) {
      throw StateError('Could not start speech recognition');
    }
    final result = StringBuffer();
    void append(Pointer<Utf8> p) {
      if (p == nullptr) return;
      final text = (jsonDecode(p.toDartString()) as Map)['text'] as String?;
      if (text != null && text.trim().isNotEmpty) result.writeln(text);
    }

    final view = buffer.asTypedList(8192);
    while (true) {
      final count = input.readIntoSync(view);
      if (count == 0) break;
      final state = feed(recognizer, buffer, count);
      if (state < 0) throw StateError('Audio could not be read');
      if (state == 1) append(read(recognizer));
    }
    append(end(recognizer));
    return result.toString();
  } finally {
    if (recognizer != nullptr) dispose(recognizer);
    if (model != nullptr) unload(model);
    malloc.free(buffer);
    malloc.free(dir);
    input.closeSync();
  }
});
