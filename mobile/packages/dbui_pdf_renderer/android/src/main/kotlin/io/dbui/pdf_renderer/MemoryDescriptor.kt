package io.dbui.pdf_renderer

import android.content.Context
import android.os.Handler
import android.os.HandlerThread
import android.os.ParcelFileDescriptor
import android.os.ProxyFileDescriptorCallback
import android.os.storage.StorageManager
import kotlin.math.min

/** Lets Android read bytes as if they were a file, so that a document never has to be saved. */
object MemoryDescriptor {
  internal val handler by lazy {
    Handler(HandlerThread("memory-descriptor").apply { start() }.looper)
  }

  fun open(context: Context, bytes: ByteArray): ParcelFileDescriptor =
    context.getSystemService(StorageManager::class.java).openProxyFileDescriptor(
      ParcelFileDescriptor.MODE_READ_ONLY,
      object : ProxyFileDescriptorCallback() {
        override fun onGetSize(): Long = bytes.size.toLong()

        override fun onRead(offset: Long, size: Int, data: ByteArray): Int {
          if (offset >= bytes.size) return 0
          val count = min(size.toLong(), bytes.size - offset).toInt()
          bytes.copyInto(data, 0, offset.toInt(), offset.toInt() + count)
          return count
        }

        override fun onRelease() {}
      },
      handler,
    )
}
