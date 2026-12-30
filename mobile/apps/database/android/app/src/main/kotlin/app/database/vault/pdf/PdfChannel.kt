package app.database.vault.pdf

import android.app.Activity
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.artifex.mupdf.fitz.PDFDocument
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import kotlin.math.max

/** Brings [PdfTools] to the app. Pages are shown on one thread while a tool works on another. */
class PdfChannel(activity: Activity, private val channel: MethodChannel) :
    MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL = "app.database.vault/pdf"
    }

    private val main = Handler(Looper.getMainLooper())
    private val showing = Executors.newSingleThreadExecutor()
    private val working = Executors.newSingleThreadExecutor()
    private val writer = HtmlToPdf(activity)
    private val assets = activity.assets

    // Only used on [showing].
    private val open = HashMap<Int, PDFDocument>()
    private var lastID = 0

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val a = call.arguments as? Map<*, *> ?: emptyMap<String, Any>()
        when (call.method) {
            "open" -> showing.answer(result) {
                val document = PdfTools.open(a["path"] as String, a["password"] as String?)
                open[++lastID] = document
                PdfTools.describe(document) + ("id" to lastID)
            }
            "render" -> showing.answer(result) {
                PdfTools.render(document(a), a["page"] as Int, a["width"] as Int)
            }
            "letters" -> showing.answer(result) { PdfTools.letters(document(a), a["page"] as Int) }
            "search" -> showing.answer(result) { PdfTools.search(document(a), a["text"] as String) }
            "close" -> showing.answer(result) {
                open.remove(a["id"] as Int)?.destroy()
                null
            }
            "run" -> working.answer(result) {
                if (app.database.vault.MediaClip.handle(a["tool"] as String, a["arguments"] as Map<*, *>)) return@answer null
                var last = 0L
                PdfTools.call(a["tool"] as String, a["arguments"] as Map<*, *>) { done, total ->
                    val now = System.currentTimeMillis()
                    if (now - last > 80 || done == total) {
                        last = now
                        val news = mapOf("job" to a["job"], "done" to done, "total" to total)
                        main.post { channel.invokeMethod("progress", news) }
                    }
                }
            }
            "prepareImage" -> working.answer(result) {
                prepareImage(File(a["path"] as String), File(a["out"] as String), a["longest"] as Int)
                null
            }
            "compose" -> working.answer(result) { TextPdf(assets).write(a) }
            "write" -> writer.write(a) { pages, error ->
                when (error) {
                    null -> result.success(pages)
                    HtmlToPdf.SILENT -> result.error(error, null, null)
                    else -> result.error("BROKEN", error, null)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun document(a: Map<*, *>) = open.getValue(a["id"] as Int)

    /** Pictures of kinds that a PDF cannot hold become photos. */
    private fun prepareImage(source: File, target: File, longest: Int) {
        val picture = if (Build.VERSION.SDK_INT >= 28) {
            ImageDecoder.decodeBitmap(ImageDecoder.createSource(source)) { decoder, info, _ ->
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                val side = max(info.size.width, info.size.height)
                if (side > longest) {
                    decoder.setTargetSize(
                        info.size.width * longest / side, info.size.height * longest / side,
                    )
                }
            }
        } else {
            BitmapFactory.decodeFile(source.path) ?: throw ToolProblem("This picture cannot be read.")
        }
        target.parentFile?.mkdirs()
        target.outputStream().use {
            val format = if (picture.hasAlpha()) Bitmap.CompressFormat.PNG else Bitmap.CompressFormat.JPEG
            picture.compress(format, 92, it)
        }
        picture.recycle()
    }

    private fun ExecutorService.answer(result: MethodChannel.Result, action: () -> Any?) = execute {
        val answer: () -> Unit = try {
            val value = action();
            { result.success(value) }
        } catch (e: PasswordNeeded) {
            { result.error(if (e.isWrong) "WRONG_PASSWORD" else "PASSWORD", null, null) }
        } catch (e: app.database.vault.LocalPdf.TextLoss) {
            { result.error("PROBLEM", e.message, null) }
        } catch (e: ToolProblem) {
            { result.error("PROBLEM", e.message, null) }
        } catch (e: OutOfMemoryError) {
            { result.error("MEMORY", null, null) }
        } catch (e: Exception) {
            Log.w("PdfTools", "A tool failed", e);
            { result.error("BROKEN", e.toString(), null) }
        }
        main.post(answer)
    }

    fun close() {
        writer.close()
        working.shutdown()
        showing.execute {
            open.values.forEach { it.destroy() }
            open.clear()
        }
        showing.shutdown()
    }
}
