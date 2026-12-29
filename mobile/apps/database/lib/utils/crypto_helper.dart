import "dart:typed_data";

import "package:vault_crypto_api/vault_crypto_api.dart";
import "package:database/services/authenticated_session.dart";
import "package:database/services/collections/models/collection.dart";
import "package:database/services/configuration.dart";
import "package:database/src/rust/third_party/vault_frb_lib/collections.dart";

class CryptoHelper {
  CryptoHelper._privateConstructor();
  static final CryptoHelper instance = CryptoHelper._privateConstructor();

  Uint8List getFileKey(
    String encryptedKey,
    String keyDecryptionNonce,
    Uint8List collectionKey,
  ) {
    final eKey = CryptoUtil.base642bin(encryptedKey);
    final nonce = CryptoUtil.base642bin(keyDecryptionNonce);
    return CryptoUtil.decryptSync(eKey, collectionKey, nonce);
  }

  Uint8List getCollectionKey(Collection collection) {
    if (Configuration.instance.getKey() == null) {
      // Possible during AppStore account migration, where SecureStorage
      // would become inaccessible to the new Developer Account
      throw Exception("key can not be null");
    }
    return openCollectionKey(
      session: authenticatedSession(),
      stored: StoredCollectionKey(
        collectionId: collection.id,
        ownerId: collection.owner.id,
        encryptedKey: collection.encryptedKey,
        keyDecryptionNonce: collection.keyDecryptionNonce,
        kekEncryptedKey: collection.kekEncryptedKey,
        kekKeyDecryptionNonce: collection.kekKeyDecryptionNonce,
        pqEncryptedKey: collection.pqEncryptedKey,
        pqWrappedEncryptedKey: collection.pqWrappedEncryptedKey,
      ),
    );
  }
}
