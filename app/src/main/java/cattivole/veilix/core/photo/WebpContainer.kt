package cattivole.veilix.core.photo

import java.io.ByteArrayOutputStream

/** WebP: a RIFF file, chunks of a name, a little-endian size and padded contents. */
internal object WebpContainer : PhotoContainer {

    private class Chunk(val name: String, val body: Int, val end: Int)

    private class Parsed(val chunks: List<Chunk>, val end: Int, val hasOddPadding: Boolean)

    private const val FLAG_ICC = 0x20
    private const val FLAG_EXIF = 0x08
    private const val FLAGS_KEPT = 0x12 // alpha, animation

    private val PICTURE = setOf("VP8 ", "VP8L", "ALPH", "ANIM")
    private val FRAME_PARTS = setOf("VP8 ", "VP8L", "ALPH")
    private const val FRAME_HEADER = 16

    override fun read(data: ByteArray, out: FindingsCollector): Boolean {
        val file = parse(data) ?: return false
        if (file.hasOddPadding) out.residue()
        for (chunk in file.chunks) {
            when (chunk.name) {
                in PICTURE, "VP8X" -> Unit
                "ANMF" -> {
                    val parts = frameParts(data, chunk) ?: return false
                    if (parts.any { it.name !in FRAME_PARTS }) out.unlisted()
                }
                "ICCP" -> {
                    val body = data.copyOfRange(chunk.body, chunk.end)
                    if (IccProfile.sanitized(body)?.size != body.size) out.residue()
                }
                "EXIF" -> out.exif(data, exifStart(data, chunk), chunk.end)
                "XMP " -> out.xmp(data, chunk.body, chunk.end)
                else -> out.unlisted()
            }
        }
        if (file.end < data.size) out.unlisted()
        return true
    }

    override fun strip(data: ByteArray): ByteArray? {
        val file = parse(data) ?: return null
        val header = file.chunks.firstOrNull { it.name == "VP8X" }
        val profile = file.chunks.firstOrNull { it.name == "ICCP" }
            ?.let { IccProfile.sanitized(data.copyOfRange(it.body, it.end)) }
        val orientation = file.chunks.firstOrNull { it.name == "EXIF" }
            ?.let { ExifReader.orientation(data, exifStart(data, it), it.end) } ?: 1

        val body = ByteArrayOutputStream(file.end)
        // Only the extended layout has room for a profile and an orientation.
        if (header != null) {
            if (header.end - header.body < 10) return null
            val fields = data.copyOfRange(header.body, header.body + 10)
            var flags = fields[0].toInt() and FLAGS_KEPT
            if (profile != null) flags = flags or FLAG_ICC
            if (orientation != 1) flags = flags or FLAG_EXIF
            fields[0] = flags.toByte()
            fields.fill(0, 1, 4)
            writeChunk(body, "VP8X", fields)
            if (profile != null) writeChunk(body, "ICCP", profile)
        }
        for (chunk in file.chunks) {
            when (chunk.name) {
                in PICTURE -> writeChunk(body, chunk.name, data.copyOfRange(chunk.body, chunk.end))
                "ANMF" -> {
                    val frame = ByteArrayOutputStream()
                    frame.write(data, chunk.body, FRAME_HEADER)
                    (frameParts(data, chunk) ?: return null)
                        .filter { it.name in FRAME_PARTS }
                        .forEach { writeChunk(frame, it.name, data.copyOfRange(it.body, it.end)) }
                    writeChunk(body, "ANMF", frame.toByteArray())
                }
            }
        }
        if (header != null && orientation != 1) writeChunk(body, "EXIF", OrientationExif.block(orientation))

        val out = ByteArrayOutputStream(body.size() + 12)
        out.write("RIFF".toByteArray(Charsets.ISO_8859_1), 0, 4)
        writeSize(out, body.size() + 4)
        out.write("WEBP".toByteArray(Charsets.ISO_8859_1), 0, 4)
        body.writeTo(out)
        return out.toByteArray()
    }

    /** A still WebP compressed with loss, whichever layout it's in. */
    fun isLossyPicture(data: ByteArray): Boolean =
        data.hasAscii("RIFF", 0) && data.hasAscii("WEBP", 8) &&
            parse(data)?.chunks?.any { it.name == "VP8 " } == true

    /** Some writers put the JPEG-style "Exif" prefix here too. */
    private fun exifStart(data: ByteArray, chunk: Chunk) =
        if (chunk.end - chunk.body > 6 && data.hasAscii("Exif\u0000\u0000", chunk.body)) chunk.body + 6 else chunk.body

    private fun frameParts(data: ByteArray, frame: Chunk): List<Chunk>? {
        if (frame.end - frame.body < FRAME_HEADER) return null
        return chunks(data, frame.body + FRAME_HEADER, frame.end)?.first
    }

    private fun parse(data: ByteArray): Parsed? {
        if (data.size < 20) return null
        val declared = data.u32le(4) + 8
        // Files cut short or padded by an odd byte still open everywhere.
        val end = minOf(declared, data.size.toLong()).toInt()
        val (chunks, hasOddPadding) = chunks(data, 12, end) ?: return null
        if (chunks.none { it.name == "VP8 " || it.name == "VP8L" || it.name == "ANMF" }) return null
        return Parsed(chunks, end, hasOddPadding)
    }

    private fun chunks(data: ByteArray, start: Int, end: Int): Pair<List<Chunk>, Boolean>? {
        val chunks = ArrayList<Chunk>()
        var hasOddPadding = false
        var at = start
        while (at + 8 <= end) {
            val size = data.u32le(at + 4)
            if (size > end - at - 8) return null
            val body = at + 8
            val bodyEnd = body + size.toInt()
            chunks += Chunk(String(data, at, 4, Charsets.ISO_8859_1), body, bodyEnd)
            at = bodyEnd
            if (size % 2 == 1L && at < end) {
                if (data[at].toInt() != 0) hasOddPadding = true
                at++
            }
        }
        return chunks to (hasOddPadding || at != end)
    }

    private fun writeChunk(out: ByteArrayOutputStream, name: String, body: ByteArray) {
        out.write(name.toByteArray(Charsets.ISO_8859_1), 0, 4)
        writeSize(out, body.size)
        out.write(body, 0, body.size)
        if (body.size % 2 == 1) out.write(0)
    }

    private fun writeSize(out: ByteArrayOutputStream, size: Int) {
        for (shift in 0..24 step 8) out.write(size ushr shift)
    }
}
