package app.database.vault.pdf

import android.annotation.SuppressLint
import android.app.Activity
import android.os.Handler
import android.os.Looper
import android.print.PdfPrint
import android.print.PrintAttributes
import android.util.Log
import android.view.View
import android.view.ViewGroup
import android.webkit.ConsoleMessage
import android.webkit.JavascriptInterface
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import java.io.ByteArrayInputStream
import java.io.File
import java.io.FileInputStream
import kotlin.math.roundToInt

/**
 * Writes Word documents to PDF with the phone's own browser, which has letters for every language. What it shows comes from this app alone: nothing is fetched from the internet.
 */
class HtmlToPdf(private val activity: Activity) {
    companion object {
        private const val HOME = "https://database.invalid/"

        /** How long a page may take to load, to get ready, and to be printed. */
        private const val LOADING = 12_000L
        private const val WORKING = 90_000L
        private const val PRINTING = 30_000L

        /** On some phones the browser never answers when nobody sees it. */
        const val SILENT = "SILENT"

        /** Sizes in points, 1/72 inch. */
        fun print(
            view: WebView,
            file: File,
            width: Double,
            height: Double,
            margins: List<Double>,
            onDone: (Int, String?) -> Unit,
        ) {
            var isDone = false
            val main = Handler(Looper.getMainLooper())
            fun finish(pages: Int, error: String?) {
                if (isDone) return
                isDone = true
                main.removeCallbacksAndMessages(null)
                onDone(pages, error)
            }
            main.postDelayed({ finish(0, SILENT) }, PRINTING)
            fun mils(points: Double) = (points / 72 * 1000).roundToInt()
            val attributes = PrintAttributes.Builder()
                .setMediaSize(PrintAttributes.MediaSize("page", "page", mils(width), mils(height)))
                .setResolution(PrintAttributes.Resolution("pdf", "pdf", 600, 600))
                .setMinMargins(
                    PrintAttributes.Margins(
                        mils(margins[0]), mils(margins[1]), mils(margins[2]), mils(margins[3]),
                    ),
                )
                .setColorMode(PrintAttributes.COLOR_MODE_COLOR)
                .build()
            PdfPrint(view.createPrintDocumentAdapter("document"), attributes).writeTo(file, ::finish)
        }
    }

    private val main = Handler(Looper.getMainLooper())
    private var current: WebView? = null

    /**
     * Shows [a]'s html and prints it when it is ready. The page can fetch `file/<name>` from
     * [a]'s files and `asset/<name>` from the app. If it calls `Phone.ready(...)`, it is printed
     * with the size and margins given there, and at once when it is loaded otherwise.
     */
    @SuppressLint("SetJavaScriptEnabled")
    fun write(a: Map<*, *>, onDone: (Int, String?) -> Unit) {
        close()
        val files = a["files"] as? Map<*, *> ?: emptyMap<String, String>()
        val html = a["html"] as String
        val waits = a["waits"] == true
        val out = File(a["out"] as String)
        val view = try {
            WebView(activity)
        } catch (e: Exception) {
            // While it is being updated, or if it was turned off
            Log.w("HtmlToPdf", "No browser")
            return onDone(0, SILENT)
        }
        current = view
        var isDone = false

        fun finish(pages: Int, error: String?) {
            if (isDone) return
            isDone = true
            if (current === view) current = null
            main.post { discard(view) }
            onDone(pages, error)
        }

        fun print(width: Double, height: Double, margins: List<Double>) {
            // Its pictures and letters need a moment after they are loaded.
            main.postDelayed({
                if (!isDone) print(view, out, width, height, margins, ::finish)
            }, 300)
        }

        var isLoaded = false
        main.postDelayed({ if (!isLoaded) finish(0, SILENT) }, LOADING)
        main.postDelayed({ finish(0, SILENT) }, WORKING)
        view.setRendererPriorityPolicy(WebView.RENDERER_PRIORITY_IMPORTANT, false)
        view.resumeTimers()
        view.settings.apply {
            // Only the bundled Word template requires scripts and the print bridge.
            javaScriptEnabled = waits
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            allowFileAccessFromFileURLs = false
            allowUniversalAccessFromFileURLs = false
            allowFileAccess = false
            allowContentAccess = false
            cacheMode = WebSettings.LOAD_NO_CACHE
        }
        if (waits) view.addJavascriptInterface(object {
            @JavascriptInterface
            fun ready(width: Double, height: Double, top: Double, right: Double, bottom: Double, left: Double) {
                main.post { print(width, height, listOf(left, top, right, bottom)) }
            }

            @JavascriptInterface
            fun failed(message: String) {
                main.post { finish(0, message) }
            }
        }, "Phone")
        view.webChromeClient = object : WebChromeClient() {
            override fun onConsoleMessage(message: ConsoleMessage): Boolean {
                return true
            }
        }
        view.webViewClient = object : WebViewClient() {
            override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? {
                val path = request.url.path.orEmpty().removePrefix("/")
                val stream = try {
                    when {
                        !waits || request.isForMainFrame || !request.url.toString().startsWith(HOME) -> null
                        path == "file/document" -> FileInputStream(files[path.removePrefix("file/")] as String)
                        path == "asset/jszip.min.js" || path == "asset/docx-preview.min.js" ->
                            activity.assets.open("flutter_assets/assets/web/${path.removePrefix("asset/")}")
                        else -> null
                    }
                } catch (_: Exception) {
                    null
                }
                val type = if (path.endsWith(".js")) "text/javascript" else "application/octet-stream"
                return WebResourceResponse(type, null, stream ?: ByteArrayInputStream(ByteArray(0)))
            }

            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest) = true

            override fun onPageFinished(view: WebView, url: String?) {
                isLoaded = true
                if (!waits) {
                    @Suppress("UNCHECKED_CAST")
                    val paper = a["paper"] as List<Double>
                    @Suppress("UNCHECKED_CAST")
                    print(paper[0], paper[1], a["margins"] as List<Double>)
                }
            }
        }
        // As wide as a sheet of A4 on a screen, for pages that ask.
        val spec = View.MeasureSpec.makeMeasureSpec(794, View.MeasureSpec.EXACTLY)
        view.measure(spec, View.MeasureSpec.makeMeasureSpec(1123, View.MeasureSpec.EXACTLY))
        view.layout(0, 0, 794, 1123)
        // Behind the app, where nobody sees it. On its own a page can stop to wait forever for a
        // screen to draw on.
        view.importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
        view.isFocusable = false
        view.isFocusableInTouchMode = false
        activity.findViewById<ViewGroup>(android.R.id.content)
            ?.addView(view, 0, ViewGroup.LayoutParams(794, 1123))
        view.loadDataWithBaseURL(HOME, html, "text/html", "utf-8", null)
    }

    fun close() {
        current?.let(::discard)
        current = null
    }

    private fun discard(view: WebView) {
        (view.parent as? ViewGroup)?.removeView(view)
        view.destroy()
    }
}
