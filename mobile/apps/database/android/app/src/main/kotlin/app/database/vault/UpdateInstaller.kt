package app.database.vault

import android.app.Activity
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

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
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
            if (!verified) apk.delete()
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
