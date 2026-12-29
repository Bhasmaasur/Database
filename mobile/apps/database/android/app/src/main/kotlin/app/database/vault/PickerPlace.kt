package app.database.vault

import android.content.Context
import android.content.Intent
import android.provider.DocumentsContract

/**
 * Android's file picker opens where the app used it last. Right after a folder was chosen for the
 * backup, that would be among the encrypted files. So then it opens in Downloads instead.
 */
object PickerPlace {
    private const val IS_BACKUP = "is_backup"
    private val downloads = DocumentsContract.buildDocumentUri(
        "com.android.externalstorage.documents", "primary:Download"
    )

    private fun memory(context: Context) =
        context.getSharedPreferences("picker_place", Context.MODE_PRIVATE)

    fun remember(context: Context, isBackup: Boolean) =
        memory(context).edit().putBoolean(IS_BACKUP, isBackup).apply()

    fun apply(context: Context, intent: Intent): Intent = intent.apply {
        if (memory(context).getBoolean(IS_BACKUP, true)) {
            putExtra(DocumentsContract.EXTRA_INITIAL_URI, downloads)
        }
    }
}
