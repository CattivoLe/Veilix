package cattivole.veilix.core.photo

/**
 * Fields of one EXIF (TIFF) block. Offsets come from the file, so every one
 * is checked, directories are visited once, and values stay in place until
 * asked for.
 */
internal class ExifReader private constructor(
    private val data: ByteArray,
    private val start: Int,
    private val end: Int,
    private val littleEndian: Boolean
) {
    enum class Directory { MAIN, EXIF, GPS, INTEROP, THUMBNAIL }

    private class Field(val type: Int, val count: Int, val at: Int, val size: Int)

    private val fields = HashMap<Pair<Directory, Int>, Field>()

    val hasThumbnail: Boolean get() = fields.keys.any { it.first == Directory.THUMBNAIL }

    /** Camera settings, maker notes and whatever else has no name of its own in the report. */
    val hasTechnicalFields: Boolean
        get() = fields.keys.any { (directory, tag) ->
            when (directory) {
                Directory.MAIN -> tag !in MAIN_EXPLAINED
                Directory.EXIF -> tag !in EXIF_EXPLAINED
                else -> false
            }
        }

    val orientation: Int
        get() = fields[Directory.MAIN to ORIENTATION]
            ?.takeIf { it.type == TYPE_SHORT && it.count >= 1 }
            ?.let { u16(it.at) }?.takeIf { it in 1..8 } ?: 1

    fun has(directory: Directory, tag: Int): Boolean = (directory to tag) in fields

    fun range(directory: Directory, tag: Int): Pair<Int, Int>? =
        fields[directory to tag]?.let { it.at to it.at + it.size }

    fun text(directory: Directory, tag: Int): String? {
        val field = fields[directory to tag]?.takeIf { it.size <= MAX_TEXT } ?: return null
        return String(data, field.at, field.size, Charsets.UTF_8)
            .substringBefore('\u0000').trim().takeIf { it.isNotEmpty() }
    }

    /** Whether a text field holds anything but blanks. */
    fun hasText(directory: Directory, tag: Int): Boolean =
        fields[directory to tag]?.let { hasInk(it.at, it.at + it.size) } ?: false

    /** User comments start with an 8-byte character set name. */
    fun hasComment(directory: Directory, tag: Int): Boolean =
        fields[directory to tag]?.let { it.size > 8 && hasInk(it.at + 8, it.at + it.size) } ?: false

    /** Degrees, minutes and seconds as one number; null if absent or blanked (0/0). */
    fun degrees(directory: Directory, tag: Int): Double? {
        val field = fields[directory to tag]?.takeIf { it.type == TYPE_RATIONAL && it.count >= 1 } ?: return null
        var result = 0.0
        var unit = 1.0
        for (i in 0 until minOf(field.count, 3)) {
            val numerator = u32(field.at + i * 8)
            val denominator = u32(field.at + i * 8 + 4)
            if (denominator == 0L) {
                if (i == 0) return null
            } else {
                result += numerator.toDouble() / denominator / unit
            }
            unit *= 60
        }
        return result.takeIf { it <= 180 }
    }

    private fun hasInk(from: Int, to: Int) = (from until to).any { data[it] > 0x20 || data[it] < 0 }

    private fun u16(at: Int) = if (littleEndian) data.u16le(at) else data.u16be(at)
    private fun u32(at: Int) = if (littleEndian) data.u32le(at) else data.u32be(at)

    private fun readAll() {
        val visited = HashSet<Int>()
        fun directory(offset: Long, kind: Directory): Long {
            val size = (end - start).toLong()
            if (offset < 8 || offset + 2 > size) return 0
            val at = start + offset.toInt()
            if (!visited.add(at) || visited.size > MAX_DIRECTORIES) return 0
            val count = u16(at)
            for (i in 0 until count) {
                val entry = at + 2 + i * 12
                if (entry + 12 > end) return 0
                val type = u16(entry + 2)
                val valueCount = u32(entry + 4)
                val unit = TYPE_SIZES.getOrElse(type) { 0 }
                val valueSize = valueCount * unit
                if (unit == 0 || valueSize > size) continue
                val valueAt = if (valueSize <= 4) (entry + 8).toLong() else start + u32(entry + 8)
                if (valueAt + valueSize > end) continue
                fields.putIfAbsent(
                    kind to u16(entry),
                    Field(type, valueCount.toInt(), valueAt.toInt(), valueSize.toInt())
                )
            }
            val next = at + 2 + count * 12
            return if (next + 4 <= end) u32(next) else 0
        }

        val thumbnail = directory(u32(start + 4), Directory.MAIN)
        fun pointer(from: Directory, tag: Int): Long =
            fields[from to tag]?.takeIf { it.type == TYPE_LONG }?.let { u32(it.at) } ?: 0
        directory(pointer(Directory.MAIN, EXIF_POINTER), Directory.EXIF)
        directory(pointer(Directory.MAIN, GPS_POINTER), Directory.GPS)
        directory(pointer(Directory.EXIF, INTEROP_POINTER), Directory.INTEROP)
        directory(thumbnail, Directory.THUMBNAIL)
    }

    companion object {
        private const val ORIENTATION = 0x0112
        private const val EXIF_POINTER = 0x8769
        private const val GPS_POINTER = 0x8825
        private const val INTEROP_POINTER = 0xA005
        private const val TYPE_SHORT = 3
        private const val TYPE_LONG = 4
        private const val TYPE_RATIONAL = 5
        private const val MAX_DIRECTORIES = 8
        private const val MAX_TEXT = 4096
        /** Bytes per value, by TIFF type number. */
        private val TYPE_SIZES = intArrayOf(0, 1, 1, 2, 4, 8, 1, 1, 2, 4, 8, 4, 8, 4)

        /** Tags reported by name, or that describe the picture data itself. */
        private val MAIN_EXPLAINED = setOf(
            0x0100, 0x0101, 0x0102, 0x0103, 0x0106, 0x010E, 0x010F, 0x0110, 0x0111, ORIENTATION, 0x0115, 0x0116,
            0x0117, 0x011A, 0x011B, 0x011C, 0x0128, 0x0131, 0x0132, 0x013B, 0x013C, 0x0213, 0x02BC, 0x8298, 0x83BB,
            EXIF_POINTER, GPS_POINTER, 0x9C9B, 0x9C9C, 0x9C9D, 0x9C9E, 0x9C9F
        )
        private val EXIF_EXPLAINED = setOf(
            0x9000, 0x9003, 0x9004, 0x9010, 0x9011, 0x9012, 0x9101, 0x9286, 0x9290, 0x9291, 0x9292,
            0xA000, 0xA001, 0xA002, 0xA003, INTEROP_POINTER, 0xA430, 0xA431, 0xA434, 0xA435
        )

        fun parse(data: ByteArray, start: Int, end: Int): ExifReader? {
            if (start < 0 || end > data.size || end - start < 8) return null
            val littleEndian = when {
                data.hasAscii("II*\u0000", start) -> true
                data.hasAscii("MM\u0000*", start) -> false
                else -> return null
            }
            return ExifReader(data, start, end, littleEndian).apply { readAll() }
        }

        fun orientation(data: ByteArray, start: Int, end: Int): Int = parse(data, start, end)?.orientation ?: 1
    }
}

/**
 * The one piece of EXIF a cleaned file may keep. JPEG, PNG and WebP have no
 * other way to say "turn the picture", and turning the pixels instead would
 * mean recompressing them.
 */
internal object OrientationExif {

    /** A TIFF block with a single orientation tag. */
    fun block(orientation: Int): ByteArray = byteArrayOf(
        0x4D, 0x4D, 0x00, 0x2A, 0x00, 0x00, 0x00, 0x08,
        0x00, 0x01,
        0x01, 0x12, 0x00, 0x03, 0x00, 0x00, 0x00, 0x01, 0x00, orientation.toByte(), 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00
    )

    fun isExactly(data: ByteArray, start: Int, end: Int): Boolean =
        (2..8).any { block(it).size == end - start && data.startsWith(block(it), start) }
}

internal object IccProfile {
    private const val HEADER = 128

    /** The profile alone, without anything after its declared end; null if it isn't one. */
    fun sanitized(data: ByteArray): ByteArray? {
        if (data.size < HEADER || !data.hasAscii("acsp", 36)) return null
        val declared = data.u32be(0)
        if (declared < HEADER || declared > data.size) return null
        return if (declared.toInt() == data.size) data else data.copyOf(declared.toInt())
    }
}
