package app.database.vault

import org.junit.Assert.assertEquals
import org.junit.Test

class DriveRefusalTest {
    private fun check(expected: String, status: Int, message: String?) =
        assertEquals("$status $message", expected, DriveRefusal.codeOf(status, message))

    @Test
    fun anUnregisteredAppIsNotMistakenForCancelling() {
        val expected = DriveRefusal.NOT_CONFIGURED
        check(expected, 8, "8: [8] Unknown error [status=UNREGISTERED_ON_API_CONSOLE].")
        check(expected, 8, "8: [8] Unknown error.")
        check(expected, 10, "10: ")
        check(expected, 16, "16: [16] Account reauth failed.")
        check(expected, 16, "16: [28444] Developer console is not set up correctly.")
    }

    @Test
    fun otherAnswers() {
        check(DriveRefusal.CANCELLED, 16, "16: Cancelled by user.")
        check(DriveRefusal.CANCELLED, 16, null)
        check(DriveRefusal.NETWORK, 7, "7: ")
        check(DriveRefusal.NETWORK, 15, "15: Timeout")
        check(DriveRefusal.NEEDS_CONSENT, 4, "4: ")
        check(DriveRefusal.NO_PLAY_SERVICES, 17, "17: API: Auth is not available on this device")
        check(DriveRefusal.FAILED, 13, "13: ")
    }
}
