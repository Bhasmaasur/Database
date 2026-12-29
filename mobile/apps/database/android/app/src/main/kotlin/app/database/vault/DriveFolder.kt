package app.database.vault

import android.content.ActivityNotFoundException
import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.Cursor
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import android.system.ErrnoException
import android.system.Os
import android.system.OsConstants
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileNotFoundException
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.io.RandomAccessFile
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import kotlin.math.min

/**
 * Keeps files in a folder that the user picked in Android's file picker. The Google Drive app offers
 * its folders there, and does the talking to Google. So this needs no registration with Google.
 *
 * What the Drive app says about a folder can be a little old, and creating a file sometimes fails
 * the first time.
 *
 * Must be created before the activity starts.
 */
class DriveFolder(private val activity: ComponentActivity) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL = "app.database.vault/drive_folder"

        private const val DRIVE_APP = "com.google.android.apps.docs"
        private const val TAG = "DriveFolder"
        private const val BINARY = "application/octet-stream"
        private const val ACCESS =
            Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
        private const val LOADING_TIMEOUT = 25_000L
        private const val LOADING_POLL = 500L

        /** How long a document stays open after a piece of it was read. */
        private const val KEEP_OPEN = 20_000L

        /** Files up to this size are read again after they were written. */
        private const val VERIFY_LIMIT = 4L * 1024 * 1024
        
        /** Before the second, third and fourth attempt to write a file. */
        private val retryDelays = longArrayOf(500, 1500, 4000)
    }

    var channel: MethodChannel? = null

    private class Cancelled : Exception()

    private class OpenTree : ActivityResultContracts.OpenDocumentTree() {
        override fun createIntent(context: Context, input: Uri?): Intent =
            super.createIntent(context, input).addFlags(
                ACCESS or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PREFIX_URI_PERMISSION
            )
    }

    private val resolver: ContentResolver get() = activity.applicationContext.contentResolver
    private val workers = Executors.newCachedThreadPool()
    private val main = Handler(Looper.getMainLooper())
    private val cancelled = ConcurrentHashMap.newKeySet<String>()
    private var pending: MethodChannel.Result? = null

    private val picker = activity.registerForActivityResult(OpenTree()) { tree ->
        val result = pending ?: return@registerForActivityResult
        pending = null
        if (tree == null) return@registerForActivityResult result.success(null)
        PickerPlace.remember(activity, isBackup = true)
        run(result) { accept(tree) }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        fun <T> argument(name: String): T = call.argument<T>(name)!!
        fun tree(): Uri = Uri.parse(argument("tree"))
        fun number(name: String): Long = argument<Number>(name).toLong()
        when (call.method) {
            "pick" -> pick(result)
            "hasDriveApp" -> result.success(hasDriveApp())
            "info" -> run(result) { info(tree()) }
            "list" -> run(result) { list(tree()) }
            "write" -> run(result) {
                write(
                    tree(), argument("name"), File(argument<String>("path")),
                    number("offset"), number("length"), argument("transfer")
                )
            }
            "read" -> run(result) {
                read(
                    child(tree(), argument("id")), File(argument<String>("path")),
                    number("offset"), call.argument<Number>("length")?.toLong(),
                    argument("transfer")
                )
            }
            "delete" -> run(result) { argument<List<String>>("ids").forEach { delete(tree(), it) } }
            "release" -> run(result) { release(tree()) }
            "cancel" -> {
                cancelled.add(argument("transfer"))
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /** Runs [action] in the background, and answers with what it returns or throws. */
    private fun run(result: MethodChannel.Result, action: () -> Any?) {
        workers.execute {
            val answer: () -> Unit = try {
                val value = action().takeIf { it !is Unit }
                ({ result.success(value) })
            } catch (e: Exception) {
                val code = when (e) {
                    is Cancelled -> "CANCELLED"
                    // The user took the permission away, or removed the account.
                    is SecurityException -> "NO_ACCESS"
                    is FileNotFoundException -> "NOT_FOUND"
                    else -> "FAILED"
                }
                if (e !is Cancelled) Log.w(TAG, code, e)
                ({ result.error(code, e.message ?: e.javaClass.simpleName, null) })
            }
            main.post(answer)
        }
    }

    private fun hasDriveApp(): Boolean = try {
        activity.packageManager.getApplicationInfo(DRIVE_APP, 0).enabled
    } catch (e: PackageManager.NameNotFoundException) {
        false
    }

    private fun pick(result: MethodChannel.Result) {
        if (pending != null) {
            result.error("FAILED", "The picker is already open", null)
            return
        }
        pending = result
        try {
            picker.launch(null)
        } catch (e: ActivityNotFoundException) {
            pending = null
            result.error("NO_PICKER", e.message, null)
        }
    }

    private fun accept(tree: Uri): Map<String, Any?> {
        val isDrive = tree.authority.orEmpty().startsWith(DRIVE_APP)
        // Without this, the access would end when the phone restarts.
        if (isDrive) resolver.takePersistableUriPermission(tree, ACCESS)
        return info(tree) + mapOf("tree" to tree.toString(), "isDrive" to isDrive)
    }

    private fun root(tree: Uri): Uri =
        DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))

    private fun child(tree: Uri, id: String): Uri =
        DocumentsContract.buildDocumentUriUsingTree(tree, id)

    private fun info(tree: Uri): Map<String, Any?> {
        val columns = arrayOf(Document.COLUMN_DISPLAY_NAME, Document.COLUMN_FLAGS)
        return resolver.query(root(tree), columns, null, null, null)?.use {
            if (!it.moveToFirst()) throw FileNotFoundException("The folder is gone")
            mapOf(
                "name" to it.getString(0),
                "canCreate" to (it.getInt(1) and Document.FLAG_DIR_SUPPORTS_CREATE != 0)
            )
        } ?: throw IOException("No answer about the folder")
    }

    /** Lists the folder, after waiting for the Drive app to fetch what is new. */
    private fun list(tree: Uri): Map<String, Any?> {
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(
            tree, DocumentsContract.getTreeDocumentId(tree)
        )
        try {
            resolver.refresh(children, null, null)
        } catch (e: RuntimeException) {
            Log.i(TAG, "Cannot refresh the folder", e)
        }
        val deadline = SystemClock.elapsedRealtime() + LOADING_TIMEOUT
        while (true) {
            val (files, isLoading) = query(children)
            if (!isLoading || SystemClock.elapsedRealtime() > deadline) {
                return mapOf("files" to files, "isLoading" to isLoading)
            }
            Thread.sleep(LOADING_POLL)
        }
    }

    private fun query(children: Uri): Pair<List<Map<String, Any?>>, Boolean> {
        val columns = arrayOf(
            Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME, Document.COLUMN_SIZE,
            Document.COLUMN_MIME_TYPE
        )
        return resolver.query(children, columns, null, null, null)?.use { cursor ->
            val error = cursor.extras.getString(DocumentsContract.EXTRA_ERROR)
            if (error != null) throw IOException(error)
            val files = ArrayList<Map<String, Any?>>(cursor.count)
            while (cursor.moveToNext()) {
                if (cursor.getString(3) == Document.MIME_TYPE_DIR) continue
                files += mapOf(
                    "id" to cursor.getString(0),
                    "name" to cursor.getString(1),
                    "size" to cursor.longOrNull(2)
                )
            }
            files to cursor.extras.getBoolean(DocumentsContract.EXTRA_LOADING)
        } ?: throw IOException("No answer about the folder's files")
    }

    private fun Cursor.longOrNull(column: Int): Long? =
        if (isNull(column)) null else getLong(column)

    private fun write(
        tree: Uri, name: String, source: File, offset: Long, length: Long, transfer: String
    ): String {
        try {
            for (delay in retryDelays) {
                try {
                    return writeOnce(tree, name, source, offset, length, transfer)
                } catch (e: SecurityException) {
                    throw e
                } catch (e: Cancelled) {
                    throw e
                } catch (e: Exception) {
                    Log.i(TAG, "Writing again", e)
                    Thread.sleep(delay)
                }
            }
            return writeOnce(tree, name, source, offset, length, transfer)
        } finally {
            cancelled.remove(transfer)
        }
    }

    private fun writeOnce(
        tree: Uri, name: String, source: File, offset: Long, length: Long, transfer: String
    ): String {
        if (transfer in cancelled) throw Cancelled()
        val document = DocumentsContract.createDocument(resolver, root(tree), BINARY, name)
            ?: throw IOException("The file could not be created")
        try {
            resolver.openOutputStream(document, "w").use { output ->
                copy(source, offset, length, output ?: throw IOException("No output"), transfer)
            }
            verify(document, source, offset, length)
        } catch (e: Exception) {
            discard(document)
            throw e
        }
        return DocumentsContract.getDocumentId(document)
    }

    private fun discard(document: Uri) {
        try {
            DocumentsContract.deleteDocument(resolver, document)
        } catch (e: Exception) {
            Log.i(TAG, "Cannot remove an incomplete file", e)
        }
    }

    private fun copy(
        source: File, offset: Long, length: Long, output: OutputStream, transfer: String
    ) {
        RandomAccessFile(source, "r").use { input ->
            input.seek(offset)
            val buffer = ByteArray(256 * 1024)
            var done = 0L
            while (done < length) {
                if (transfer in cancelled) throw Cancelled()
                val count = input.read(buffer, 0, min(buffer.size.toLong(), length - done).toInt())
                if (count < 0) throw IOException("The file became shorter")
                output.write(buffer, 0, count)
                done += count
                report(transfer, done, length)
            }
            output.flush()
        }
    }

    /** The Drive app takes a moment to save what was written. */
    private fun verify(document: Uri, source: File, offset: Long, length: Long) {
        var problem: Exception? = null
        for (delay in longArrayOf(0, 300, 1000, 2500)) {
            Thread.sleep(delay)
            try {
                if (length <= VERIFY_LIMIT) {
                    val expected = ByteArray(length.toInt())
                    RandomAccessFile(source, "r").use {
                        it.seek(offset)
                        it.readFully(expected)
                    }
                    val stored = open(document).use { it.readBytes() }
                    if (stored.contentEquals(expected)) return
                    problem = IOException("${stored.size} of $length bytes were saved")
                } else {
                    // Unknown or zero while the Drive app has not looked at the file yet.
                    val size = size(document)
                    if (size == null || size == 0L || size == length) return
                    problem = IOException("$size of $length bytes were saved")
                }
            } catch (e: SecurityException) {
                throw e
            } catch (e: Exception) {
                problem = e
            }
        }
        throw problem!!
    }

    private fun size(document: Uri): Long? =
        resolver.query(document, arrayOf(Document.COLUMN_SIZE), null, null, null)?.use {
            if (it.moveToFirst()) it.longOrNull(0) else null
        }

    private fun open(document: Uri): InputStream =
        resolver.openInputStream(document) ?: throw IOException("The file cannot be read")

    private fun read(
        document: Uri, target: File, offset: Long, length: Long?, transfer: String
    ) {
        val reader = takeReader(document, offset)
        var isWhole = false
        try {
            reader.input.let { input ->
                val buffer = ByteArray(256 * 1024)
                skip(input, offset - reader.position, buffer, transfer)
                target.outputStream().use { output ->
                    var done = 0L
                    while (length == null || done < length) {
                        if (transfer in cancelled) throw Cancelled()
                        val wanted = if (length == null) buffer.size.toLong() else length - done
                        val count = input.read(buffer, 0, min(buffer.size.toLong(), wanted).toInt())
                        if (count < 0) break
                        output.write(buffer, 0, count)
                        done += count
                        report(transfer, done, length ?: done)
                    }
                    if (length != null && done < length) {
                        throw IOException("Only $done of $length bytes arrived")
                    }
                    reader.position = offset + done
                    isWhole = true
                }
            }
        } finally {
            cancelled.remove(transfer)
            if (isWhole && length != null) keepReader(document, reader) else reader.close()
        }
    }

    /**
     * A document that is being read piece by piece. The Drive app may fetch it from the beginning
     * whenever it is opened, so it stays open for the next piece.
     */
    private class Reader(val input: InputStream, var position: Long) {
        fun close() = try {
            input.close()
        } catch (e: IOException) {
            Log.i(TAG, "Cannot close a document", e)
        }
    }

    private val readers = HashMap<Uri, Reader>()

    private fun takeReader(document: Uri, offset: Long): Reader {
        val kept = synchronized(readers) { readers.remove(document) }
        if (kept != null) {
            if (kept.position <= offset) return kept
            kept.close()
        }
        val input = open(document)
        // Some apps can start anywhere, others only at the beginning.
        if (offset > 0 && input is FileInputStream) {
            try {
                Os.lseek(input.fd, offset, OsConstants.SEEK_SET)
                return Reader(input, offset)
            } catch (e: ErrnoException) {
                Log.i(TAG, "Reading from the beginning", e)
            }
        }
        return Reader(input, 0)
    }

    private fun keepReader(document: Uri, reader: Reader) {
        synchronized(readers) { readers.put(document, reader) }?.close()
        main.postDelayed({
            val isUnused = synchronized(readers) { readers.remove(document, reader) }
            if (isUnused) workers.execute(reader::close)
        }, KEEP_OPEN)
    }

    private fun skip(input: InputStream, offset: Long, buffer: ByteArray, transfer: String) {
        var left = offset
        while (left > 0) {
            if (transfer in cancelled) throw Cancelled()
            val count = input.read(buffer, 0, min(buffer.size.toLong(), left).toInt())
            if (count < 0) throw IOException("The file is too short")
            left -= count
        }
    }

    private fun report(transfer: String, done: Long, total: Long) {
        main.post {
            channel?.invokeMethod(
                "progress", mapOf("transfer" to transfer, "done" to done, "total" to total)
            )
        }
    }

    private fun delete(tree: Uri, id: String) {
        try {
            if (!DocumentsContract.deleteDocument(resolver, child(tree, id))) {
                throw java.io.IOException("Drive did not confirm deletion")
            }
        } catch (e: FileNotFoundException) {
            Log.i(TAG, "Already gone", e)
        }
    }

    private fun release(tree: Uri) {
        try {
            resolver.releasePersistableUriPermission(tree, ACCESS)
        } catch (e: SecurityException) {
            Log.i(TAG, "Had no access any more", e)
        }
    }
}
