package cattivole.veilix.core.image

/**
 * How a photo picked for attaching is recompressed: the long edge it is
 * scaled down to and the JPEG quality in percent. Mirrors iOS
 * `PhotoCompressionSettings`.
 */
data class PhotoCompressionSettings(val maxEdge: Int, val quality: Int) {

    companion object {
        /** Long-edge presets, smallest first. */
        val PRESETS: List<Int> = listOf(640, 1024, 1600, 2048)

        const val MIN_QUALITY = 30
        const val MAX_QUALITY = 95
        const val QUALITY_STEP = 5

        val DEFAULT = PhotoCompressionSettings(maxEdge = 1024, quality = 70)
        val MINIMUM = PhotoCompressionSettings(maxEdge = PRESETS.first(), quality = MIN_QUALITY)

        /** Stored values that aren't a preset or a step of the scale fall back to the default. */
        fun fromStored(maxEdge: Int, quality: Int) = PhotoCompressionSettings(
            maxEdge = if (maxEdge in PRESETS) maxEdge else DEFAULT.maxEdge,
            quality = if (isValidQuality(quality)) quality else DEFAULT.quality
        )

        fun isValidQuality(quality: Int): Boolean =
            quality in MIN_QUALITY..MAX_QUALITY && (quality - MIN_QUALITY) % QUALITY_STEP == 0

        /** Nearest step of the quality scale, for a slider that reports any value. */
        fun snapQuality(value: Float): Int {
            val steps = Math.round((value - MIN_QUALITY) / QUALITY_STEP)
            return (MIN_QUALITY + steps * QUALITY_STEP).coerceIn(MIN_QUALITY, MAX_QUALITY)
        }
    }
}

/**
 * "Fit" on the photo compression screen: picks the largest settings whose
 * result still fits the carrier. Pure, so it runs on the JVM in tests with a
 * fake [encode]; the app passes a real JPEG encoder.
 */
object PhotoFitSearch {

    /** Name every photo attachment gets; nothing from the gallery travels with it. */
    const val FILE_NAME = "photo.jpg"

    /** File envelope without data: kind byte, name length, then [FILE_NAME]. */
    const val ENVELOPE_OVERHEAD = 1 + 1 + 9

    /** AEAD tag added when the payload is encrypted. */
    const val TAG_BYTES = 16

    /** Fill level past which `CapacityIndicator` warns that the payload is easier to detect. */
    const val DETECTABLE_RATIO = 0.11

    /** Binary-search probes per preset. Enough for the whole 30–95 % scale. */
    const val MAX_ITERATIONS = 4

    /** Payload bytes besides the JPEG itself (compression is off for photos). */
    fun overheadBytes(hasPassword: Boolean): Int =
        ENVELOPE_OVERHEAD + if (hasPassword) TAG_BYTES else 0

    /** What a JPEG of [jpegBytes] takes in the carrier, counted like `CapacityIndicator`. */
    fun usedBytes(jpegBytes: Int, hasPassword: Boolean): Int = jpegBytes + overheadBytes(hasPassword)

    /** Largest JPEG that still fits. */
    fun freeBytes(capacityBytes: Int, hasPassword: Boolean): Int =
        capacityBytes - overheadBytes(hasPassword)

    /** Largest JPEG that keeps the fill level under the detectability warning. */
    fun detectableBytes(capacityBytes: Int, hasPassword: Boolean): Int =
        (capacityBytes * DETECTABLE_RATIO).toInt() - overheadBytes(hasPassword)

    /**
     * Settings to switch to, or null when even [PhotoCompressionSettings.MINIMUM]
     * doesn't fit. Presets are tried from [current] down; for each, the
     * highest quality up to the current one whose size is within the target.
     * [encode] returns the JPEG size in bytes and is assumed to grow with
     * both edge and quality.
     */
    fun fit(
        current: PhotoCompressionSettings,
        capacityBytes: Int,
        hasPassword: Boolean,
        encode: (maxEdge: Int, quality: Int) -> Int
    ): PhotoCompressionSettings? {
        val cache = HashMap<Pair<Int, Int>, Int>()
        fun size(edge: Int, quality: Int) = cache.getOrPut(edge to quality) { encode(edge, quality) }

        val free = freeBytes(capacityBytes, hasPassword)
        val minimum = PhotoCompressionSettings.MINIMUM
        val smallest = size(minimum.maxEdge, minimum.quality)
        if (smallest > free) return null

        val detectable = detectableBytes(capacityBytes, hasPassword)
        val target = if (hasPassword && smallest <= detectable) detectable else free

        val maxQuality = current.quality.coerceIn(minimum.quality, PhotoCompressionSettings.MAX_QUALITY)
        val qualities = (minimum.quality..maxQuality step PhotoCompressionSettings.QUALITY_STEP).toList()
        val presets = PhotoCompressionSettings.PRESETS.filter { it <= current.maxEdge }.sortedDescending()
            .ifEmpty { listOf(minimum.maxEdge) }

        for (edge in presets) {
            // lo: highest index known to fit (-1: none yet), hi: lowest known not to.
            var lo = -1
            var hi = qualities.size
            var iterations = 0
            while (hi - lo > 1 && iterations < MAX_ITERATIONS) {
                val mid = (lo + hi) / 2
                if (size(edge, qualities[mid]) <= target) lo = mid else hi = mid
                iterations++
            }
            if (lo >= 0) return PhotoCompressionSettings(edge, qualities[lo])
        }
        // Unreachable for a monotonic encoder: the minimum was checked above.
        return if (smallest <= target) minimum else null
    }
}
