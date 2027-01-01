package app.database.vault

import android.accounts.Account
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContracts
import com.google.android.gms.auth.api.identity.AuthorizationRequest
import com.google.android.gms.auth.api.identity.AuthorizationResult
import com.google.android.gms.auth.api.identity.ClearTokenRequest
import com.google.android.gms.auth.api.identity.Identity
import com.google.android.gms.common.api.ApiException
import com.google.android.gms.common.api.Scope
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest

/**
 * Gets access tokens for Google Drive from Google Play services. Google recognises the app by its
 * package name and signing certificate, so there is no secret in here.
 *
 * Must be created before the activity starts.
 */
class DriveAuth(private val activity: ComponentActivity) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL = "app.database.vault/drive_auth"

        // Lets the app see only the files that it made itself.
        private const val DRIVE_FILE = "https://www.googleapis.com/auth/drive.file"
    }

    private var pending: MethodChannel.Result? = null

    private val consent: ActivityResultLauncher<IntentSenderRequest> =
        activity.registerForActivityResult(
            ActivityResultContracts.StartIntentSenderForResult()
        ) { answer ->
            val result = pending ?: return@registerForActivityResult
            pending = null
            val data = answer.data
            if (data == null) {
                result.error(DriveRefusal.CANCELLED, "The screen was closed", null)
                return@registerForActivityResult
            }
            try {
                // Throws what Google answered, also when the screen ended as if it was cancelled.
                val authorization = Identity.getAuthorizationClient(activity)
                    .getAuthorizationResultFromIntent(data)
                succeed(result, authorization)
            } catch (e: Exception) {
                fail(result, e)
            }
        }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "authorize" -> authorize(
                call.argument<String>("email"),
                call.argument<Boolean>("interactive") ?: false,
                result
            )
            "clearToken" -> Identity.getAuthorizationClient(activity)
                .clearToken(
                    ClearTokenRequest.builder().setToken(call.argument<String>("token")!!).build()
                )
                .addOnCompleteListener { task ->
                    if (task.isSuccessful) result.success(null)
                    else result.error("CLEAR_FAILED", "Google session cleanup unavailable", null)
                }
            "identity" -> result.success(
                mapOf("package" to activity.packageName, "sha1" to certificateFingerprint())
            )
            else -> result.notImplemented()
        }
    }

    /** What Google checks the app against, in the form that Google Cloud asks for. */
    private fun certificateFingerprint(): String? = try {
        @Suppress("DEPRECATION")
        val signature = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            activity.packageManager
                .getPackageInfo(activity.packageName, PackageManager.GET_SIGNING_CERTIFICATES)
                .signingInfo?.apkContentsSigners?.firstOrNull()
        } else {
            activity.packageManager
                .getPackageInfo(activity.packageName, PackageManager.GET_SIGNATURES)
                .signatures?.firstOrNull()
        }
        signature?.let {
            MessageDigest.getInstance("SHA-1").digest(it.toByteArray())
                .joinToString(":") { byte -> "%02X".format(byte) }
        }
    } catch (e: PackageManager.NameNotFoundException) {
        null
    }

    private fun authorize(email: String?, isInteractive: Boolean, result: MethodChannel.Result) {
        val request = AuthorizationRequest.builder()
            .setRequestedScopes(listOf(Scope(DRIVE_FILE)))
        if (email != null) {
            request.setAccount(Account(email, "com.google"))
        } else if (isInteractive) {
            request.setPrompt(AuthorizationRequest.Prompt.SELECT_ACCOUNT)
        }
        Identity.getAuthorizationClient(activity)
            .authorize(request.build())
            .addOnSuccessListener { authorization ->
                val screen = authorization.pendingIntent
                when {
                    !authorization.hasResolution() || screen == null ->
                        succeed(result, authorization)
                    !isInteractive ->
                        result.error(DriveRefusal.NEEDS_CONSENT, "The user must allow access again", null)
                    pending != null ->
                        result.error(DriveRefusal.FAILED, "Another sign-in is open", null)
                    else -> {
                        pending = result
                        try {
                            consent.launch(IntentSenderRequest.Builder(screen.intentSender).build())
                        } catch (e: Exception) {
                            pending = null
                            fail(result, e)
                        }
                    }
                }
            }
            .addOnFailureListener { fail(result, it) }
    }

    private fun succeed(result: MethodChannel.Result, authorization: AuthorizationResult) {
        val token = authorization.accessToken
        if (token == null) {
            result.error(DriveRefusal.FAILED, "Google gave no access", null)
        } else {
            result.success(token)
        }
    }

    private fun fail(result: MethodChannel.Result, e: Exception) {
        val code = if (e is ApiException) {
            DriveRefusal.codeOf(e.statusCode, e.message)
        } else {
            DriveRefusal.FAILED
        }
        Log.w("DriveAuth", "Google sign-in: $code")
        result.error(code, e.message, null)
    }
}
