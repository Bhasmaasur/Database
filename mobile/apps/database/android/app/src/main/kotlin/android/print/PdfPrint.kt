package android.print

import android.os.CancellationSignal
import android.os.ParcelFileDescriptor
import java.io.File

/**
 * Lets a page of a WebView write itself to a PDF file, without the dialog for printers.
 *
 * It has to be in this package, as the answers it waits for can only be made in here.
 */
class PdfPrint(private val adapter: PrintDocumentAdapter, private val attributes: PrintAttributes) {
    fun writeTo(file: File, onDone: (pages: Int, error: String?) -> Unit) {
        adapter.onStart()
        adapter.onLayout(null, attributes, CancellationSignal(), object : PrintDocumentAdapter.LayoutResultCallback() {
            override fun onLayoutFinished(info: PrintDocumentInfo, changed: Boolean) = write(file, onDone)

            override fun onLayoutFailed(error: CharSequence?) = finish(0, "${error ?: "layout"}", onDone)

            override fun onLayoutCancelled() = finish(0, "cancelled", onDone)
        }, null)
    }

    private fun write(file: File, onDone: (Int, String?) -> Unit) {
        file.parentFile?.mkdirs()
        val output = ParcelFileDescriptor.open(
            file,
            ParcelFileDescriptor.MODE_READ_WRITE or ParcelFileDescriptor.MODE_CREATE or
                ParcelFileDescriptor.MODE_TRUNCATE,
        )
        adapter.onWrite(arrayOf(PageRange.ALL_PAGES), output, CancellationSignal(),
            object : PrintDocumentAdapter.WriteResultCallback() {
                override fun onWriteFinished(pages: Array<out PageRange>?) {
                    output.close()
                    finish(pages?.sumOf { it.end - it.start + 1 } ?: 0, null, onDone)
                }

                override fun onWriteFailed(error: CharSequence?) {
                    output.close()
                    finish(0, "${error ?: "write"}", onDone)
                }

                override fun onWriteCancelled() {
                    output.close()
                    finish(0, "cancelled", onDone)
                }
            })
    }

    private fun finish(pages: Int, error: String?, onDone: (Int, String?) -> Unit) {
        adapter.onFinish()
        onDone(pages, error)
    }
}
