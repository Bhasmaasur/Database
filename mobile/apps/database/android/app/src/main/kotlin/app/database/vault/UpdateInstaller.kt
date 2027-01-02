package app.database.vault

import android.app.Activity
import android.app.DownloadManager
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import kotlin.concurrent.thread

/** Never accept a path, a certificate or an installer URI from the feed. */
internal class UpdateInstaller(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private var busy = false

    private val downloads by lazy { activity.getSystemService(android.app.DownloadManager::class.java)!! }
    private val prefs = activity.getSharedPreferences("update-transfer", Activity.MODE_PRIVATE)
    private val id get() = prefs.getLong("id", -1L)

    private fun clear() {
        if (id >= 0) runCatching { downloads.remove(id) }
        prefs.edit().clear().commit()
    }

    private fun enqueue(version: String, digest: String, size: Long) {
        if (prefs.getString("digest", null) == digest) return
        clear()
        val url = "https://github.com/Bhasmaasur/Database/releases/download/v$version/Database-$version.apk"
        val request = DownloadManager.Request(Uri.parse(url))
            .setTitle("Database $version")
            .setDescription("Downloading update")
            .setMimeType("application/octet-stream")
            .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE)
        val key = downloads.enqueue(request)
        if (!prefs.edit().putLong("id", key).putString("version", version)
                .putString("digest", digest).putLong("size", size)
                .putString("installed", activity.packageManager.getPackageInfo(activity.packageName, 0).versionName).commit()) {
            downloads.remove(key)
            clear()
            error("Cannot save download")
        }
    }

    private fun status(): Map<String, Any>? {
        if (id < 0) return null
        val digest = requireNotNull(prefs.getString("digest", null))
        val apk = File(activity.cacheDir, "updates/$digest.apk")
        if (prefs.getString("installed", null) != activity.packageManager.getPackageInfo(activity.packageName, 0).versionName) {
            apk.delete()
            clear()
            return null
        }
        val version = requireNotNull(prefs.getString("version", null))
        val size = prefs.getLong("size", 0L)
        if (!prefs.getBoolean("ready", false)) {
            val status = downloads.query(DownloadManager.Query().setFilterById(id))?.use {
                if (it.moveToFirst()) it.getInt(it.getColumnIndexOrThrow(DownloadManager.COLUMN_STATUS))
                else null
            }
            when (status) {
                null, DownloadManager.STATUS_FAILED -> {
                    clear()
                    return mapOf("state" to "failed")
                }
                DownloadManager.STATUS_SUCCESSFUL -> Unit
                else -> return mapOf("state" to "running")
            }
            val partial = File(activity.cacheDir, "updates/$digest.part.apk")
            try {
                partial.parentFile!!.mkdirs()
                android.os.ParcelFileDescriptor.AutoCloseInputStream(downloads.openDownloadedFile(id)).use { input ->
                    partial.outputStream().use { output ->
                        val buffer = ByteArray(128 * 1024)
                        var total = 0L
                        while (true) {
                            val count = input.read(buffer)
                            if (count < 0) break
                            total += count
                            check(total <= size)
                            output.write(buffer, 0, count)
                        }
                        check(total == size)
                    }
                }
                check(sha256(partial) == digest && matchesInstalledApp(partial, version))
                check(partial.renameTo(apk))
                check(prefs.edit().putBoolean("ready", true).commit())
                runCatching { downloads.remove(id) }
            } catch (_: Exception) {
                clear()
                return mapOf("state" to "failed")
            } finally {
                partial.delete()
            }
        }
        if (!apk.isFile || apk.length() != size) {
            clear()
            return mapOf("state" to "failed")
        }
        return mapOf("state" to "ready", "version" to version, "size" to size, "sha256" to digest)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (busy) return result.error("BUSY", "Update in progress", null)
        if (call.method == "status" || call.method == "download") {
            busy = true
            thread(name = "Database update transfer") {
                val response = runCatching {
                    if (call.method == "status") status() else {
                        val version = requireNotNull(call.argument<String>("version"))
                        val digest = requireNotNull(call.argument<String>("sha256"))
                        val size = requireNotNull(call.argument<Number>("size")).toLong()
                        require(version.matches(Regex("[0-9]{1,9}([.][0-9]{1,9}){2}")))
                        require(digest.matches(Regex("[a-f0-9]{64}")) && size in 1L..1073741824L)
                        enqueue(version, digest, size)
                        null
                    }
                }
                activity.runOnUiThread {
                    busy = false
                    if (response.isSuccess) result.success(response.getOrNull())
                    else result.error("TRANSFER", "Update transfer unavailable", null)
                }
            }
            return
        }
        if (call.method != "install") return result.notImplemented()
        val digest = call.argument<String>("sha256")
        val version = call.argument<String>("version")
        val size = call.argument<Number>("size")?.toLong()
        if (busy || digest == null || !digest.matches(Regex("[a-f0-9]{64}")) ||
            version == null || size == null || size <= 0
        ) return result.error("INVALID_REQUEST", "Invalid update request", null)

        val apk = File(activity.cacheDir, "updates/$digest.apk")
        busy = true
        thread(name = "Verify Database update") {
            val verified = runCatching {
                apk.isFile && apk.length() == size && sha256(apk) == digest && matchesInstalledApp(apk, version)
            }.getOrDefault(false)
            if (!verified) {
                apk.delete()
                if (prefs.getString("digest", null) == digest) clear()
            }
            activity.runOnUiThread {
                busy = false
                when {
                    !verified -> result.error("INVALID_APK", "Could not verify update", null)
                    activity.isFinishing || activity.isDestroyed || !activity.hasWindowFocus() ->
                        result.error("INACTIVE", "Return to Database and retry", null)
                    else -> try {
                        result.success(requestInstall(apk))
                    } catch (_: Exception) {
                        result.error("INSTALLER", "Installer unavailable", null)
                    }
                }
            }
        }
    }

    private fun sha256(file: File): String {
        val hash = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buffer = ByteArray(128 * 1024)
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                hash.update(buffer, 0, count)
            }
        }
        return hash.digest().joinToString("") { "%02x".format(it) }
    }

    @Suppress("DEPRECATION")
    private fun matchesInstalledApp(apk: File, version: String): Boolean {
        val pm = activity.packageManager
        val flags = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES
                    else PackageManager.GET_SIGNATURES
        val current = pm.getPackageInfo(activity.packageName, flags)
        val update = pm.getPackageArchiveInfo(apk.path, flags) ?: return false
        fun code(info: PackageInfo) =
            if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
        fun signers(info: PackageInfo) =
            if (Build.VERSION.SDK_INT >= 28) info.signingInfo?.apkContentsSigners?.toSet()
            else info.signatures?.toSet()
        val trusted = signers(current) ?: return false
        val certificate = trusted.singleOrNull() ?: return false
        if (!ReleaseIdentity.matches(certificate.toByteArray())) return false
        return update.packageName == activity.packageName && update.versionName == version &&
            code(update) > code(current) && signers(update) == trusted
    }

    @Suppress("DEPRECATION")
    private fun requestInstall(apk: File): String {
        if (!activity.packageManager.canRequestPackageInstalls()) {
            activity.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${activity.packageName}")))
            return "permission"
        }
        val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.fileProvider", apk)
        activity.startActivity(Intent(Intent.ACTION_INSTALL_PACKAGE, uri)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
        return "installer"
    }
}
