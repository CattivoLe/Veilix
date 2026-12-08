package cattivole.veilix.core

import cattivole.veilix.core.audio.VoiceNoteBudget
import org.junit.Assert.*
import org.junit.Test

/** Same table of expectations as iOS `VoiceNoteBudgetTests`. */
class VoiceNoteBudgetTest {

    @Test fun max_seconds() {
        // 2048×1536 carrier.
        assertEquals(257, VoiceNoteBudget.maxSeconds(1_060_000, hasPassword = true))
        assertEquals(257, VoiceNoteBudget.maxSeconds(1_060_000, hasPassword = false))
        // 1024×768 carrier.
        assertEquals(63, VoiceNoteBudget.maxSeconds(265_000, hasPassword = true))
        assertEquals(63, VoiceNoteBudget.maxSeconds(265_000, hasPassword = false))
        // No carrier yet: the plain limit.
        assertEquals(900, VoiceNoteBudget.maxSeconds(0, hasPassword = true))
        assertEquals(900, VoiceNoteBudget.maxSeconds(0, hasPassword = false))
        // Nothing fits.
        assertEquals(0, VoiceNoteBudget.maxSeconds(100, hasPassword = true))
        assertEquals(0, VoiceNoteBudget.maxSeconds(100, hasPassword = false))
        // Large carrier: capped at 15 minutes.
        assertEquals(900, VoiceNoteBudget.maxSeconds(20_000_000, hasPassword = true))
        assertEquals(900, VoiceNoteBudget.maxSeconds(20_000_000, hasPassword = false))
    }

    @Test fun max_seconds_edges() {
        // Exactly one second: overhead + reserve + one second of audio.
        val oneSecond = 16 + 11 + VoiceNoteBudget.HEADER_RESERVE + VoiceNoteBudget.BYTES_PER_SECOND
        assertEquals(1, VoiceNoteBudget.maxSeconds(oneSecond, hasPassword = true))
        assertEquals(0, VoiceNoteBudget.maxSeconds(oneSecond - 1, hasPassword = true))
        // Without a password the tag isn't there, so 16 bytes fewer suffice.
        assertEquals(1, VoiceNoteBudget.maxSeconds(oneSecond - 16, hasPassword = false))
    }

    @Test fun quiet_seconds() {
        assertEquals(27, VoiceNoteBudget.quietSeconds(1_060_000))
        assertEquals(6, VoiceNoteBudget.quietSeconds(265_000))
        assertEquals(0, VoiceNoteBudget.quietSeconds(0))
        assertEquals(0, VoiceNoteBudget.quietSeconds(100))
        assertEquals(535, VoiceNoteBudget.quietSeconds(20_000_000))
    }

    @Test fun the_estimate_meets_the_limits() {
        val capacity = 1_060_000
        val max = VoiceNoteBudget.maxSeconds(capacity, hasPassword = true)
        assertTrue(VoiceNoteBudget.estimatedUsedBytes(max.toDouble(), true) <= capacity)
        assertTrue(VoiceNoteBudget.estimatedUsedBytes(max + 1.0, true) > capacity)
        val quiet = VoiceNoteBudget.quietSeconds(capacity)
        assertTrue(VoiceNoteBudget.estimatedUsedBytes(quiet.toDouble(), true) <= capacity * 0.11)
        assertTrue(VoiceNoteBudget.estimatedUsedBytes(quiet + 1.0, true) > capacity * 0.11)
    }

    @Test fun used_bytes_match_the_envelope() {
        assertEquals(1000 + 11 + 16, VoiceNoteBudget.usedBytes(1000, hasPassword = true))
        assertEquals(1000 + 11, VoiceNoteBudget.usedBytes(1000, hasPassword = false))
    }

    @Test fun formatting() {
        assertEquals("0:00", VoiceNoteBudget.formatDuration(0))
        assertEquals("0:05", VoiceNoteBudget.formatDuration(5))
        assertEquals("1:03", VoiceNoteBudget.formatDuration(63))
        assertEquals("4:05", VoiceNoteBudget.formatDuration(245))
        assertEquals("4:17", VoiceNoteBudget.formatDuration(257))
        assertEquals("15:00", VoiceNoteBudget.formatDuration(900))
        assertEquals("0:00", VoiceNoteBudget.formatDuration(-3))
    }
}
