package io.dbui.pdf_renderer

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.os.ProxyFileDescriptorCallback
import android.os.storage.StorageManager
import android.system.ErrnoException
import android.system.OsConstants
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.CompletableFuture
import java.util.concurrent.TimeUnit

/** PdfRenderer seeks on its worker, and only the descriptor worker waits for Dart.
 * Keep a small read-ahead buffer for adjacent filesystem reads. */
internal class RangeDescriptor(
    private val channel: MethodChannel,
    private val source: Int,
    private val length: Long,
) : ProxyFileDescriptorCallback() {
    private val main = Handler(Looper.getMainLooper())
    private var start = -1L
    private var buffer = ByteArray(0)

    fun open(context: Context): ParcelFileDescriptor =
        context.getSystemService(StorageManager::class.java).openProxyFileDescriptor(
            ParcelFileDescriptor.MODE_READ_ONLY, this, MemoryDescriptor.handler,
        )

    override fun onGetSize() = length

    override fun onRead(offset: Long, size: Int, data: ByteArray): Int {
        val count = minOf(size.toLong(), length - offset).toInt()
        if (offset >= length || count <= 0) return 0
        try {
            var copied = 0
            while (copied < count) {
                val pos = offset + copied
                if (pos < start || pos >= start + buffer.size) {
                    val block = 256 * 1024
                    val base = pos - pos % block
                    val bytes = readBlock(base, minOf(block.toLong(), length - base).toInt())
                    start = base
                    buffer = bytes
                }
                val from = (pos - start).toInt()
                val take = minOf(count - copied, buffer.size - from)
                buffer.copyInto(data, copied, from, from + take)
                copied += take
            }
            return copied
        } catch (error: Exception) {
            throw ErrnoException("read", OsConstants.EIO, error)
        }
    }

    private fun readBlock(offset: Long, count: Int): ByteArray {
        val result = CompletableFuture<ByteArray>()
        val args = mapOf("source" to source, "offset" to offset, "count" to count)
        main.post {
            try {
                channel.invokeMethod("read", args, object : MethodChannel.Result {
                    override fun success(value: Any?) {
                        if (value is ByteArray && value.size == count) result.complete(value)
                        else result.cancel(false)
                    }
                    override fun error(code: String, message: String?, details: Any?) {
                        result.cancel(false)
                    }
                    override fun notImplemented() { result.cancel(false) }
                })
            } catch (_: RuntimeException) {
                result.cancel(false)
            }
        }
        return result.get(90, TimeUnit.SECONDS)
    }

    override fun onRelease() { buffer = ByteArray(0) }
}
