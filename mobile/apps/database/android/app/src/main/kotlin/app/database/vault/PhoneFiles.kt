package app.database.vault

import android.content.ActivityNotFoundException
import android.content.ContentResolver
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.system.ErrnoException
import android.system.OsConstants
import android.util.Log
import android.view.WindowManager
import android.webkit.MimeTypeMap
import androidx.activity.ComponentActivity
import androidx.activity.result.contract.ActivityResultContract
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileNotFoundException
import java.io.InputStream
import java.io.OutputStream
import java.util.concurrent.Executors

/**
 * The user's files elsewhere on the phone: those picked or shared to be saved in the app, and those
 * downloaded from it.
 *
 * A picked file is only pointed to. Its content is fetched when its turn to be uploaded comes, so
 * that many large files never need the same space a second time.
 *
 * Must be created before the activity starts.
 */
class PhoneFiles(private val activity: ComponentActivity) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL = "app.database.vault/phone_files"

        private const val TAG = "PhoneFiles"
        private const val ANYTHING = "*/*"
        private const val BINARY = "application/octet-stream"
    }

    var channel: MethodChannel? = null

    private class PickFiles : ActivityResultContracts.OpenMultipleDocuments() {
        override fun createIntent(context: Context, input: Array<String>): Intent =
            PickerPlace.apply(
                context,
                super.createIntent(context, input).addCategory(Intent.CATEGORY_OPENABLE)
            )
    }

    private class NewFile(val name: String, val type: String)

    private class CreateFile : ActivityResultContract<NewFile, Uri?>() {
        override fun createIntent(context: Context, input: NewFile): Intent =
            PickerPlace.apply(
                context,
                Intent(Intent.ACTION_CREATE_DOCUMENT)
                    .addCategory(Intent.CATEGORY_OPENABLE)
                    .setType(input.type)
                    .putExtra(Intent.EXTRA_TITLE, input.name)
            )

        override fun parseResult(resultCode: Int, intent: Intent?): Uri? = intent?.data
    }

    private val resolver: ContentResolver get() = activity.applicationContext.contentResolver
    private val workers = Executors.newCachedThreadPool()
    private val main = Handler(Looper.getMainLooper())
    private var picking: MethodChannel.Result? = null
    private var saving: Pair<File, MethodChannel.Result>? = null

    /** Shared to the app, and not yet asked for. */
    private val shared = LinkedHashSet<Uri>()
    private val sharedText = mutableListOf<Map<String, String>>()

    private val picker = activity.registerForActivityResult(PickFiles()) { uris ->
        val result = picking ?: return@registerForActivityResult
        picking = null
        if (uris.isNotEmpty()) PickerPlace.remember(activity, isBackup = false)
        run(result) { uris.map(::describe) }
    }

    private val creator = activity.registerForActivityResult(CreateFile()) { target ->
        val (source, result) = saving ?: return@registerForActivityResult
        saving = null
        if (target == null) return@registerForActivityResult result.success(false)
        PickerPlace.remember(activity, isBackup = false)
        run(result) { save(source, target) }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        fun text(name: String): String = call.argument<String>(name)!!
        when (call.method) {
            "pick" -> {
                picking?.success(emptyList<Any>())
                picking = result
                launch(result) { picker.launch(arrayOf(ANYTHING)) }
            }
            "takeShared" -> {
                val uris = shared.toList()
                val texts = sharedText.toList()
                shared.clear()
                sharedText.clear()
                run(result) { uris.map(::describe) + texts }
            }
            "fetch" -> run(result) { fetch(Uri.parse(text("uri")), File(text("path"))) }
            "save" -> {
                saving?.second?.success(false)
                saving = File(text("path")) to result
                val name = text("name")
                launch(result) { creator.launch(NewFile(name, typeOf(name))) }
            }
            "saveAll" -> {
                val files = call.argument<Map<String, String>>("files")!!
                val folder = text("folder")
                run(result) { if (Build.VERSION.SDK_INT >= 29) download(files, folder) else false }
            }
            "keepAwake" -> {
                val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                if (call.arguments == true) {
                    activity.window.addFlags(flag)
                } else {
                    activity.window.clearFlags(flag)
                }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun launch(result: MethodChannel.Result, action: () -> Unit) {
        try {
            action()
        } catch (e: ActivityNotFoundException) {
            picking = null
            saving = null
            result.error("FAILED", e.message, null)
        }
    }

    /** Takes note of what another app shares with this one. */
    @Suppress("DEPRECATION") // Inspect the actual type before accepting single or multi extras.
    fun receive(intent: Intent?) {
        if (intent == null || (intent.action != Intent.ACTION_SEND &&
                intent.action != Intent.ACTION_SEND_MULTIPLE)) return

        val files = linkedSetOf<Uri>()
        val text = SharedText()
        fun addUri(uri: Uri?, attachment: Boolean = true) {
            when (uri?.scheme) {
                "https", "http" -> text.add(uri.toString())
                ContentResolver.SCHEME_CONTENT -> {
                    val authority = uri.authority?.substringAfterLast('@') ?: return
                    if (attachment && authority.isNotBlank() &&
                        !authority.startsWith(activity.packageName)) files.add(uri)
                }
            }
        }
        try {
            val extras = intent.extras
            when (val streams = extras?.get(Intent.EXTRA_STREAM)) {
                is Uri -> addUri(streams)
                is List<*> -> streams.filterIsInstance<Uri>().forEach { addUri(it) }
                is Array<*> -> streams.filterIsInstance<Uri>().forEach { addUri(it) }
            }
            text.add(extras?.get(Intent.EXTRA_TEXT))
            text.add(extras?.get(Intent.EXTRA_HTML_TEXT), rich = true)
            addUri(intent.data)
            // A text share can include a preview thumbnail just for the Sharesheet.
            val preview = intent.action == Intent.ACTION_SEND && files.isEmpty() &&
                intent.type?.startsWith("text/") == true && text.items().isNotEmpty()
            intent.clipData?.let { clip ->
                for (i in 0 until clip.itemCount) {
                    val item = clip.getItemAt(i)
                    text.add(item.text)
                    text.add(item.htmlText, rich = true)
                    addUri(item.uri, attachment = !preview)
                }
            }
        } catch (_: RuntimeException) {
            Log.w(TAG, "Invalid share payload")
        }
        val texts = text.items()
        if (files.isEmpty() && texts.isEmpty()) return
        shared.addAll(files)
        sharedText.addAll(texts)
        channel?.invokeMethod("shared", null)
    }

    /** Runs [action] in the background, and answers with what it returns or throws. */
    private fun run(result: MethodChannel.Result, action: () -> Any?) {
        workers.execute {
            val answer: () -> Unit = try {
                val value = action().takeIf { it !is Unit }
                ({ result.success(value) })
            } catch (e: Exception) {
                val code = when {
                    e is SecurityException || e is FileNotFoundException -> "NOT_FOUND"
                    (e.cause as? ErrnoException)?.errno == OsConstants.ENOSPC -> "NO_SPACE"
                    else -> "FAILED"
                }
                Log.w(TAG, code)
                ({ result.error(code, e.message ?: e.javaClass.simpleName, null) })
            }
            main.post(answer)
        }
    }

    private fun describe(uri: Uri): Map<String, Any?> {
        var name: String? = null
        var type: String? = null
        try {
            type = resolver.getType(uri)
            resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                if (it.moveToFirst()) name = it.getString(0)
            }
        } catch (e: Exception) {
            Log.w(TAG, "No name")
        }
        var shown = (name ?: uri.lastPathSegment.orEmpty()).substringAfterLast('/').trim()
        if (shown.isEmpty() || shown == "." || shown == "..") shown = "file"
        if (!shown.contains('.')) {
            MimeTypeMap.getSingleton().getExtensionFromMimeType(type)?.let { shown += ".$it" }
        }
        return mapOf("uri" to uri.toString(), "name" to shown)
    }

    private fun modified(uri: Uri): Long? = try {
        resolver.query(
            uri, arrayOf(DocumentsContract.Document.COLUMN_LAST_MODIFIED), null, null, null
        )?.use { if (it.moveToFirst() && !it.isNull(0)) it.getLong(0) else null }
    } catch (e: Exception) {
        null
    }

    private fun fetch(source: Uri, target: File) {
        target.parentFile?.mkdirs()
        try {
            val input = resolver.openInputStream(source) ?: throw FileNotFoundException("$source")
            input.use { from -> target.outputStream().use { copy(from, it, target) } }
        } catch (e: Exception) {
            target.delete()
            throw e
        }
        modified(source)?.takeIf { it > 0 }?.let(target::setLastModified)
    }

    private fun save(source: File, target: Uri): Boolean {
        try {
            val output = resolver.openOutputStream(target, "wt")
                ?: throw FileNotFoundException("$target")
            source.inputStream().use { from -> output.use { copy(from, it) } }
        } catch (e: Exception) {
            try {
                DocumentsContract.deleteDocument(resolver, target)
            } catch (_: Exception) {
            }
            throw e
        }
        return true
    }

    /** Puts [files], names by path, into [folder] of the phone's downloads, without a question. */
    @RequiresApi(29)
    private fun download(files: Map<String, String>, folder: String): Boolean {
        val made = mutableListOf<Uri>()
        try {
            for ((path, name) in files) {
                val target = resolver.insert(
                    MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                    ContentValues().apply {
                        put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                        put(MediaStore.MediaColumns.MIME_TYPE, typeOf(name))
                        put(MediaStore.MediaColumns.RELATIVE_PATH, "${Environment.DIRECTORY_DOWNLOADS}/$folder")
                    },
                ) ?: throw FileNotFoundException(name)
                made += target
                val output = resolver.openOutputStream(target) ?: throw FileNotFoundException(name)
                File(path).inputStream().use { from -> output.use { copy(from, it) } }
            }
        } catch (e: Exception) {
            for (uri in made) runCatching { resolver.delete(uri, null, null) }
            throw e
        }
        return true
    }

    private fun copy(from: InputStream, to: OutputStream, scratch: File? = null) {
        var untilSpaceCheck = 0
        val buffer = ByteArray(256 * 1024)
        while (true) {
            val count = from.read(buffer)
            if (count < 0) break
            if (scratch != null && untilSpaceCheck <= 0) {
                // Reserve space for vault transactions and draft writes.
                val free = scratch.usableSpace
                if (free in 1L..(16L * 1024 * 1024)) {
                    throw java.io.IOException("Insufficient storage for import")
                }
                untilSpaceCheck = 4 * 1024 * 1024
            }
            untilSpaceCheck -= count
            to.write(buffer, 0, count)
        }
        to.flush()
    }

    private fun typeOf(name: String): String =
        MimeTypeMap.getSingleton()
            .getMimeTypeFromExtension(name.substringAfterLast('.', "").lowercase()) ?: BINARY
}
