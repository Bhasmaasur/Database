package app.database.vault

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.ImageDecoder
import android.graphics.Matrix
import android.graphics.pdf.PdfRenderer
import android.media.ExifInterface
import android.media.MediaDataSource
import android.media.MediaMetadataRetriever
import android.net.ConnectivityManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.util.Log
import io.dbui.pdf_renderer.MemoryDescriptor
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileNotFoundException
import java.io.IOException
import java.io.InputStream
import java.nio.ByteBuffer
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Makes small pictures of documents, to recognise them by, and lighter copies of photos, to look at
 * without fetching the original.
 */
class Previews(private val context: Context) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL = "app.database.vault/previews"

        private const val TAG = "Previews"
        private const val SMALL_QUALITY = 72
        private const val LARGE_QUALITY = 84
    }

    /** Where a document is: a file, only in memory, or somewhere else on the phone. */
    private class Source(val file: File?, val bytes: ByteArray?, val uri: Uri?)

    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "isMetered") {
            val network = context.getSystemService(ConnectivityManager::class.java)
            return result.success(network.isActiveNetworkMetered)
        }
        if (call.method != "make") return result.notImplemented()
        val source = Source(
            call.argument<String>("path")?.let(::File),
            call.argument<ByteArray>("bytes"),
            call.argument<String>("uri")?.let(Uri::parse),
        )
        val kind = call.argument<String>("kind")!!
        val small = call.argument<Int>("small")!!
        val large = call.argument<Int>("large")
        worker.execute {
            val made = try {
                make(source, kind, small, large)
            } catch (e: Throwable) {
                // A strange file is no reason not to save it. That includes running out of memory.
                Log.w(TAG, "No preview", e)
                null
            }
            main.post { result.success(made) }
        }
    }

    private fun make(source: Source, kind: String, small: Int, large: Int?): Map<String, Any?>? {
        val picture = when (kind) {
            "image" -> image(source, large ?: small)
            "pdf" -> page(source, small)
            "video", "audio" -> frame(source, kind, small)
            else -> null
        } ?: return null
        val tiny = fit(picture, small)
        return mapOf(
            "small" to compress(tiny, SMALL_QUALITY),
            "large" to if (large == null) null else copy(picture),
        )
    }

    // Pictures

    private fun image(source: Source, longest: Int): Bitmap? {
        if (Build.VERSION.SDK_INT < 28) return decodeOld(source, longest)
        return try {
            decode(source, longest)
        } catch (e: IOException) {
            Log.i(TAG, "Trying another way", e)
            decodeOld(source, longest)
        }
    }

    @androidx.annotation.RequiresApi(28)
    private fun decode(source: Source, longest: Int): Bitmap {
        val from = when {
            source.bytes != null -> ImageDecoder.createSource(ByteBuffer.wrap(source.bytes))
            source.file != null -> ImageDecoder.createSource(source.file)
            else -> ImageDecoder.createSource(context.contentResolver, source.uri!!)
        }
        val picture = ImageDecoder.decodeBitmap(from) { decoder, info, _ ->
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            // Some phones cannot decode every photo to just any size.
            decoder.setTargetSampleSize(sampleSize(info.size.width, info.size.height, longest))
        }
        return fit(picture, longest)
    }

    /** How much smaller a picture can be decoded, and still be large enough. */
    private fun sampleSize(width: Int, height: Int, longest: Int): Int {
        var size = 1
        while (max(width, height) / (size * 2) >= longest) size *= 2
        return size
    }

    /** Before Android 9 the picture has to be turned by hand. */
    private fun decodeOld(source: Source, longest: Int): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        stream(source).use { BitmapFactory.decodeStream(it, null, bounds) }
        val options = BitmapFactory.Options().apply {
            inSampleSize = sampleSize(bounds.outWidth, bounds.outHeight, longest)
        }
        val picture = stream(source).use { BitmapFactory.decodeStream(it, null, options) }
            ?: return null
        val turn = try {
            stream(source).use {
                when (
                    ExifInterface(it).getAttributeInt(
                        ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL
                    )
                ) {
                    ExifInterface.ORIENTATION_ROTATE_90 -> 90f
                    ExifInterface.ORIENTATION_ROTATE_180 -> 180f
                    ExifInterface.ORIENTATION_ROTATE_270 -> 270f
                    else -> 0f
                }
            }
        } catch (e: Exception) {
            0f
        }
        val fitting = fit(picture, longest)
        if (turn == 0f) return fitting
        return Bitmap.createBitmap(
            fitting, 0, 0, fitting.width, fitting.height,
            Matrix().apply { postRotate(turn) }, true
        )
    }

    private fun stream(source: Source): InputStream = when {
        source.bytes != null -> ByteArrayInputStream(source.bytes)
        source.file != null -> FileInputStream(source.file)
        else -> context.contentResolver.openInputStream(source.uri!!)
            ?: throw FileNotFoundException("${source.uri}")
    }

    // Documents

    private fun page(source: Source, longest: Int): Bitmap? {
        val descriptor = when {
            source.bytes != null -> MemoryDescriptor.open(context, source.bytes)
            source.file != null ->
                ParcelFileDescriptor.open(source.file, ParcelFileDescriptor.MODE_READ_ONLY)
            else -> context.contentResolver.openFileDescriptor(source.uri!!, "r")
        } ?: return null
        val renderer = try {
            PdfRenderer(descriptor)
        } catch (e: Throwable) {
            // Such as one with a password.
            descriptor.close()
            throw e
        }
        return renderer.use {
            if (it.pageCount == 0) return null
            it.openPage(0).use { page ->
                // Drawn larger than needed, as thin lines get lost otherwise.
                val (width, height) = fitted(page.width, page.height, longest * 2, grow = true)
                val picture = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                picture.eraseColor(Color.WHITE)
                page.render(picture, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                picture
            }
        }
    }

    // Films and music

    private class Memory(private val bytes: ByteArray) : MediaDataSource() {
        override fun getSize(): Long = bytes.size.toLong()

        override fun readAt(position: Long, buffer: ByteArray, offset: Int, size: Int): Int {
            if (position >= bytes.size) return -1
            val count = min(size.toLong(), bytes.size - position).toInt()
            bytes.copyInto(buffer, offset, position.toInt(), position.toInt() + count)
            return count
        }

        override fun close() {}
    }

    private fun frame(source: Source, kind: String, longest: Int): Bitmap? {
        val retriever = MediaMetadataRetriever()
        try {
            when {
                source.bytes != null -> retriever.setDataSource(Memory(source.bytes))
                source.file != null -> retriever.setDataSource(source.file.path)
                // A film that is being played, from this app itself.
                source.uri!!.scheme == "http" ->
                    retriever.setDataSource(source.uri.toString(), emptyMap())
                else -> retriever.setDataSource(context, source.uri)
            }
            if (kind == "audio") {
                val cover = retriever.embeddedPicture ?: return null
                return image(Source(null, cover, null), longest)
            }
            // The very first moment is often black.
            val at = min(1_000_000L, duration(retriever) * 1000 / 4)
            return retriever.getFrameAtTime(at, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
        } finally {
            retriever.release()
        }
    }

    private fun duration(retriever: MediaMetadataRetriever): Long =
        retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull()
            ?: 0L

    // Sizes

    private fun fitted(
        width: Int, height: Int, longest: Int, grow: Boolean = false
    ): Pair<Int, Int> {
        var scale = longest.toDouble() / max(width, height)
        if (!grow) scale = min(scale, 1.0)
        return max(1, (width * scale).roundToInt()) to max(1, (height * scale).roundToInt())
    }

    private fun fit(picture: Bitmap, longest: Int): Bitmap {
        var current = picture
        // Halving first keeps details that a single large step would skip.
        while (max(current.width, current.height) >= longest * 2) {
            current = Bitmap.createScaledBitmap(
                current, max(1, current.width / 2), max(1, current.height / 2), true
            )
        }
        val (width, height) = fitted(current.width, current.height, longest)
        return if (width == current.width && height == current.height) {
            current
        } else {
            Bitmap.createScaledBitmap(current, width, height, true)
        }
    }

    /** WebP would be smaller, but takes ten times as long, which adds up with many photos. */
    private fun copy(picture: Bitmap): ByteArray {
        if (picture.hasAlpha()) return compress(picture, LARGE_QUALITY)
        val output = ByteArrayOutputStream()
        picture.compress(Bitmap.CompressFormat.JPEG, LARGE_QUALITY, output)
        return output.toByteArray()
    }

    @Suppress("DEPRECATION")
    private fun compress(picture: Bitmap, quality: Int): ByteArray {
        val format = if (Build.VERSION.SDK_INT >= 30) {
            Bitmap.CompressFormat.WEBP_LOSSY
        } else {
            Bitmap.CompressFormat.WEBP
        }
        val output = ByteArrayOutputStream()
        picture.compress(format, quality, output)
        return output.toByteArray()
    }
}
