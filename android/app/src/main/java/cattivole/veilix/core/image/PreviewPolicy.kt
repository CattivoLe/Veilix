package cattivole.veilix.core.image

import cattivole.veilix.core.format.ImageSourceFormat

/**
 * Which extracted files get an image preview. The bytes come out of someone
 * else's image, so only the signature counts (never the file name), and a
 * header promising a huge picture is refused before any pixels are decoded.
 */
object PreviewPolicy {

    /** Larger pictures aren't decoded at all, even scaled down. */
    const val MAX_PIXELS = 40_000_000L

    /** Long edge of the in-app preview. */
    const val PREVIEW_MAX_EDGE = 2048

    fun isPreviewableFormat(data: ByteArray): Boolean = when (ImageSourceFormat.sniff(data)) {
        ImageSourceFormat.JPEG, ImageSourceFormat.PNG,
        ImageSourceFormat.HEIF, ImageSourceFormat.LOSSY_WEBP -> true
        else -> isLosslessOrExtendedWebp(data)
    }

    /** Dimensions read from the header; unreadable (zero or negative) ones are refused. */
    fun allowsDimensions(width: Int, height: Int): Boolean =
        width > 0 && height > 0 && width.toLong() * height <= MAX_PIXELS

    /**
     * [ImageSourceFormat] only singles out lossy WebP, since that's the kind
     * that can't carry data. For previews, lossless (`VP8L`) and extended
     * (`VP8X`, with alpha or animation) WebP count as well.
     */
    private fun isLosslessOrExtendedWebp(data: ByteArray): Boolean {
        fun ascii(text: String, at: Int): Boolean {
            val bytes = text.toByteArray(Charsets.US_ASCII)
            return at + bytes.size <= data.size && bytes.indices.all { data[at + it] == bytes[it] }
        }
        return ascii("RIFF", 0) && ascii("WEBP", 8) && (ascii("VP8L", 12) || ascii("VP8X", 12))
    }
}
