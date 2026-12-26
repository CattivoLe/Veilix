package cattivole.veilix.core.photo

import java.io.ByteArrayOutputStream

/**
 * JPEG: a list of marker segments with the compressed scans among them. The
 * file ends at the first end-of-image marker; phones put second pictures and
 * motion photo videos after it.
 */
internal object JpegContainer : PhotoContainer {

    /** [start, end) covers the marker, its fields and, for a scan, the compressed data. */
    private class Segment(val marker: Int, val start: Int, val body: Int, val end: Int)

    private class Parsed(val segments: List<Segment>, val end: Int, val hasGaps: Boolean)

    private const val SOI = 0xD8
    private const val EOI = 0xD9
    private const val SOS = 0xDA
    private const val APP0 = 0xE0
    private const val APP1 = 0xE1
    private const val APP2 = 0xE2
    private const val APP13 = 0xED
    private const val APP14 = 0xEE
    private const val COMMENT = 0xFE

    private const val EXIF = "Exif\u0000\u0000"
    private const val XMP = "http://ns.adobe.com/xap/1.0/\u0000"
    private const val EXTENDED_XMP = "http://ns.adobe.com/xmp/extension/\u0000"
    private const val ICC = "ICC_PROFILE\u0000"
    private const val PHOTOSHOP = "Photoshop 3.0\u0000"
    private const val ISO_GAIN_MAP = "urn:iso:std:iso:ts:21496:-1"

    private const val ICC_CHUNK = 65519
    private const val JFIF_SIZE = 14
    private const val ADOBE_SIZE = 12

    /** Tables, frame headers, scans, restart interval, number of lines. */
    private fun isPicture(marker: Int) =
        marker in 0xC0..0xCF || marker == SOS || marker in 0xDB..0xDF

    override fun read(data: ByteArray, out: FindingsCollector): Boolean {
        val file = parse(data) ?: return false
        val icc = iccSegments(data, file)
        if (file.hasGaps) out.residue()
        for (segment in file.segments) {
            val body = segment.body
            val end = segment.end
            when {
                isPicture(segment.marker) || segment in icc -> Unit
                segment.isJfif(data) ->
                    if (end - body > JFIF_SIZE) out.unlisted()
                    else if (!data.copyOfRange(body, end).contentEquals(neutralJfif())) out.residue()
                segment.isAdobe(data) -> if (end - body > ADOBE_SIZE) out.residue()
                segment.marker == APP1 && data.hasAscii(EXIF, body) -> out.exif(data, body + EXIF.length, end)
                segment.marker == APP1 && data.hasAscii(XMP, body) -> out.xmp(data, body + XMP.length, end)
                segment.marker == APP1 && data.hasAscii(EXTENDED_XMP, body) -> out.xmp(data, body + EXTENDED_XMP.length, end)
                segment.marker == APP2 && data.hasAscii(ISO_GAIN_MAP, body) -> out.hdrLayer()
                // The index of the extra pictures after the end; those are reported below.
                segment.marker == APP2 && data.hasAscii("MPF\u0000", body) -> out.residue()
                segment.marker == APP13 && data.hasAscii(PHOTOSHOP, body) -> readPhotoshop(data, body + PHOTOSHOP.length, end, out)
                segment.marker == COMMENT -> out.caption()
                else -> out.unlisted()
            }
        }
        if (file.end < data.size) readTrailer(data, file.end, out)
        return true
    }

    private fun readTrailer(data: ByteArray, start: Int, out: FindingsCollector) {
        val isVideo = data.indexOfAscii("ftyp", start) >= 0
        val isHdr = data.indexOfAscii("hdrgm:", start) >= 0 || data.indexOfAscii("HDRGainMap", start) >= 0
        if (isVideo) out.video()
        if (isHdr) out.hdrLayer()
        when {
            isVideo || isHdr -> Unit
            (start until data.size).all { data[it].toInt() == 0 } -> out.residue()
            else -> out.unlisted()
        }
    }

    /** Photoshop resource blocks: "8BIM", id, padded name, size, padded data. IPTC is 0x0404. */
    private fun readPhotoshop(data: ByteArray, start: Int, end: Int, out: FindingsCollector) {
        out.residue()
        var at = start
        while (at + 12 <= end && data.hasAscii("8BIM", at)) {
            val id = data.u16be(at + 4)
            val name = data.u8(at + 6) + 1
            val sizeAt = at + 6 + name + (name and 1)
            if (sizeAt + 4 > end) break
            val size = data.u32be(sizeAt)
            val from = sizeAt + 4
            if (size > end - from) break
            if (id == 0x0404) out.iptc(data, from, from + size.toInt())
            at = from + size.toInt() + (size.toInt() and 1)
        }
    }

    override fun strip(data: ByteArray): ByteArray? {
        val file = parse(data) ?: return null
        val out = ByteArrayOutputStream(file.end)
        out.write(0xFF); out.write(SOI)

        // JFIF and Adobe segments tell the decoder how the colours are stored.
        if (file.segments.any { it.isJfif(data) }) writeSegment(out, APP0, neutralJfif())
        val orientation = file.segments
            .firstOrNull { it.marker == APP1 && data.hasAscii(EXIF, it.body) }
            ?.let { ExifReader.orientation(data, it.body + EXIF.length, it.end) } ?: 1
        if (orientation != 1) {
            writeSegment(out, APP1, EXIF.toByteArray(Charsets.ISO_8859_1) + OrientationExif.block(orientation))
        }
        iccProfile(data, file)?.let { profile ->
            val chunks = (profile.size + ICC_CHUNK - 1) / ICC_CHUNK
            for (i in 0 until chunks) {
                val part = profile.copyOfRange(i * ICC_CHUNK, minOf((i + 1) * ICC_CHUNK, profile.size))
                writeSegment(out, APP2, ICC.toByteArray(Charsets.ISO_8859_1) + byteArrayOf((i + 1).toByte(), chunks.toByte()) + part)
            }
        }
        file.segments.firstOrNull { it.isAdobe(data) }
            ?.let { writeSegment(out, APP14, data.copyOfRange(it.body, it.body + ADOBE_SIZE)) }

        for (segment in file.segments) {
            if (isPicture(segment.marker)) out.write(data, segment.start, segment.end - segment.start)
        }
        out.write(0xFF); out.write(EOI)
        return out.toByteArray()
    }

    private fun Segment.isJfif(data: ByteArray) =
        marker == APP0 && end - body >= JFIF_SIZE && data.hasAscii("JFIF\u0000", body)

    private fun Segment.isAdobe(data: ByteArray) =
        marker == APP14 && end - body >= ADOBE_SIZE && data.hasAscii("Adobe", body)

    /** Version 1.1, square pixels, no resolution, no thumbnail. */
    private fun neutralJfif() = "JFIF\u0000".toByteArray(Charsets.ISO_8859_1) + byteArrayOf(1, 1, 0, 0, 1, 0, 1, 0, 0)

    /** Segments that make up a valid colour profile exactly, or none. */
    private fun iccSegments(data: ByteArray, file: Parsed): Set<Segment> {
        val profile = iccProfile(data, file) ?: return emptySet()
        val segments = file.segments.filter { it.isIcc(data) }
        val total = segments.sumOf { it.end - it.body - ICC.length - 2 }
        return if (total == profile.size) segments.toSet() else emptySet()
    }

    private fun Segment.isIcc(data: ByteArray) =
        marker == APP2 && end - body > ICC.length + 2 && data.hasAscii(ICC, body)

    /** Profiles over 64 KB are split into numbered chunks. */
    private fun iccProfile(data: ByteArray, file: Parsed): ByteArray? {
        val chunks = file.segments.filter { it.isIcc(data) }.sortedBy { data.u8(it.body + ICC.length) }
        if (chunks.isEmpty()) return null
        val out = ByteArrayOutputStream()
        for ((i, chunk) in chunks.withIndex()) {
            if (data.u8(chunk.body + ICC.length) != i + 1) return null
            val from = chunk.body + ICC.length + 2
            out.write(data, from, chunk.end - from)
        }
        return IccProfile.sanitized(out.toByteArray())
    }

    private fun writeSegment(out: ByteArrayOutputStream, marker: Int, body: ByteArray) {
        val length = body.size + 2
        out.write(0xFF); out.write(marker)
        out.write(length shr 8); out.write(length and 0xFF)
        out.write(body, 0, body.size)
    }

    private fun parse(data: ByteArray): Parsed? {
        if (data.size < 4 || data.u8(0) != 0xFF || data.u8(1) != SOI) return null
        val segments = ArrayList<Segment>()
        var hasGaps = false
        var hasFrame = false
        var hasScan = false
        var at = 2
        while (true) {
            // Decoders skip stray bytes between segments, and fill bytes before a marker.
            val from = at
            while (at < data.size && data.u8(at) != 0xFF) at++
            while (at + 1 < data.size && data.u8(at + 1) == 0xFF) at++
            if (at != from) hasGaps = true
            if (at + 1 >= data.size) {
                // No end marker: a truncated file, still worth cleaning if there's a picture.
                return if (hasFrame && hasScan) Parsed(segments, data.size, true) else null
            }
            val start = at
            val marker = data.u8(at + 1)
            at += 2
            if (marker == EOI) return if (hasFrame && hasScan) Parsed(segments, at, hasGaps) else null
            if (marker == 0x00 || marker == 0x01 || marker == SOI || marker in 0xD0..0xD7) {
                hasGaps = true
                continue
            }
            if (at + 2 > data.size) return null
            val length = data.u16be(at)
            if (length < 2 || at + length > data.size) return null
            val body = at + 2
            at += length
            if (marker in 0xC0..0xCF && marker != 0xC4 && marker != 0xC8 && marker != 0xCC) hasFrame = true
            if (marker == SOS) {
                hasScan = true
                at = endOfScan(data, at)
            }
            segments += Segment(marker, start, body, at)
        }
    }

    /** Compressed data runs until a marker that isn't a restart or an escaped 0xFF. */
    private fun endOfScan(data: ByteArray, start: Int): Int {
        var at = start
        while (at + 1 < data.size) {
            if (data[at] != 0xFF.toByte()) {
                at++
                continue
            }
            val next = data.u8(at + 1)
            when {
                next == 0x00 || next in 0xD0..0xD7 -> at += 2
                next == 0xFF -> at++
                else -> return at
            }
        }
        return data.size
    }
}
