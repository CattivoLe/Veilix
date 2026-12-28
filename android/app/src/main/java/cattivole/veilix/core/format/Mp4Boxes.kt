package cattivole.veilix.core.format

/**
 * One ISO BMFF (MP4) box: `type` and where its header and contents lie in
 * the buffer it was read from.
 */
internal class Mp4Box(val type: String, val start: Int, val headerSize: Int, val end: Int) {
    val contentStart: Int get() = start + headerSize
    val size: Int get() = end - start
}

/**
 * Reads box lists out of bytes that may be hostile: every size is checked
 * against its parent, and a shared budget caps how many boxes one file may
 * make us look at. Any mismatch gives null rather than a partial list.
 */
internal class Mp4BoxReader(private val data: ByteArray, private val maxBoxes: Int) {

    private var count = 0

    /**
     * Boxes filling [start, end) exactly. Size 1 means a 64-bit size follows
     * the type; size 0 means "to the end", which only the top level may use
     * ([allowToEnd]).
     */
    fun children(start: Int, end: Int, allowToEnd: Boolean): List<Mp4Box>? {
        if (start < 0 || end > data.size || start > end) return null
        val boxes = ArrayList<Mp4Box>()
        var offset = start
        while (offset < end) {
            if (++count > maxBoxes) return null
            if (end - offset < 8) return null
            val size32 = readU32(data, offset)
            val type = fourCC(data, offset + 4)
            var header = 8
            val size: Long = when (size32) {
                1L -> {
                    if (end - offset < 16) return null
                    header = 16
                    readU64(data, offset + 8) ?: return null
                }
                0L -> if (allowToEnd) (end - offset).toLong() else return null
                else -> size32
            }
            if (size < header || size > end - offset) return null
            val boxEnd = offset + size.toInt()
            boxes += Mp4Box(type, offset, header, boxEnd)
            offset = boxEnd
        }
        return boxes
    }

    companion object {
        fun readU32(data: ByteArray, at: Int): Long =
            ((data[at].toLong() and 0xFF) shl 24) or
                ((data[at + 1].toLong() and 0xFF) shl 16) or
                ((data[at + 2].toLong() and 0xFF) shl 8) or
                (data[at + 3].toLong() and 0xFF)

        /** Null for values that don't fit a non-negative Long. */
        fun readU64(data: ByteArray, at: Int): Long? {
            val high = readU32(data, at)
            if (high and 0x8000_0000L != 0L) return null
            return (high shl 32) or readU32(data, at + 4)
        }

        fun writeU32(data: ByteArray, at: Int, value: Long) {
            data[at] = (value ushr 24).toByte()
            data[at + 1] = (value ushr 16).toByte()
            data[at + 2] = (value ushr 8).toByte()
            data[at + 3] = value.toByte()
        }

        fun writeU64(data: ByteArray, at: Int, value: Long) {
            writeU32(data, at, value ushr 32)
            writeU32(data, at + 4, value and 0xFFFF_FFFFL)
        }

        fun fourCC(data: ByteArray, at: Int): String =
            String(data, at, 4, Charsets.ISO_8859_1)
    }
}
