import 'dart:async';
import 'dart:io';
import 'package:synchronized/synchronized.dart';

import 'package:database/src/rust/api/telegram_api.dart';
import 'package:database/vault/remote_store.dart';
import 'package:database/vault/vault.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

/// Keeps objects as documents in the user's Telegram Saved Messages.
class TelegramStore implements RemoteStore {
  static const _caption =
      '🔒 Encrypted backup from the Database app. Please keep this message: '
      'deleting it deletes the backup.\n#DatabaseApp';

  static int _nextTransfer = 0;

  /// Lets tests sign in to a server of their own. Empty in normal builds.
  @visibleForTesting
  static String newSession = '';

  final TelegramClient _client;

  /// Called when the session has new keys to remember.
  final Future<void> Function(String session)? onSessionChanged;
  String _savedSession;
  bool _isDisposed = false;

  TelegramStore(
    this._client, {
    required String savedSession,
    this.onSessionChanged,
  }) : _savedSession = savedSession;

  static Future<TelegramClient> openClient({
    required int apiID,
    required String apiHash,
    String? session,
  }) => TelegramClient.open(
    apiId: apiID,
    apiHash: apiHash,
    session: session ?? (newSession.isEmpty ? null : newSession),
    device: Platform.isAndroid ? 'Android phone' : Platform.operatingSystem,
    appVersion: '1.0',
  );

  /// Reopens the session that was saved with [connectionFor].
  static Future<TelegramStore> reopen(
    VaultConnection connection,
    Future<void> Function(Map<String, dynamic> credentials) saveCredentials,
  ) async {
    final credentials = connection.credentials;
    final session = credentials['session'] as String;
    final client = await openClient(
      apiID: credentials['apiID'] as int,
      apiHash: credentials['apiHash'] as String,
      session: session,
    );
    return TelegramStore(
      client,
      savedSession: session,
      onSessionChanged: (session) =>
          saveCredentials({...credentials, 'session': session}),
    );
  }

  static VaultConnection connectionFor(
    TelegramAccount account, {
    required int apiID,
    required String apiHash,
    required String session,
  }) {
    final phone = account.phone;
    return VaultConnection(
      kind: StoreKind.telegram,
      accountID: 'telegram:${account.id}',
      label: phone == null || phone.isEmpty
          ? account.name
          : phone.startsWith('+')
          ? phone
          : '+$phone',
      credentials: {'apiID': apiID, 'apiHash': apiHash, 'session': session},
    );
  }

  @override
  Duration get deleteDelay => Duration.zero;

  @override
  StoreKind get kind => StoreKind.telegram;

  /// Telegram allows 2 GB, or 4000 parts of 512 KiB, without Premium.
  @override
  int get maxObjectSize => 1900 * 1024 * 1024;

  static StoreException translate(TelegramError error) => switch (error) {
    TelegramError_Network(:final message) => StoreUnreachable(
      'Could not reach Telegram. Check your connection and try again.',
      message,
    ),
    TelegramError_FloodWait(:final seconds) => StoreUnreachable(
      'Telegram asks to wait $seconds seconds',
    ),
    TelegramError_SessionInvalid() => const StoreSignedOut(),
    TelegramError_FileMissing() => const ObjectMissing(),
    TelegramError_Cancelled() => const TransferCancelled(),
    TelegramError_Other(:final message) => StoreFailure(message),
    _ => StoreFailure('$error'),
  };

  Future<T> _run<T>(Future<T> Function() request) async {
    if (_isDisposed) throw const StoreSignedOut();
    try {
      final result = await request();
      await _rememberSession();
      return result;
    } on TelegramError catch (e) {
      throw translate(e);
    }
  }

  final _sessionWrites = Lock();

  Future<void> _rememberSession() => _sessionWrites.synchronized(() async {
    if (_isDisposed || onSessionChanged == null) return;
    final session = _client.exportSession();
    if (session == _savedSession) return;
    await onSessionChanged!(session);
    _savedSession = session;
  });

  /// Reports progress while [request] moves bytes.
  Future<T> _transfer<T>(
    int total,
    TransferProgress? onProgress,
    TransferControl? control,
    Future<T> Function(int transfer) request,
  ) async {
    if (control?.isCancelled ?? false) throw const TransferCancelled();
    final transfer = _nextTransfer = (_nextTransfer + 1) & 0x7fffffff;
    control?.onCancel(() => telegramCancelTransfer(transfer: transfer));
    final timer = onProgress == null
        ? null
        : Timer.periodic(const Duration(milliseconds: 250), (_) {
            final done = telegramTransferProgress(transfer: transfer);
            if (done != null) onProgress(done.toInt(), total);
          });
    try {
      final result = await _run(() => request(transfer));
      onProgress?.call(total, total);
      return result;
    } finally {
      timer?.cancel();
    }
  }

  @override
  Future<StoreAccount> account() => _run(() async {
    final account = await _client.account();
    final phone = account.phone;
    return StoreAccount(
      id: 'telegram:${account.id}',
      label: phone == null ? account.name : '+$phone',
    );
  });

  @override
  Future<RemoteListing> listIndex(String? cursor) => _run(() async {
    final after = int.tryParse(cursor ?? '') ?? 0;
    final documents = await _client.list(
      prefix: ObjectNames.prefix,
      after: after,
    );
    final last = documents.lastOrNull?.messageId ?? after;
    return RemoteListing(
      [
        for (final document in documents)
          if (ObjectNames.isIndex(document.name))
            RemoteObject(
              ref: '${document.messageId}',
              name: document.name,
              size: document.size.toInt(),
            ),
      ],
      cursor: '$last',
      isComplete: after == 0,
    );
  });

  @override
  Future<String> put(
    File source,
    String name, {
    required int offset,
    required int length,
    TransferProgress? onProgress,
    TransferControl? control,
  }) => _transfer(length, onProgress, control, (transfer) async {
    final id = await _client.upload(
      transfer: transfer,
      path: source.path,
      offset: BigInt.from(offset),
      length: BigInt.from(length),
      name: name,
      caption: _caption,
    );
    return '$id';
  });

  @override
  Future<void> get(
    String ref,
    File target, {
    int offset = 0,
    int? length,
    TransferProgress? onProgress,
    TransferControl? control,
  }) => _transfer(length ?? 0, onProgress, control, (transfer) async {
    await _client.download(
      transfer: transfer,
      messageId: int.parse(ref),
      offset: BigInt.from(offset),
      length: length == null ? null : BigInt.from(length),
      path: target.path,
    );
  });

  @override
  Future<void> delete(List<String> refs) =>
      _run(() => _client.delete(messageIds: refs.map(int.parse).toList()));

  @override
  Future<void> deleteAll() => _run(() async {
    final documents = await _client.list(prefix: ObjectNames.prefix, after: 0);
    if (documents.isEmpty) return;
    await _client.delete(
      messageIds: [for (final document in documents) document.messageId],
    );
  });

  @override
  Future<void> signOut() => _run(_client.signOut);

  @override
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _client.dispose();
  }
}
