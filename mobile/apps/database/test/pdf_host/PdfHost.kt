package app.database.vault.pdf

import com.artifex.mupdf.fitz.PDFDocument
import com.google.gson.Gson
import java.util.Base64

/**
 * The PDF tools for tests on a computer. Reads one request in JSON from every line, and answers with
 * another. See pdf_host.dart for how it is built and started.
 */
fun main() {
    val gson = Gson()
    val open = HashMap<Int, PDFDocument>()
    var last = 0

    // Android gets these as numbers in a row.
    fun unpack(value: Any?): Any? = when (value) {
        is Map<*, *> -> value.mapValues { (key, inner) ->
            if (key == "points" || key == "areas") {
                (inner as List<*>).map { (it as Number).toDouble() }.toDoubleArray()
            } else unpack(inner)
        }
        is List<*> -> value.map(::unpack)
        else -> value
    }

    generateSequence(::readLine).forEach { line ->
        val request = gson.fromJson(line, Map::class.java)
        val a = unpack(request["arguments"]) as Map<*, *>
        fun number(name: String) = (a[name] as Number).toInt()
        val answer: Map<String, Any?> = try {
            val value: Any? = when (request["method"]) {
                "open" -> {
                    val document = PdfTools.open(a["path"] as String, a["password"] as String?)
                    open[++last] = document
                    PdfTools.describe(document) + ("id" to last)
                }
                "render" -> PdfTools.render(open.getValue(number("id")), number("page"), number("width"))
                    .mapValues { (_, it) -> if (it is ByteArray) Base64.getEncoder().encodeToString(it) else it }
                "letters" -> PdfTools.letters(open.getValue(number("id")), number("page"))
                "search" -> PdfTools.search(open.getValue(number("id")), a["text"] as String)
                "close" -> {
                    open.remove(number("id"))?.destroy()
                    null
                }
                "run" -> PdfTools.call(a["tool"] as String, a["arguments"] as Map<*, *>)
                else -> throw IllegalArgumentException("${request["method"]}")
            }
            check(value != Unit) { "Android cannot send this" }
            mapOf("value" to value)
        } catch (e: PasswordNeeded) {
            mapOf("error" to if (e.isWrong) "WRONG_PASSWORD" else "PASSWORD")
        } catch (e: ToolProblem) {
            mapOf("error" to "PROBLEM", "message" to e.message)
        } catch (e: Exception) {
            mapOf("error" to "BROKEN", "message" to e.stackTraceToString())
        }
        println(gson.toJson(answer))
    }
}
