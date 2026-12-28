package cattivole.veilix.core.photo

import java.io.ByteArrayOutputStream

/**
 * Photos with known metadata. The files in `resources/photos` are synthetic:
 * four coloured quarters in Display P3, orientation 6, a location, a date, a
 * camera, an author, a caption and a thumbnail. Written by Apple's ImageIO
 * (WebP: libwebp), so the containers aren't our own idea of the format.
 */
internal object TestPhotos {

    val FILES = listOf("photo.jpg", "photo.png", "photo.heic", "tiled.heic", "photo.avif", "photo.webp")

    fun file(name: String): ByteArray =
        javaClass.classLoader!!.getResourceAsStream("photos/$name")?.use { it.readBytes() }
            ?: error("fixture missing: photos/$name")

    fun ascii(text: String): ByteArray = text.toByteArray(Charsets.ISO_8859_1)

    // ─── JPEG ─────────────────────────────────────────────────────────

    fun segment(marker: Int, body: ByteArray): ByteArray {
        val length = body.size + 2
        return byteArrayOf(0xFF.toByte(), marker.toByte(), (length shr 8).toByte(), length.toByte()) + body
    }

    /** Puts [extra] right after the start marker. */
    fun jpegWith(vararg extra: ByteArray, base: ByteArray = cleanJpeg()): ByteArray =
        base.copyOf(2) + extra.fold(ByteArray(0)) { all, part -> all + part } + base.copyOfRange(2, base.size)

    fun cleanJpeg(): ByteArray = PhotoMetadata.strip(file("photo.jpg"))!!

    /** Everything that decides what the picture looks like: tables, frame headers, scans. */
    fun jpegPicture(jpeg: ByteArray): ByteArray {
        val out = ByteArrayOutputStream()
        var at = 2
        while (jpeg.u8(at + 1) != 0xD9) {
            val marker = jpeg.u8(at + 1)
            var end = at + 2 + jpeg.u16be(at + 2)
            if (marker == 0xDA) {
                while (!(jpeg.u8(end) == 0xFF && jpeg.u8(end + 1) != 0 && jpeg.u8(end + 1) !in 0xD0..0xD7)) end++
            }
            if (marker < 0xE0) out.write(jpeg, at, end - at)
            at = end
        }
        return out.toByteArray()
    }

    // ─── EXIF ─────────────────────────────────────────────────────────

    class Tag(val id: Int, val type: Int, val count: Int, val value: ByteArray)

    fun text(id: Int, value: String) = Tag(id, 2, value.length + 1, ascii(value) + 0)
    fun short(id: Int, value: Int) = Tag(id, 3, 1, le16(value))
    fun rationals(id: Int, vararg values: Pair<Int, Int>) =
        Tag(id, 5, values.size, values.fold(ByteArray(0)) { all, (n, d) -> all + le32(n) + le32(d) })

    /** A little-endian TIFF block with a main and a GPS directory. */
    fun exif(main: List<Tag>, gps: List<Tag> = emptyList()): ByteArray {
        val all = if (gps.isEmpty()) main else main + Tag(0x8825, 4, 1, ByteArray(4))
        fun size(tags: List<Tag>) = 6 + tags.size * 12 + tags.sumOf { if (it.value.size > 4) it.value.size else 0 }
        val gpsAt = 8 + size(all)
        fun directory(tags: List<Tag>, at: Int): ByteArray {
            var entries = le16(tags.size)
            var values = ByteArray(0)
            for (tag in tags) {
                val value = if (tag.id == 0x8825) le32(gpsAt) else tag.value
                entries += le16(tag.id) + le16(tag.type) + le32(tag.count)
                if (value.size > 4) {
                    entries += le32(at + 6 + tags.size * 12 + values.size)
                    values += value
                } else {
                    entries += value.copyOf(4)
                }
            }
            return entries + le32(0) + values
        }
        return ascii("II*\u0000") + le32(8) + directory(all, 8) + if (gps.isEmpty()) ByteArray(0) else directory(gps, gpsAt)
    }

    private fun le16(v: Int) = byteArrayOf(v.toByte(), (v shr 8).toByte())
    private fun le32(v: Int) = le16(v) + le16(v ushr 16)

    // ─── PNG ──────────────────────────────────────────────────────────

    fun chunk(name: String, body: ByteArray): ByteArray {
        val named = ascii(name) + body
        val crc = java.util.zip.CRC32().apply { update(named) }.value
        fun be32(v: Long) = ByteArray(4) { (v ushr (24 - it * 8)).toByte() }
        return be32(body.size.toLong()) + named + be32(crc)
    }

    /** Puts [extra] right after the header chunk. */
    fun pngWith(base: ByteArray, vararg extra: ByteArray): ByteArray =
        base.copyOf(33) + extra.fold(ByteArray(0)) { all, part -> all + part } + base.copyOfRange(33, base.size)

    // ─── GIF ──────────────────────────────────────────────────────────

    /** Two 1×1 frames that loop, with a comment between them. */
    fun gif(withComment: Boolean): ByteArray {
        val frame = byteArrayOf(0x21, 0xF9.toByte(), 4, 0, 10, 0, 0, 0) +
            byteArrayOf(0x2C, 0, 0, 0, 0, 1, 0, 1, 0, 0) + byteArrayOf(2, 2, 0x44, 1, 0)
        return ascii("GIF89a") + byteArrayOf(1, 0, 1, 0, 0x80.toByte(), 0, 0) + byteArrayOf(0, 0, 0, -1, -1, -1) +
            byteArrayOf(0x21, 0xFF.toByte(), 11) + ascii("NETSCAPE2.0") + byteArrayOf(3, 1, 0, 0, 0) +
            frame +
            (if (withComment) byteArrayOf(0x21, 0xFE.toByte(), 5) + ascii("hello") + 0 else ByteArray(0)) +
            frame + 0x3B
    }
}
