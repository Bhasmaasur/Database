package app.database.vault

import javax.crypto.KeyGenerator
import javax.crypto.AEADBadTagException
import org.junit.Assert.*
import org.junit.Test

class PrivateRecordsTest {
    private val key = KeyGenerator.getInstance("AES").apply { init(256) }.generateKey()

    @Test fun authenticatedRecords() {
        val text = "private पहचान"
        val first = RecordCipher.seal(key, "token", text)
        assertEquals(text, RecordCipher.open(key, "token", first))
        assertFalse(first.contentEquals(RecordCipher.seal(key, "token", text)))
        assertThrows(AEADBadTagException::class.java) { RecordCipher.open(key, "key", first) }
        first[15] = (first[15].toInt() xor 1).toByte()
        assertThrows(AEADBadTagException::class.java) { RecordCipher.open(key, "token", first) }
    }
}
