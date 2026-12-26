package cattivole.veilix.core.photo

/**
 * Photo formats whose metadata can be cut out of the file without touching
 * the compressed picture. Anything else has to be saved anew.
 */
enum class PhotoFormat(val extension: String, val mimeType: String, internal val container: PhotoContainer) {
    JPEG("jpg", "image/jpeg", JpegContainer),
    PNG("png", "image/png", PngContainer),
    WEBP("webp", "image/webp", WebpContainer),
    GIF("gif", "image/gif", GifContainer),
    HEIC("heic", "image/heic", HeifContainer),
    AVIF("avif", "image/avif", HeifContainer);

    companion object {
        /** By signature: names and MIME types from other apps can't be trusted. */
        fun sniff(data: ByteArray): PhotoFormat? = when {
            data.startsWith(PngContainer.SIGNATURE) -> PNG
            data.startsWith(byteArrayOf(0xFF.toByte(), 0xD8.toByte(), 0xFF.toByte())) -> JPEG
            data.hasAscii("GIF87a", 0) || data.hasAscii("GIF89a", 0) -> GIF
            data.hasAscii("RIFF", 0) && data.hasAscii("WEBP", 8) -> WEBP
            data.hasAscii("ftyp", 4) -> HeifContainer.formatOf(data)
            else -> null
        }
    }
}

/**
 * One file format, taken apart by an allow list: what isn't known to be part
 * of the picture counts as metadata, including parts invented after this was
 * written. Input is untrusted, so broken structure gives false or null, never
 * a guess.
 */
internal interface PhotoContainer {
    /** Reports everything in the file besides the picture. False if the structure is broken. */
    fun read(data: ByteArray, out: FindingsCollector): Boolean

    /**
     * The same compressed picture with its colour profile and orientation and
     * nothing else, or null if the file can't be repacked.
     */
    fun strip(data: ByteArray): ByteArray?
}

// ─── Bytes ─────────────────────────────────────────────────────────────

internal fun ByteArray.startsWith(prefix: ByteArray, at: Int = 0): Boolean =
    at >= 0 && at + prefix.size <= size && prefix.indices.all { this[at + it] == prefix[it] }

internal fun ByteArray.hasAscii(text: String, at: Int): Boolean =
    startsWith(text.toByteArray(Charsets.ISO_8859_1), at)

internal fun ByteArray.u8(at: Int): Int = this[at].toInt() and 0xFF

internal fun ByteArray.u16be(at: Int): Int = (u8(at) shl 8) or u8(at + 1)

internal fun ByteArray.u16le(at: Int): Int = u8(at) or (u8(at + 1) shl 8)

internal fun ByteArray.u32be(at: Int): Long = (u16be(at).toLong() shl 16) or u16be(at + 2).toLong()

internal fun ByteArray.u32le(at: Int): Long = u16le(at).toLong() or (u16le(at + 2).toLong() shl 16)

internal fun ByteArray.indexOfAscii(text: String, from: Int = 0): Int {
    val needle = text.toByteArray(Charsets.ISO_8859_1)
    for (i in from..size - needle.size) if (startsWith(needle, i)) return i
    return -1
}
