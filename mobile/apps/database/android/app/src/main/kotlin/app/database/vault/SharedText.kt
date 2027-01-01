package app.database.vault

/** Android often sends the same payload twice, in the extras and in ClipData. */
internal class SharedText {
    private val values = linkedSetOf<String>()
    private val html = linkedSetOf<String>()

    fun add(value: Any?, rich: Boolean = false) {
        when (value) {
            is CharSequence -> if (value.isNotBlank()) {
                (if (rich) html else values).add(value.toString())
            }
            is List<*> -> value.filterIsInstance<CharSequence>().forEach { add(it, rich) }
            is Array<*> -> value.filterIsInstance<CharSequence>().forEach { add(it, rich) }
        }
    }

    // Keep HTML-only shares as editable source. Never load a shared URL or run markup.
    fun items(): List<Map<String, String>> {
        val rich = values.isEmpty()
        return (if (rich) html else values).map { text ->
            mapOf("text" to text, "extension" to if (rich) "html" else "txt")
        }
    }
}
