package cattivole.veilix.ui.audio

import android.media.AudioAttributes
import android.media.MediaDataSource
import android.media.MediaPlayer
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlin.coroutines.resume

/**
 * Plays a voice note straight from memory: `MediaPlayer` reads the bytes
 * through a [MediaDataSource], so the decrypted sound is never written to
 * disk. Whether the system player accepts the bytes is the last word on
 * showing a player at all: if [load] fails, or playback errors out later,
 * [isLoaded] turns false and the file is shown like any other. Main thread
 * only; the state is Compose-observable.
 */
class AudioNotePlayer(private val scope: CoroutineScope) {

    var isLoaded by mutableStateOf(false)
        private set
    var isPlaying by mutableStateOf(false)
        private set
    var positionMs by mutableStateOf(0L)
        private set
    var durationMs by mutableStateOf(0L)
        private set

    private var player: MediaPlayer? = null
    private var progressJob: Job? = null
    /** Bumped on every load and release, so a load that lost the race is dropped. */
    private var generation = 0

    /** Prepares [data]; false if the system player won't take it. */
    suspend fun load(data: ByteArray): Boolean {
        release()
        val loadGeneration = ++generation
        val mp = MediaPlayer()
        val prepared = try {
            suspendCancellableCoroutine { cont ->
                mp.setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build()
                )
                mp.setOnPreparedListener { if (cont.isActive) cont.resume(true) }
                mp.setOnErrorListener { _, _, _ ->
                    if (cont.isActive) cont.resume(false)
                    true
                }
                mp.setDataSource(MemoryDataSource(data))
                mp.prepareAsync()
            }
        } catch (e: CancellationException) {
            mp.release()
            throw e
        } catch (_: Throwable) {
            false
        }
        if (!prepared || loadGeneration != generation || mp.duration <= 0) {
            mp.release()
            return false
        }
        mp.setOnCompletionListener {
            stopProgress()
            isPlaying = false
            positionMs = 0
            it.seekTo(0)
        }
        // A file that prepared but can't be decoded further loses its player.
        mp.setOnErrorListener { _, _, _ ->
            release()
            true
        }
        player = mp
        durationMs = mp.duration.toLong()
        positionMs = 0
        isLoaded = true
        return true
    }

    fun toggle() = if (isPlaying) pause() else play()

    fun play() {
        val mp = player ?: return
        try {
            mp.start()
        } catch (_: IllegalStateException) {
            release()
            return
        }
        isPlaying = true
        progressJob?.cancel()
        progressJob = scope.launch {
            while (isActive) {
                positionMs = mp.currentPosition.toLong()
                delay(PROGRESS_INTERVAL_MS)
            }
        }
    }

    fun pause() {
        val mp = player ?: return
        stopProgress()
        if (isPlaying) {
            try { mp.pause() } catch (_: IllegalStateException) {}
        }
        isPlaying = false
        positionMs = try { mp.currentPosition.toLong() } catch (_: IllegalStateException) { positionMs }
    }

    fun seekTo(ms: Long) {
        val mp = player ?: return
        val target = ms.coerceIn(0, durationMs)
        try {
            mp.seekTo(target, MediaPlayer.SEEK_CLOSEST)
        } catch (_: IllegalStateException) {
            return
        }
        positionMs = target
    }

    /** Stops and frees the player; safe to call at any time. */
    fun release() {
        generation++
        stopProgress()
        player?.release()
        player = null
        isLoaded = false
        isPlaying = false
        positionMs = 0
        durationMs = 0
    }

    private fun stopProgress() {
        progressJob?.cancel()
        progressJob = null
    }

    /** The note's bytes as a seekable source; nothing is copied to a file. */
    private class MemoryDataSource(private val data: ByteArray) : MediaDataSource() {
        override fun readAt(position: Long, buffer: ByteArray, offset: Int, size: Int): Int {
            if (position >= data.size) return -1
            val count = minOf(size.toLong(), data.size - position).toInt()
            System.arraycopy(data, position.toInt(), buffer, offset, count)
            return count
        }

        override fun getSize(): Long = data.size.toLong()

        override fun close() {}
    }

    private companion object {
        const val PROGRESS_INTERVAL_MS = 100L
    }
}
