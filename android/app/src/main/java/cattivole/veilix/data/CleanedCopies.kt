package cattivole.veilix.data

import android.content.Context
import java.io.File
import java.util.UUID

/**
 * Cleaned photos on their way out. Another app can only be handed a file, so
 * they sit in the cache while their screen is open and are deleted with it.
 * What a killed app left behind goes at the next start.
 */
class CleanedCopies private constructor(private val dir: File) {

    /** Each file has its own folder, so equal names don't collide. */
    fun add(name: String, data: ByteArray): File =
        File(File(dir, UUID.randomUUID().toString()).apply { mkdirs() }, name).apply { writeBytes(data) }

    fun clear() {
        dir.deleteRecursively()
    }

    fun close() {
        clear()
        synchronized(open) { open -= dir }
    }

    companion object {
        /** Folders of the screens open right now; several can be, one per share. */
        private val open = HashSet<File>()

        private fun root(context: Context) = File(context.cacheDir, "cleaned")

        fun open(context: Context): CleanedCopies {
            val dir = File(root(context), UUID.randomUUID().toString())
            synchronized(open) { open += dir }
            return CleanedCopies(dir)
        }

        fun clearLeftovers(context: Context) {
            root(context).listFiles()?.forEach { dir ->
                if (synchronized(open) { dir !in open }) dir.deleteRecursively()
            }
        }
    }
}
