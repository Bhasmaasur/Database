package app.database.vault

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** Called on a serial background task queue. Never replace an unreadable key. */
internal class PrivateRecords(context: Context) : MethodChannel.MethodCallHandler {
    private val directory = File(context.noBackupFilesDir, "account-v1")
    private val alias = "app.database.vault.account.v1"

    private fun key(create: Boolean): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val existing = store.getKey(alias, null)
        if (existing != null) return existing as SecretKey
        check(create && directory.listFiles()?.isEmpty() == true)
        return KeyGenerator.getInstance("AES", "AndroidKeyStore").apply {
            init(KeyGenParameterSpec.Builder(alias,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setKeySize(256).setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
        }.generateKey()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            val name = requireNotNull(call.argument<String>("key"))
            require(name.matches(Regex("[a-zA-Z0-9_]{1,80}")))
            check(directory.isDirectory || directory.mkdirs())
            val file = AtomicFile(File(directory, name))
            when (call.method) {
                "read" -> {
                    val bytes = try {
                        file.readFully()
                    } catch (e: java.io.FileNotFoundException) {
                        if (file.baseFile.exists() || File(directory, "$name.bak").exists()) throw e
                        return result.success(null)
                    }
                    result.success(RecordCipher.open(key(false), name, bytes))
                }
                "write" -> {
                    val value = requireNotNull(call.argument<String>("value"))
                    val secret = key(true)
                    val bytes = RecordCipher.seal(secret, name, value)
                    check(RecordCipher.open(secret, name, bytes) == value)
                    val out = file.startWrite()
                    try {
                        out.write(bytes)
                        out.fd.sync()
                        file.finishWrite(out)
                    } catch (e: Exception) {
                        file.failWrite(out)
                        throw e
                    }
                    check(file.readFully().contentEquals(bytes))
                    result.success(null)
                }
                "delete" -> {
                    file.delete()
                    check(!file.baseFile.exists() && !File(directory, "$name.bak").exists())
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (_: Exception) {
            result.error("PRIVATE_STORAGE", "Cannot access secure storage. Please retry.", null)
        }
    }
}

internal object RecordCipher {
    fun seal(key: SecretKey, name: String, value: String): ByteArray {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key)
        check(cipher.iv.size == 12)
        cipher.updateAAD(name.toByteArray())
        return cipher.iv + cipher.doFinal(value.toByteArray())
    }

    fun open(key: SecretKey, name: String, bytes: ByteArray): String {
        require(bytes.size >= 28)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, bytes, 0, 12))
        cipher.updateAAD(name.toByteArray())
        return cipher.doFinal(bytes, 12, bytes.size - 12).decodeToString()
    }
}
