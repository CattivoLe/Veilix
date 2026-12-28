package cattivole.veilix.core.photo

import java.io.ByteArrayOutputStream

/** GIF: frames mixed with extension blocks, where comments and XMP live. */
internal object GifContainer : PhotoContainer {

    private enum class Kind { FRAME, TIMING, LOOP, COMMENT, XMP, OTHER }

    private class Block(val kind: Kind, val start: Int, val end: Int)

    private class Parsed(val headerEnd: Int, val blocks: List<Block>, val end: Int)

    private val PICTURE = setOf(Kind.FRAME, Kind.TIMING, Kind.LOOP)

    override fun read(data: ByteArray, out: FindingsCollector): Boolean {
        val file = parse(data) ?: return false
        for (block in file.blocks) {
            when (block.kind) {
                Kind.COMMENT -> out.caption()
                // Not split into sub-blocks: the text is stored in one piece.
                Kind.XMP -> out.xmp(data, block.start, block.end)
                Kind.OTHER -> out.unlisted()
                else -> Unit
            }
        }
        if (file.end < data.size) out.unlisted()
        return true
    }

    override fun strip(data: ByteArray): ByteArray? {
        val file = parse(data) ?: return null
        val out = ByteArrayOutputStream(file.end)
        out.write(data, 0, file.headerEnd)
        file.blocks.filter { it.kind in PICTURE }.forEach { out.write(data, it.start, it.end - it.start) }
        out.write(TRAILER)
        return out.toByteArray()
    }

    private fun parse(data: ByteArray): Parsed? {
        if (data.size < 13) return null
        val headerEnd = 13 + colorTableSize(data.u8(10))
        val blocks = ArrayList<Block>()
        var at = headerEnd
        while (at < data.size) {
            val start = at
            when (data.u8(at)) {
                TRAILER -> return Parsed(headerEnd, blocks, at + 1).takeIf { blocks.any { it.kind == Kind.FRAME } }
                0x2C -> {
                    if (at + 11 > data.size) return null
                    // Descriptor, local colours, code size, then the pixels.
                    at = subBlocksEnd(data, at + 11 + colorTableSize(data.u8(at + 9))) ?: return null
                    blocks += Block(Kind.FRAME, start, at)
                }
                0x21 -> {
                    if (at + 2 > data.size) return null
                    val kind = when (data.u8(at + 1)) {
                        0xF9 -> Kind.TIMING
                        0xFE -> Kind.COMMENT
                        0xFF -> when {
                            data.hasAscii("NETSCAPE2.0", at + 3) || data.hasAscii("ANIMEXTS1.0", at + 3) -> Kind.LOOP
                            data.hasAscii("XMP DataXMP", at + 3) -> Kind.XMP
                            else -> Kind.OTHER
                        }
                        else -> Kind.OTHER
                    }
                    at = subBlocksEnd(data, at + 2) ?: return null
                    blocks += Block(kind, start, at)
                }
                else -> return null
            }
        }
        return null
    }

    private fun colorTableSize(flags: Int) = if (flags and 0x80 != 0) 3 shl ((flags and 7) + 1) else 0

    /** Position after a run of length-prefixed sub-blocks and the empty one that closes it. */
    private fun subBlocksEnd(data: ByteArray, start: Int): Int? {
        var at = start
        while (at < data.size) {
            val size = data.u8(at)
            at += size + 1
            if (size == 0) return at
        }
        return null
    }

    private const val TRAILER = 0x3B
}
