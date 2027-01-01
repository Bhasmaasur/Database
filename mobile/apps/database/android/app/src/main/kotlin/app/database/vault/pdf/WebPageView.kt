package app.database.vault.pdf

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Bitmap
import android.net.http.SslError
import android.view.View
import android.webkit.CookieManager
import android.webkit.ConsoleMessage
import android.webkit.WebSettings
import android.webkit.WebResourceResponse
import app.database.vault.WebOrigin
import java.io.ByteArrayInputStream
import android.webkit.SslErrorHandler
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebStorage
import android.webkit.WebView
import android.webkit.WebViewClient
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.File

/** A page of the internet that can be saved as a PDF. Starts a fresh browsing session before navigation. */
class WebPageView(context: Context, messenger: BinaryMessenger, id: Int) :
    PlatformView, MethodChannel.MethodCallHandler {
    companion object {
        const val TYPE = "app.database.vault/web_page"

        fun clearSession(done: () -> Unit) {
            WebStorage.getInstance().deleteAllData()
            val cookies = CookieManager.getInstance()
            cookies.removeAllCookies {
                cookies.flush()
                done()
            }
        }
    }

    private var disposed = false
    private var ready = false
    private var pending: String? = null

    class Factory(private val messenger: BinaryMessenger) :
        PlatformViewFactory(StandardMessageCodec.INSTANCE) {
        override fun create(context: Context, viewId: Int, args: Any?) =
            WebPageView(context, messenger, viewId)
    }

    private val channel = MethodChannel(messenger, "$TYPE/$id")

    @SuppressLint("SetJavaScriptEnabled")
    private val page = WebView(context).apply {
        importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_NO_EXCLUDE_DESCENDANTS
        CookieManager.getInstance().setAcceptThirdPartyCookies(this, false)
        settings.apply {
            cacheMode = WebSettings.LOAD_NO_CACHE
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            safeBrowsingEnabled = true
            allowFileAccessFromFileURLs = false
            allowUniversalAccessFromFileURLs = false
            javaScriptCanOpenWindowsAutomatically = false
            javaScriptEnabled = true
            domStorageEnabled = true
            allowFileAccess = false
            allowContentAccess = false
            useWideViewPort = true
            loadWithOverviewMode = true
            builtInZoomControls = true
            displayZoomControls = false
        }
        webChromeClient = object : WebChromeClient() {
            override fun onConsoleMessage(message: ConsoleMessage) = true

            override fun onProgressChanged(view: WebView, progress: Int) = tell("progress", progress)

            override fun onReceivedTitle(view: WebView, title: String?) = tell("title", title)
        }
        webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                if (WebOrigin.allowed(request.url.toString())) return false
                if (request.isForMainFrame) tell("failed", "Only secure HTTPS websites can open here.")
                return true
            }

            override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? {
                if (WebOrigin.allowed(request.url.toString())) return null
                return WebResourceResponse("text/plain", "utf-8", 403, "Blocked", emptyMap(),
                    ByteArrayInputStream(ByteArray(0)))
            }

            override fun onPageStarted(view: WebView, url: String, icon: Bitmap?) = tell("address", url)

            // Room to scroll the end of the page out from under the app's button. Not in print.
            override fun onPageFinished(view: WebView, url: String?) = view.evaluateJavascript(
                "try{const s=new CSSStyleSheet();s.replaceSync('@media screen{html{padding-bottom:96px}}');" +
                    "document.adoptedStyleSheets=[...document.adoptedStyleSheets,s]}catch(e){}",
                null,
            )

            override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
                if (request.isForMainFrame) tell("failed", error.description?.toString())
            }

            override fun onReceivedSslError(view: WebView, handler: SslErrorHandler, error: SslError) {
                handler.cancel()
                if (error.url == view.url) tell("failed", "Its connection is not private.")
            }
        }
    }

    init {
        channel.setMethodCallHandler(this)
        page.clearCache(true)
        clearSession {
            if (!disposed) {
                ready = true
                pending?.let { page.loadUrl(it) }
                pending = null
            }
        }
    }

    private fun tell(what: String, value: Any?) = channel.invokeMethod(what, value)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "load" -> {
                val url = call.arguments as String
                if (!WebOrigin.allowed(url)) {
                    tell("failed", "Only secure HTTPS websites can open here.")
                } else if (ready) {
                    page.loadUrl(url)
                } else {
                    pending = url
                }
                result.success(null)
            }
            "back" -> {
                val can = page.canGoBack()
                if (can) page.goBack()
                result.success(can)
            }
            "save" -> {
                val paper = call.argument<List<Double>>("paper")!!
                HtmlToPdf.print(
                    page, File(call.argument<String>("out")!!), paper[0], paper[1],
                    call.argument<List<Double>>("margins")!!,
                ) { pages, error ->
                    when (error) {
                        null -> result.success(pages)
                        HtmlToPdf.SILENT -> result.error(error, null, null)
                        else -> result.error("BROKEN", error, null)
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    override fun getView(): View = page

    override fun dispose() {
        disposed = true
        pending = null
        channel.setMethodCallHandler(null)
        page.clearHistory()
        page.clearFormData()
        page.stopLoading()
        page.clearCache(true)
        page.destroy()
        clearSession {}
    }
}
