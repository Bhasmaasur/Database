package app.database.vault

import org.junit.Assert.assertEquals
import org.junit.Test

class SharedTextTest {
    @Test
    fun keepsPlainTextAndLinksOnceAcrossExtrasAndClip() {
        val data = SharedText()
        val note = "  नमस्ते 👋\nsecond line "
        val link = "https://example.org/?a=2&b=3#test"
        data.add(listOf(StringBuilder(note), link, null, 4))
        data.add(note)
        data.add(link)
        data.add("<b>hello</b>", rich = true)
        assertEquals(listOf(note, link), data.items().map { it["text"] })
        assertEquals(listOf("txt", "txt"), data.items().map { it["extension"] })
    }

    @Test
    fun acceptsOnlyMeaningfulTextAndFallsBackToMarkup() {
        val data = SharedText()
        data.add(arrayOf("  ", "\n"))
        assertEquals(0, data.items().size)
        data.add("<p>hello</p>", rich = true)
        assertEquals(mapOf("text" to "<p>hello</p>", "extension" to "html"), data.items().single())
    }
}
