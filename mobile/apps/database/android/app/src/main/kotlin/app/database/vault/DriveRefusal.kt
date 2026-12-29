package app.database.vault

import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.api.CommonStatusCodes

/**
 * Tells what Google Play services means by an error.
 *
 * When Google refuses an app that is not registered in Google Cloud, Play services lets the user
 * pick an account and then ends the screen as if the user had cancelled it. Only the status that
 * comes along tells the two apart.
 */
object DriveRefusal {
    const val NOT_CONFIGURED = "NOT_CONFIGURED"
    const val CANCELLED = "CANCELLED"
    const val NETWORK = "NETWORK"
    const val NEEDS_CONSENT = "NEEDS_CONSENT"
    const val NO_PLAY_SERVICES = "NO_PLAY_SERVICES"
    const val FAILED = "FAILED"

    private val unregisteredHints = listOf(
        "28444", "developer console", "unregistered", "not registered", "reauth failed"
    )

    fun codeOf(statusCode: Int, message: String?): String {
        val text = message.orEmpty().lowercase()
        return when {
            unregisteredHints.any { it in text } -> NOT_CONFIGURED
            else -> when (statusCode) {
                CommonStatusCodes.DEVELOPER_ERROR,
                // All that some versions of Play services say about an unregistered app.
                CommonStatusCodes.INTERNAL_ERROR -> NOT_CONFIGURED
                CommonStatusCodes.CANCELED -> CANCELLED
                CommonStatusCodes.NETWORK_ERROR,
                CommonStatusCodes.TIMEOUT -> NETWORK
                CommonStatusCodes.SIGN_IN_REQUIRED,
                CommonStatusCodes.INVALID_ACCOUNT -> NEEDS_CONSENT
                CommonStatusCodes.API_NOT_CONNECTED,
                ConnectionResult.SERVICE_MISSING,
                ConnectionResult.SERVICE_VERSION_UPDATE_REQUIRED,
                ConnectionResult.SERVICE_DISABLED,
                ConnectionResult.SERVICE_INVALID -> NO_PLAY_SERVICES
                else -> FAILED
            }
        }
    }
}
