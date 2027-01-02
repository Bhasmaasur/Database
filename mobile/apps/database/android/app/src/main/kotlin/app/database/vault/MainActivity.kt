package app.database.vault

import android.content.ClipData
import android.content.ClipboardManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PersistableBundle
import java.util.UUID
import android.content.Intent
import android.os.Bundle
import app.database.vault.pdf.PdfChannel
import app.database.vault.pdf.WebPageView
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec

class MainActivity: FlutterFragmentActivity() {
    private lateinit var driveAuth: DriveAuth
    private lateinit var driveFolder: DriveFolder
    private lateinit var phoneFiles: PhoneFiles
    private val startScreen = StartScreen(this)
    private val refreshRate = RefreshRate(this)
    private var pdfChannel: PdfChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        window.addFlags(android.view.WindowManager.LayoutParams.FLAG_SECURE)
        driveAuth = DriveAuth(this)
        driveFolder = DriveFolder(this)
        phoneFiles = PhoneFiles(this)
        super.onCreate(savedInstanceState)
        DocumentHost.init(this)
        startScreen.watch()
        // Going back to the app from the list of recent apps repeats the old intent.
        val isRepeated = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState == null && !isRepeated) phoneFiles.receive(DocumentHost.importIntent(intent))
    }

    override fun onPostResume() {
        super.onPostResume()
        // What the app draws on is there by now, and will be told as soon as it can be drawn on.
        refreshRate.ask()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            startScreen.onFocus()
            refreshRate.ask()
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        pdfChannel?.close()
        pdfChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        phoneFiles.receive(DocumentHost.importIntent(intent))
    }

    private val fileOpenerChannel = "app.database.vault/file_opener"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "app.database.vault/private_clipboard")
            .setMethodCallHandler { call, result ->
                if (call.method != "copy") return@setMethodCallHandler result.notImplemented()
                try {
                    val text = requireNotNull(call.arguments as? String)
                    val clipboard = requireNotNull(applicationContext.getSystemService(ClipboardManager::class.java))
                    val label = UUID.randomUUID().toString()
                    val clip = ClipData.newPlainText(label, text)
                    clip.description.extras = PersistableBundle().apply {
                        putBoolean("android.content.extra.IS_SENSITIVE", true)
                    }
                    clipboard.setPrimaryClip(clip)
                    // Keep only the random label. Never erase a subsequent copy.
                    Handler(Looper.getMainLooper()).postDelayed({
                        runCatching {
                            if (clipboard.primaryClipDescription?.label?.toString() == label) {
                                if (Build.VERSION.SDK_INT >= 28) clipboard.clearPrimaryClip()
                                else clipboard.setPrimaryClip(ClipData.newPlainText("", ""))
                            }
                        }
                    }, 30000L)
                    result.success(null)
                } catch (_: Exception) {
                    result.error("CLIPBOARD", "Clipboard unavailable", null)
                }
            }
        val secrets = DeviceSecrets(applicationContext)
        MethodChannel(
            messenger, "app.database.vault/device_secrets",
            StandardMethodCodec.INSTANCE, messenger.makeBackgroundTaskQueue(),
        ).setMethodCallHandler { call, result ->
            try {
                val name = requireNotNull(call.argument<String>("key"))
                when (call.method) {
                    "read" -> result.success(secrets.read(name))
                    "write" -> {
                        secrets.write(name, requireNotNull(call.argument<String>("value")))
                        result.success(null)
                    }
                    "delete" -> {
                        secrets.delete(name)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: Exception) {
                result.error("DEVICE_STORAGE", "Protected storage is unavailable.", null)
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.database.vault/updates")
            .setMethodCallHandler(UpdateInstaller(this))
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DriveAuth.CHANNEL)
            .setMethodCallHandler(driveAuth)
        driveFolder.channel =
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DriveFolder.CHANNEL)
                .apply { setMethodCallHandler(driveFolder) }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, Previews.CHANNEL)
            .setMethodCallHandler(Previews(applicationContext))
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, StartScreen.CHANNEL)
            .setMethodCallHandler(startScreen)
        phoneFiles.channel =
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PhoneFiles.CHANNEL)
                .apply { setMethodCallHandler(phoneFiles) }
        val pdf = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PdfChannel.CHANNEL)
        pdfChannel = PdfChannel(this, pdf).also(pdf::setMethodCallHandler)
        flutterEngine.platformViewsController.registry.registerViewFactory(
            WebPageView.TYPE, WebPageView.Factory(flutterEngine.dartExecutor.binaryMessenger),
        )
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, fileOpenerChannel)
            .setMethodCallHandler { call, result ->
                if (call.method == "clearWebSession") {
                    try {
                        WebPageView.clearSession { result.success(null) }
                    } catch (_: Exception) {
                        result.error("WEB_UNAVAILABLE", "Browser unavailable", null)
                    }
                } else if (call.method == "openFile") {
                    val filePath = call.argument<String>("filePath")
                    if (filePath == null) {
                        result.error("INVALID_ARGUMENT", "filePath is required", null)
                        return@setMethodCallHandler
                    }
                    val res = FileOpener.open(this, filePath)
                    result.success(res)
                } else {
                    result.notImplemented()
                }
            }
    }
}
