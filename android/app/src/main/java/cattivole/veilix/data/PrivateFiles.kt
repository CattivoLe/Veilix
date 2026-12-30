package cattivole.veilix.data

import java.io.File
import java.io.FileOutputStream
import java.io.IOException

/** A few small files by name. An interface so tests can fail or stop midway. */
interface PrivateFiles {
    fun exists(name: String): Boolean

    /** Null if there is no such file. */
    fun read(name: String): ByteArray?

    /** All or nothing: after a crash the file is either the old or the new one. */
    fun write(name: String, data: ByteArray)

    fun delete(name: String)
}

/** Files in [dir], which should be one the system leaves out of backups. */
class DirectoryFiles(private val dir: File) : PrivateFiles {
    override fun exists(name: String) = File(dir, name).exists()

    override fun read(name: String): ByteArray? = File(dir, name).takeIf { it.exists() }?.readBytes()

    override fun write(name: String, data: ByteArray) {
        if (!dir.isDirectory && !dir.mkdirs()) throw IOException("Couldn't create the folder")
        val draft = draft(name)
        try {
            FileOutputStream(draft).use {
                it.write(data)
                it.fd.sync()
            }
            // The time of a change would tell a password that was set later
            // from the random bytes written at the first launch.
            draft.setLastModified(FIXED_TIME_MS)
            if (!draft.renameTo(File(dir, name))) throw IOException("Couldn't replace the file")
            dir.setLastModified(FIXED_TIME_MS)
        } catch (e: IOException) {
            draft.delete()
            throw e
        }
    }

    override fun delete(name: String) {
        draft(name).delete()
        val file = File(dir, name)
        if (!file.delete() && file.exists()) throw IOException("Couldn't delete the file")
        dir.setLastModified(FIXED_TIME_MS)
    }

    private fun draft(name: String) = File(dir, "$name.new")

    private companion object {
        /** 1980-01-01, as in the ZIPs Veilix makes. */
        const val FIXED_TIME_MS = 315_532_800_000L
    }
}
