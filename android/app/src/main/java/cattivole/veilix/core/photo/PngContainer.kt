package cattivole.veilix.core.photo

import java.io.ByteArrayOutputStream
import java.util.zip.CRC32
import java.util.zip.DataFormatException
import java.util.zip.Deflater
import java.util.zip.Inflater

/**
 * PNG: a list of named chunks. Image data is copied as is, so the pixels, and
 * a message Veilix hid in them, survive cleaning.
 */
internal object PngContainer : PhotoContainer {

    val SIGNATURE = byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A)

    /** [start, end) covers length, name, contents and checksum. */
    private class Chunk(val name: String, val start: Int, val end: Int) {
        val body get() = start + 8
        val bodyEnd get() = end - 4
    }

    private class Parsed(val chunks: List<Chunk>, val end: Int)

    /** Pixels, palette, transparency, colour, pixel shape, animation frames. */
    private val PICTURE = setOf(
        "IHDR", "PLTE", "IDAT", "IEND", "tRNS", "gAMA", "cHRM", "sRGB", "cICP", "mDCV", "cLLI",
        "sBIT", "bKGD", "pHYs", "acTL", "fcTL", "fdAT"
    )
    private const val XMP_KEY = "XML:com.adobe.xmp"
    private const val RAW_PROFILE = "raw profile type "
    private const val PROFILE_NAME = "icc"
    private const val MAX_INFLATED = 8 * 1024 * 1024

    override fun read(data: ByteArray, out: FindingsCollector): Boolean {
        val file = parse(data) ?: return false
        for (chunk in file.chunks) {
            when (chunk.name) {
                in PICTURE -> Unit
                "iCCP" -> if (!profileChunk(data, chunk).contentEquals(data.copyOfRange(chunk.start, chunk.end))) out.residue()
                "eXIf" -> out.exif(data, chunk.body, chunk.bodyEnd)
                "tIME" -> out.timestamp(timeText(data, chunk))
                "tEXt", "zTXt", "iTXt" -> readText(data, chunk, out)
                else -> out.unlisted()
            }
        }
        if (file.end < data.size) out.unlisted()
        return true
    }

    override fun strip(data: ByteArray): ByteArray? {
        val file = parse(data) ?: return null
        val orientation = file.chunks.firstOrNull { it.name == "eXIf" }
            ?.let { ExifReader.orientation(data, it.body, it.bodyEnd) } ?: 1
        val out = ByteArrayOutputStream(file.end)
        out.write(SIGNATURE, 0, SIGNATURE.size)
        for (chunk in file.chunks) {
            when (chunk.name) {
                "iCCP" -> profileChunk(data, chunk)?.let { out.write(it, 0, it.size) }
                in PICTURE -> out.write(data, chunk.start, chunk.end - chunk.start)
            }
            if (chunk.name == "IHDR" && orientation != 1) {
                val exif = chunk("eXIf", OrientationExif.block(orientation))
                out.write(exif, 0, exif.size)
            }
        }
        return out.toByteArray()
    }

    private fun parse(data: ByteArray): Parsed? {
        if (!data.startsWith(SIGNATURE)) return null
        val chunks = ArrayList<Chunk>()
        var at = SIGNATURE.size
        while (at + 12 <= data.size) {
            val length = data.u32be(at)
            if (length > data.size - at - 12) return null
            val end = at + 12 + length.toInt()
            val name = String(data, at + 4, 4, Charsets.ISO_8859_1)
            if (chunks.isEmpty() && name != "IHDR") return null
            chunks += Chunk(name, at, end)
            at = end
            if (name == "IEND") return Parsed(chunks, end).takeIf { chunks.any { it.name == "IDAT" } }
        }
        return null
    }

    /** The colour profile under a neutral name, or null if it isn't valid. */
    private fun profileChunk(data: ByteArray, chunk: Chunk): ByteArray? {
        val nameEnd = indexOfZero(data, chunk.body, chunk.bodyEnd) ?: return null
        if (nameEnd + 2 > chunk.bodyEnd) return null
        val profile = inflate(data, nameEnd + 2, chunk.bodyEnd)?.let(IccProfile::sanitized) ?: return null
        return chunk("iCCP", PROFILE_NAME.toByteArray(Charsets.ISO_8859_1) + byteArrayOf(0, 0) + deflate(profile))
    }

    private fun readText(data: ByteArray, chunk: Chunk, out: FindingsCollector) {
        val keyEnd = indexOfZero(data, chunk.body, chunk.bodyEnd) ?: return out.unlisted()
        val key = String(data, chunk.body, keyEnd - chunk.body, Charsets.ISO_8859_1)
        val value: ByteArray? = when (chunk.name) {
            "tEXt" -> data.copyOfRange(keyEnd + 1, chunk.bodyEnd)
            "zTXt" -> if (keyEnd + 2 <= chunk.bodyEnd) inflate(data, keyEnd + 2, chunk.bodyEnd) else null
            else -> {
                // Compression flag and method, then language and translated key.
                val languageEnd = indexOfZero(data, minOf(keyEnd + 3, chunk.bodyEnd), chunk.bodyEnd)
                val translatedEnd = languageEnd?.let { indexOfZero(data, it + 1, chunk.bodyEnd) }
                when {
                    translatedEnd == null -> null
                    data.u8(keyEnd + 1) == 1 -> inflate(data, translatedEnd + 1, chunk.bodyEnd)
                    else -> data.copyOfRange(translatedEnd + 1, chunk.bodyEnd)
                }
            }
        }
        when {
            value == null -> out.unlisted()
            key == XMP_KEY -> out.xmp(value, 0, value.size)
            key.startsWith(RAW_PROFILE, ignoreCase = true) -> readRawProfile(key.drop(RAW_PROFILE.length), value, out)
            else -> out.text(key, String(value, 0, minOf(value.size, 200), Charsets.UTF_8))
        }
    }

    /** How ImageMagick stores EXIF, IPTC and XMP in a PNG: name, length, then hex digits. */
    private fun readRawProfile(type: String, value: ByteArray, out: FindingsCollector) {
        val lines = String(value, Charsets.ISO_8859_1).trim().split('\n', limit = 3)
        val digits = lines.getOrNull(2)?.filter { Character.digit(it, 16) >= 0 } ?: return out.unlisted()
        val bytes = ByteArray(digits.length / 2) { i ->
            (Character.digit(digits[i * 2], 16) * 16 + Character.digit(digits[i * 2 + 1], 16)).toByte()
        }
        when {
            type.lowercase() == "iptc" -> {
                val from = bytes.indexOfFirst { it.toInt() == 0x1C }
                if (from >= 0) out.iptc(bytes, from, bytes.size) else out.unlisted()
            }
            bytes.hasAscii("Exif\u0000\u0000", 0) -> out.exif(bytes, 6, bytes.size)
            type.lowercase() == "exif" -> out.exif(bytes, 0, bytes.size)
            else -> out.xmp(bytes, 0, bytes.size)
        }
    }

    private fun timeText(data: ByteArray, chunk: Chunk): String {
        if (chunk.bodyEnd - chunk.body < 7) return ""
        val at = chunk.body
        return "%04d-%02d-%02d %02d:%02d".format(
            java.util.Locale.ROOT, data.u16be(at), data.u8(at + 2), data.u8(at + 3), data.u8(at + 4), data.u8(at + 5)
        )
    }

    private fun indexOfZero(data: ByteArray, from: Int, to: Int): Int? =
        (from until to).firstOrNull { data[it].toInt() == 0 }

    private fun chunk(name: String, body: ByteArray): ByteArray {
        val named = name.toByteArray(Charsets.ISO_8859_1) + body
        val crc = CRC32().apply { update(named) }.value
        return u32(body.size.toLong()) + named + u32(crc)
    }

    private fun u32(value: Long) = ByteArray(4) { (value ushr (24 - it * 8)).toByte() }

    private fun deflate(data: ByteArray): ByteArray {
        val deflater = Deflater(Deflater.BEST_COMPRESSION)
        try {
            deflater.setInput(data)
            deflater.finish()
            val out = ByteArrayOutputStream()
            val buffer = ByteArray(8192)
            while (!deflater.finished()) out.write(buffer, 0, deflater.deflate(buffer))
            return out.toByteArray()
        } finally {
            deflater.end()
        }
    }

    /** Null for broken data and for anything that unpacks to an unreasonable size. */
    private fun inflate(data: ByteArray, from: Int, to: Int): ByteArray? {
        val inflater = Inflater()
        try {
            inflater.setInput(data, from, to - from)
            val out = ByteArrayOutputStream()
            val buffer = ByteArray(8192)
            while (!inflater.finished()) {
                val count = inflater.inflate(buffer)
                if (count == 0 && (inflater.needsInput() || inflater.needsDictionary())) return null
                out.write(buffer, 0, count)
                if (out.size() > MAX_INFLATED) return null
            }
            return out.toByteArray()
        } catch (_: DataFormatException) {
            return null
        } finally {
            inflater.end()
        }
    }
}
