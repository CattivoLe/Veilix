package cattivole.veilix.ui.audio

import android.content.Context
import android.media.AudioManager
import android.media.AudioRecordingConfiguration
import android.media.MediaRecorder
import android.os.Build
import android.os.SystemClock
import java.io.File
import java.util.UUID

/**
 * Records a voice note with the settings both platforms share (AAC-LC in
 * MP4, mono, 22 050 Hz, 32 kbit/s). The encoder can only write to a file, so
 * it goes to `noBackupFilesDir/recording`: private to the app, excluded from
 * backups, and deleted as soon as the bytes are read back, on cancel and on
 * the next start. Main thread only; `MediaRecorder` calls back on the thread
 * that created it.
 */
class VoiceRecorder(private val context: Context) {

    private var recorder: MediaRecorder? = null
    private var file: File? = null
    private var startedAtMs = 0L

    val isRecording: Boolean get() = recorder != null

    /** Seconds since [start], for the timer. */
    val elapsedMs: Long
        get() = if (recorder != null) SystemClock.elapsedRealtime() - startedAtMs else 0L

    /**
     * Peak amplitude since the previous call, 0..1. `getMaxAmplitude` resets
     * on every read, so polling it gives the level over the last interval.
     */
    fun level(): Float {
        val amplitude = try { recorder?.maxAmplitude ?: 0 } catch (_: Throwable) { 0 }
        return (amplitude / 32767f).coerceIn(0f, 1f)
    }

    /**
     * Starts recording. [onMustStop] fires when [maxSeconds] is reached, when
     * the system silences the microphone for someone else (a call, another
     * recording app) or on an encoder error; the caller should then [stop]
     * and keep what was recorded. The size limit isn't used: the raw file
     * carries padding that packing removes, so the duration budget is what
     * keeps the result within the carrier.
     */
    fun start(maxSeconds: Int, onMustStop: () -> Unit) {
        cancel()
        val dir = recordingDir(context).apply { mkdirs() }
        val output = File(dir, "${UUID.randomUUID()}.m4a")
        // The Context constructor (API 31) ties the recording to this app's
        // attribution; older versions only have the plain one.
        val mr = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) MediaRecorder(context) else @Suppress("DEPRECATION") MediaRecorder()
        try {
            mr.setAudioSource(MediaRecorder.AudioSource.MIC)
            mr.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
            mr.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
            mr.setAudioChannels(CHANNELS)
            mr.setAudioSamplingRate(SAMPLE_RATE)
            mr.setAudioEncodingBitRate(BIT_RATE)
            mr.setMaxDuration(maxSeconds * 1000)
            mr.setOutputFile(output)
            mr.setOnInfoListener { _, what, _ ->
                if (what == MediaRecorder.MEDIA_RECORDER_INFO_MAX_DURATION_REACHED) onMustStop()
            }
            mr.setOnErrorListener { _, _, _ -> onMustStop() }
            mr.prepare()
            mr.start()
            // Android keeps a silenced recording running and writes silence;
            // stopping keeps what was said before the interruption.
            mr.registerAudioRecordingCallback(context.mainExecutor, object : AudioManager.AudioRecordingCallback() {
                override fun onRecordingConfigChanged(configs: List<AudioRecordingConfiguration>) {
                    if (configs.any { it.isClientSilenced }) onMustStop()
                }
            })
        } catch (t: Throwable) {
            mr.release()
            output.delete()
            throw t
        }
        recorder = mr
        file = output
        startedAtMs = SystemClock.elapsedRealtime()
    }

    /**
     * Finishes the file, reads it into memory and deletes it. Returns null
     * when nothing usable was recorded (`stop` throws if no audio frame was
     * written, e.g. on a stop right after start).
     */
    fun stop(): Recording? {
        val mr = recorder ?: return null
        val output = file
        val durationMs = elapsedMs
        recorder = null
        file = null
        return try {
            mr.stop()
            output?.readBytes()?.let { Recording(it, durationMs) }
        } catch (_: Throwable) {
            null
        } finally {
            mr.release()
            output?.delete()
        }
    }

    /** Drops the recording in progress, if any. */
    fun cancel() {
        val mr = recorder
        val output = file
        recorder = null
        file = null
        if (mr != null) {
            try { mr.stop() } catch (_: Throwable) {}
            mr.release()
        }
        output?.delete()
    }

    class Recording(val data: ByteArray, val durationMs: Long)

    companion object {
        const val SAMPLE_RATE = 22_050
        const val BIT_RATE = 32_000
        const val CHANNELS = 1

        fun recordingDir(context: Context): File = File(context.noBackupFilesDir, "recording")

        /** Anything left here was orphaned when the app died mid-recording. */
        fun clearLeftovers(context: Context) {
            recordingDir(context).deleteRecursively()
        }
    }
}
