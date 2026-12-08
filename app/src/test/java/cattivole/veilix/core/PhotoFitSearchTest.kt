package cattivole.veilix.core

import cattivole.veilix.core.image.PhotoCompressionSettings
import cattivole.veilix.core.image.PhotoFitSearch
import org.junit.Assert.*
import org.junit.Test

/** "Fit" on the photo compression screen, with a fake encoder instead of a real JPEG. */
class PhotoFitSearchTest {

    /** Grows with both edge and quality, roughly like a real JPEG. */
    private class FakeEncoder(private val bytesPerPixelAtFull: Double = 0.5) {
        val calls = mutableListOf<Pair<Int, Int>>()
        fun encode(edge: Int, quality: Int): Int {
            calls += edge to quality
            val pixels = edge.toDouble() * edge * 2 / 3
            return (pixels * bytesPerPixelAtFull * (0.2 + quality / 100.0)).toInt()
        }
    }

    private val default = PhotoCompressionSettings.DEFAULT
    private val minimum = PhotoCompressionSettings.MINIMUM

    private fun fit(
        capacity: Int,
        hasPassword: Boolean = true,
        current: PhotoCompressionSettings = default,
        encoder: FakeEncoder = FakeEncoder()
    ) = PhotoFitSearch.fit(current, capacity, hasPassword, encoder::encode)

    @Test fun result_never_exceeds_the_free_space() {
        val encoder = FakeEncoder()
        for (capacity in listOf(60_000, 100_000, 200_000, 400_000, 800_000, 1_500_000)) {
            for (hasPassword in listOf(true, false)) {
                for (current in listOf(default, PhotoCompressionSettings(2048, 95), PhotoCompressionSettings(1600, 45))) {
                    val got = fit(capacity, hasPassword, current, encoder) ?: continue
                    val size = encoder.encode(got.maxEdge, got.quality)
                    assertTrue(
                        "$capacity $hasPassword $current -> $got",
                        PhotoFitSearch.usedBytes(size, hasPassword) <= capacity
                    )
                    assertTrue(got.maxEdge <= current.maxEdge)
                    assertTrue(got.quality <= current.quality)
                    assertTrue(PhotoCompressionSettings.isValidQuality(got.quality))
                }
            }
        }
    }

    @Test fun takes_highest_quality_on_first_preset_that_fits() {
        val encoder = FakeEncoder()
        val capacity = 300_000
        val got = fit(capacity, hasPassword = false, current = PhotoCompressionSettings(2048, 95), encoder = encoder)!!
        val free = PhotoFitSearch.freeBytes(capacity, hasPassword = false)

        // Exhaustive answer: largest preset with any fitting quality, then the best quality there.
        val expectedEdge = PhotoCompressionSettings.PRESETS.sortedDescending()
            .first { encoder.encode(it, 30) <= free }
        val expectedQuality = (30..95 step 5).last { encoder.encode(expectedEdge, it) <= free }
        assertEquals(PhotoCompressionSettings(expectedEdge, expectedQuality), got)
    }

    @Test fun large_target_keeps_current_settings() {
        assertEquals(default, fit(capacity = 50_000_000, hasPassword = false))
        assertEquals(default, fit(capacity = 50_000_000, hasPassword = true))
    }

    @Test fun unreachable_target_gives_null() {
        val encoder = FakeEncoder()
        val smallest = encoder.encode(minimum.maxEdge, minimum.quality)
        val capacity = smallest + PhotoFitSearch.overheadBytes(hasPassword = true) - 1
        assertNull(fit(capacity, hasPassword = true, encoder = encoder))
        assertNull(fit(capacity = 0, hasPassword = false))
    }

    @Test fun exactly_minimum_fits() {
        val encoder = FakeEncoder()
        val smallest = encoder.encode(minimum.maxEdge, minimum.quality)
        val capacity = smallest + PhotoFitSearch.overheadBytes(hasPassword = false)
        assertEquals(minimum, fit(capacity, hasPassword = false, encoder = encoder))
    }

    @Test fun at_most_four_probes_per_preset() {
        val encoder = FakeEncoder()
        fit(capacity = 120_000, hasPassword = false, current = PhotoCompressionSettings(2048, 95), encoder = encoder)
        // The first call is the check of the minimum settings, which the spec makes separately.
        val search = encoder.calls.drop(1)
        for ((edge, calls) in search.groupBy { it.first }) {
            assertTrue("$edge: ${calls.size}", calls.distinct().size <= PhotoFitSearch.MAX_ITERATIONS)
        }
        assertEquals(minimum.maxEdge to minimum.quality, encoder.calls.first())
    }

    @Test fun detectability_threshold_is_used_when_reachable() {
        val encoder = FakeEncoder()
        val capacity = 2_000_000
        val got = fit(capacity, hasPassword = true, current = PhotoCompressionSettings(2048, 95), encoder = encoder)!!
        val used = PhotoFitSearch.usedBytes(encoder.encode(got.maxEdge, got.quality), hasPassword = true)
        assertTrue("$used of $capacity", used <= capacity * PhotoFitSearch.DETECTABLE_RATIO)

        // Without a password nothing is hidden from a reader, so all free space is used.
        val open = fit(capacity, hasPassword = false, current = PhotoCompressionSettings(2048, 95), encoder = encoder)!!
        val openUsed = PhotoFitSearch.usedBytes(encoder.encode(open.maxEdge, open.quality), hasPassword = false)
        assertTrue(openUsed > capacity * PhotoFitSearch.DETECTABLE_RATIO)
    }

    @Test fun falls_back_to_free_space_when_threshold_is_unreachable() {
        val encoder = FakeEncoder()
        val smallest = encoder.encode(minimum.maxEdge, minimum.quality)
        // The minimum fits the free space but is above 11 % of it.
        val capacity = smallest * 3
        val got = fit(capacity, hasPassword = true, encoder = encoder)!!
        val used = PhotoFitSearch.usedBytes(encoder.encode(got.maxEdge, got.quality), hasPassword = true)
        assertTrue(used <= capacity)
        assertTrue(used > capacity * PhotoFitSearch.DETECTABLE_RATIO)
    }

    @Test fun stored_settings_are_sanitized() {
        assertEquals(PhotoCompressionSettings(2048, 85), PhotoCompressionSettings.fromStored(2048, 85))
        assertEquals(default, PhotoCompressionSettings.fromStored(999, 71))
        assertEquals(default, PhotoCompressionSettings.fromStored(0, 100))
        assertEquals(default.quality, PhotoCompressionSettings.fromStored(640, 25).quality)
        assertEquals(70, PhotoCompressionSettings.snapQuality(71.4f))
        assertEquals(95, PhotoCompressionSettings.snapQuality(120f))
        assertEquals(30, PhotoCompressionSettings.snapQuality(0f))
    }
}
