package cattivole.veilix.data

import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Environment
import android.provider.MediaStore
import java.io.OutputStream

/** Files leaving the app: what they're called and how they get to Downloads. */
object PhotoExport {

    /** A camera-like name: the file leaves the device and its name goes with it. */
    fun neutralFileName(extension: String) = "IMG_${(1000..9999).random()}.$extension"

    /**
     * Writes a byte buffer into Downloads/Veilix/ as [displayName] with the
     * given MIME type. Null if it couldn't be written.
     */
    fun saveToDownloads(context: Context, data: ByteArray, displayName: String, mimeType: String): Uri? {
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, displayName)
            put(MediaStore.Downloads.MIME_TYPE, mimeType)
            put(
                MediaStore.Downloads.RELATIVE_PATH,
                Environment.DIRECTORY_DOWNLOADS + "/Veilix"
            )
            put(MediaStore.Downloads.IS_PENDING, 1)
        }

        val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: return null

        return try {
            resolver.openOutputStream(uri).use { os: OutputStream? ->
                if (os == null) error("openOutputStream returned null")
                os.write(data)
            }
            values.clear()
            values.put(MediaStore.Downloads.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            uri
        } catch (_: Throwable) {
            resolver.delete(uri, null, null)
            null
        }
    }
}
