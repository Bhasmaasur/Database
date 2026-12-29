import 'dart:io';

import 'package:vault_base/models/user_facing_error.dart';

enum StoreKind {
  telegram,

  /// Google Drive through Google sign-in, which needs this build to be registered with Google.
  googleDrive,

  /// A folder of the Google Drive app, which the user picked.
  driveFolder,

  /// No cloud at all: everything stays on this phone.
  local;

  bool get isDrive => this == googleDrive || this == driveFolder;
}

/// An object this app keeps in the user's cloud.
class RemoteObject {
  /// How the store finds the object: a message ID, a Drive file ID, or its name.
  final String ref;
  final String name;
  final int size;

  const RemoteObject({
    required this.ref,
    required this.name,
    required this.size,
  });
}

class RemoteListing {
  final List<RemoteObject> objects;

  /// Passed to the next listing, so that a store may return only what is new.
  final String? cursor;

  /// Whether [objects] is everything there is, rather than only what is new.
  final bool isComplete;

  const RemoteListing(
    this.objects, {
    required this.cursor,
    required this.isComplete,
  });
}

class StoreAccount {
  /// Stays the same for the same cloud account.
  final String id;

  /// Shown where the original app shows the email address.
  final String label;

  /// Null when the cloud has no limit.
  final int? totalBytes;
  final int? usedBytes;

  const StoreAccount({
    required this.id,
    required this.label,
    this.totalBytes,
    this.usedBytes,
  });
}

/// Lets the user stop a transfer.
class TransferControl {
  final List<void Function()> _onCancel = [];
  bool _isCancelled = false;

  bool get isCancelled => _isCancelled;

  void onCancel(void Function() callback) {
    if (_isCancelled) {
      callback();
    } else {
      _onCancel.add(callback);
    }
  }

  void cancel() {
    if (_isCancelled) return;
    _isCancelled = true;
    for (final callback in _onCancel) {
      callback();
    }
  }
}

typedef TransferProgress = void Function(int done, int total);

/// Keeps opaque, already encrypted objects in a cloud account that the user owns.
abstract class RemoteStore {
  StoreKind get kind;

  Future<StoreAccount> account();

  /// Lists index objects (see [ObjectNames]), but not the files themselves.
  Future<RemoteListing> listIndex(String? cursor);

  /// How long replaced index objects must stay, because an upload may still be waiting after [put]
  /// returned. Deleting them earlier could leave the cloud without either.
  Duration get deleteDelay => Duration.zero;

  /// Files above this size are stored in several objects. A multiple of 512 KiB.
  int get maxObjectSize;

  /// Stores [length] bytes of [source], from [offset], and returns the ref.
  Future<String> put(
    File source,
    String name, {
    required int offset,
    required int length,
    TransferProgress? onProgress,
    TransferControl? control,
  });

  /// Writes bytes of an object to [target]. [offset] is a multiple of 512 KiB.
  Future<void> get(
    String ref,
    File target, {
    int offset = 0,
    int? length,
    TransferProgress? onProgress,
    TransferControl? control,
  });

  /// Objects that are already gone are not an error.
  Future<void> delete(List<String> refs);

  /// Deletes every object that this app ever stored in the account.
  Future<void> deleteAll();

  /// Removes this app's access to the account from this phone.
  Future<void> signOut();

  void dispose();
}

abstract final class ObjectNames {
  static const prefix = 'db1-';
  static const _file = '${prefix}b-';
  static const _segment = '${prefix}s-';
  static const _key = '${prefix}k-';

  static String file(String id) => '$_file$id.bin';

  static String segment(String id) => '$_segment$id.bin';

  static String key(int revision, String id) => '$_key$revision-$id.json';

  static bool isSegment(String name) => name.startsWith(_segment);

  static bool isKey(String name) => name.startsWith(_key);

  static bool isIndex(String name) => isSegment(name) || isKey(name);

  static int? keyRevision(String name) => isKey(name)
      ? int.tryParse(name.substring(_key.length).split('-').first)
      : null;
}

sealed class StoreException implements UserFacingError {
  @override
  final String message;

  const StoreException(this.message);

  @override
  String toString() => message;
}

/// The phone is offline, or the cloud did not answer. Trying again later helps.
class StoreUnreachable extends StoreException {
  /// For the logs.
  final String? details;

  const StoreUnreachable(super.message, [this.details]);

  @override
  String toString() => details == null ? message : '$message ($details)';
}

/// The cloud account no longer accepts this app, so the user must connect again.
class StoreSignedOut extends StoreException {
  const StoreSignedOut() : super('The cloud account was disconnected');
}

/// The object was deleted, for example by hand in Telegram.
class ObjectMissing extends StoreException {
  const ObjectMissing() : super('The file is no longer in your cloud');
}

class StoreFull extends StoreException {
  const StoreFull() : super('Your cloud storage is full');
}

class TransferCancelled extends StoreException {
  const TransferCancelled() : super('Cancelled');
}

class StoreFailure extends StoreException {
  const StoreFailure(super.message);
}
