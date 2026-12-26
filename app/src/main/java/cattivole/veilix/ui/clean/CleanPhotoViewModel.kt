package cattivole.veilix.ui.clean

import android.app.Application
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.FileProvider
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import cattivole.veilix.R
import cattivole.veilix.core.photo.PhotoFindings
import cattivole.veilix.core.photo.PhotoFormat
import cattivole.veilix.core.photo.PhotoMetadata
import cattivole.veilix.data.CleanedCopies
import cattivole.veilix.data.PhotoExport
import cattivole.veilix.ui.StatusBanner
import cattivole.veilix.ui.image.PhotoCleaner
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.io.IOException

/**
 * "Clean photo before sending": reads what the chosen photos give away, makes
 * copies without it, and hands the copies to the share sheet or Downloads.
 * Photos are read one at a time and not kept, so many can be cleaned at once.
 */
class CleanPhotoViewModel(application: Application) : AndroidViewModel(application) {

    enum class Phase { EMPTY, READING, READY, CLEANING, DONE }

    class Photo(
        val uri: Uri,
        val thumbnail: Bitmap? = null,
        /** Null until read. */
        val findings: PhotoFindings? = null,
        val copy: Copy? = null,
        /** Why there's no copy, once that's known. */
        val problem: Int? = null
    ) {
        fun with(
            thumbnail: Bitmap? = this.thumbnail,
            findings: PhotoFindings? = this.findings,
            copy: Copy? = this.copy,
            problem: Int? = this.problem
        ) = Photo(uri, thumbnail, findings, copy, problem)
    }

    /** A cleaned copy waiting in the cache. */
    class Copy(
        val file: File,
        val format: PhotoFormat,
        val sizeBytes: Long,
        val isRecompressed: Boolean,
        val lostHdr: Boolean
    )

    var phase by mutableStateOf(Phase.EMPTY)
        private set
    var photos by mutableStateOf<List<Photo>>(emptyList())
        private set
    var banner by mutableStateOf<StatusBanner?>(null)
        private set
    var isSaving by mutableStateOf(false)
        private set
    /** System share sheet for the copies; the UI launches it and reports back. */
    var pendingShareIntent by mutableStateOf<Intent?>(null)
        private set

    private val copies = CleanedCopies.open(application)
    private var job: Job? = null

    init {
        viewModelScope.launch(Dispatchers.IO) { CleanedCopies.clearLeftovers(application) }
    }

    override fun onCleared() = copies.close()

    /** From the picker or the share sheet. Replaces whatever was here. */
    fun onPhotosSelected(uris: List<Uri>) {
        if (uris.isEmpty()) return
        val previous = job
        previous?.cancel()
        banner = null
        photos = uris.distinct().map { Photo(it) }
        phase = Phase.READING
        job = viewModelScope.launch {
            previous?.join()
            withContext(Dispatchers.IO) { copies.clear() }
            for (index in photos.indices) {
                val photo = photos[index]
                update(index, withContext(Dispatchers.IO) { read(photo) })
            }
            phase = Phase.READY
        }
    }

    fun onClean() {
        if (phase != Phase.READY) return
        banner = null
        phase = Phase.CLEANING
        job = viewModelScope.launch {
            val names = HashSet<String>()
            for (index in photos.indices) {
                val photo = photos[index]
                if (photo.findings == null) continue
                update(index, withContext(Dispatchers.Default) { clean(photo, names) })
            }
            val done = photos.count { it.copy != null }
            phase = if (done > 0) Phase.DONE else Phase.READY
            banner = when (done) {
                photos.size -> StatusBanner(StatusBanner.Kind.Success, text(R.string.clean_done))
                0 -> StatusBanner(StatusBanner.Kind.Error, text(R.string.clean_failed))
                else -> StatusBanner(StatusBanner.Kind.Error, text(R.string.clean_partial))
            }
        }
    }

    fun onShare() {
        val ready = photos.mapNotNull { it.copy }
        if (ready.isEmpty()) return
        val app = getApplication<Application>()
        val uris = ready.map { FileProvider.getUriForFile(app, "${app.packageName}.fileprovider", it.file) }
        val type = ready.map { it.format.mimeType }.distinct().singleOrNull() ?: "image/*"
        val send = if (uris.size == 1) {
            Intent(Intent.ACTION_SEND).putExtra(Intent.EXTRA_STREAM, uris.first())
        } else {
            Intent(Intent.ACTION_SEND_MULTIPLE).putParcelableArrayListExtra(Intent.EXTRA_STREAM, ArrayList(uris))
        }
        send.type = type
        send.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        pendingShareIntent = Intent.createChooser(send, null)
    }

    fun onShareIntentLaunched() {
        pendingShareIntent = null
    }

    fun onSave() {
        val ready = photos.mapNotNull { it.copy }
        if (ready.isEmpty() || isSaving) return
        val app = getApplication<Application>()
        isSaving = true
        viewModelScope.launch {
            val saved = withContext(Dispatchers.IO) {
                ready.count { copy ->
                    try {
                        PhotoExport.saveToDownloads(app, copy.file.readBytes(), copy.file.name, copy.format.mimeType) != null
                    } catch (_: IOException) { false }
                }
            }
            isSaving = false
            banner = if (saved == ready.size) {
                StatusBanner(StatusBanner.Kind.Success, text(R.string.status_saved_to_downloads))
            } else {
                StatusBanner(StatusBanner.Kind.Error, text(R.string.clean_save_failed))
            }
        }
    }

    // ─── Internals ────────────────────────────────────────────────────

    private fun update(index: Int, photo: Photo) {
        photos = photos.toMutableList().also { it[index] = photo }
    }

    private fun read(photo: Photo): Photo = try {
        val data = bytes(photo.uri)
        val thumbnail = PhotoCleaner.thumbnail(data, THUMBNAIL_EDGE) ?: throw PhotoCleaner.Unreadable()
        photo.with(thumbnail = thumbnail, findings = PhotoMetadata.inspect(data))
    } catch (_: Throwable) {
        // Gone, not a picture, or too large for the memory there is.
        photo.with(problem = R.string.clean_unreadable)
    }

    private fun clean(photo: Photo, names: MutableSet<String>): Photo = try {
        val cleaned = PhotoCleaner.clean(bytes(photo.uri))
        var name: String
        do name = PhotoExport.neutralFileName(cleaned.format.extension) while (!names.add(name))
        val file = copies.add(name, cleaned.data)
        photo.with(
            copy = Copy(file, cleaned.format, cleaned.data.size.toLong(), cleaned.isRecompressed, cleaned.lostHdr),
            problem = null
        )
    } catch (_: Throwable) {
        photo.with(problem = R.string.clean_failed)
    }

    private fun bytes(uri: Uri): ByteArray =
        getApplication<Application>().contentResolver.openInputStream(uri)?.use { it.readBytes() }
            ?: throw PhotoCleaner.Unreadable()

    private fun text(id: Int) = getApplication<Application>().getString(id)

    private companion object {
        const val THUMBNAIL_EDGE = 256
    }
}
