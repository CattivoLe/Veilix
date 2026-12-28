package cattivole.veilix.core.audio

import java.util.Locale
import kotlin.math.floor
import kotlin.math.min

/**
 * How long a voice note can be for a given carrier. The recording is AAC at
 * a fixed bit rate, so its size is close to linear in time: [BYTES_PER_SECOND]
 * per second plus [HEADER_RESERVE] for the container after packing. Same
 * constants and formulas as iOS `VoiceNoteBudget`, so both platforms promise
 * the same length for the same picture.
 */
object VoiceNoteBudget {

    /** Name every voice note gets; it travels as an ordinary file. */
    const val FILE_NAME = "voice.m4a"

    /**
     * Estimated bytes per second: 32 kbit/s of audio plus ≈86 bytes/s of
     * per-frame size table. Measured on macOS and at ≈4 086 on the Android
     * emulator; both platforms use the same, larger, figure.
     */
    const val BYTES_PER_SECOND = 4100

    /** Fixed room for `ftyp` and `moov` after packing. */
    const val HEADER_RESERVE = 4096

    /** Upper limit regardless of space: 15 minutes. */
    const val MAX_SECONDS = 900

    /** Shorter recordings are discarded as accidental taps. */
    const val MIN_DURATION_MS = 1000L

    /** File envelope without data: kind byte, name length, then [FILE_NAME]. */
    const val ENVELOPE_OVERHEAD = 1 + 1 + 9

    /** AEAD tag added when the payload is encrypted. */
    const val TAG_BYTES = 16

    /** Fill level past which `CapacityIndicator` warns that the payload is easier to detect. */
    const val DETECTABLE_RATIO = 0.11

    /** Payload bytes besides the recording itself (compression is off for notes). */
    fun overheadBytes(hasPassword: Boolean): Int =
        ENVELOPE_OVERHEAD + if (hasPassword) TAG_BYTES else 0

    /** What a recording of [dataBytes] takes in the carrier, counted like `CapacityIndicator`. */
    fun usedBytes(dataBytes: Int, hasPassword: Boolean): Int = dataBytes + overheadBytes(hasPassword)

    /** Estimate for [seconds] of recording, for the fill bar while it runs. */
    fun estimatedUsedBytes(seconds: Double, hasPassword: Boolean): Double =
        HEADER_RESERVE + seconds * BYTES_PER_SECOND + overheadBytes(hasPassword)

    /**
     * Longest recording that fits; below 1 nothing can be recorded. Without a
     * carrier ([capacityBytes] 0) the plain limit applies, and the capacity
     * bar checks the result once a picture is chosen.
     */
    fun maxSeconds(capacityBytes: Int, hasPassword: Boolean): Int {
        if (capacityBytes <= 0) return MAX_SECONDS
        val free = capacityBytes - overheadBytes(hasPassword)
        val seconds = Math.floorDiv(free - HEADER_RESERVE, BYTES_PER_SECOND)
        return min(MAX_SECONDS, seconds).coerceAtLeast(0)
    }

    /**
     * Longest recording that stays under the detectability threshold. Only
     * meaningful with a password (otherwise the picture carries a readable
     * marker anyway), so the tag is always counted.
     */
    fun quietSeconds(capacityBytes: Int): Int {
        val budget = capacityBytes * DETECTABLE_RATIO - TAG_BYTES - ENVELOPE_OVERHEAD - HEADER_RESERVE
        return floor(budget / BYTES_PER_SECOND).toInt().coerceIn(0, MAX_SECONDS)
    }

    /** `M:SS`, e.g. `0:05`, `4:17`, `15:00`. */
    fun formatDuration(seconds: Int): String {
        val s = seconds.coerceAtLeast(0)
        // Locale.ROOT: Latin digits everywhere, as on the iOS side.
        return String.format(Locale.ROOT, "%d:%02d", s / 60, s % 60)
    }
}
