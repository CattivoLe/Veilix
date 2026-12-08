package cattivole.veilix.core.format

import java.io.ByteArrayOutputStream

/**
 * Repacks a freshly recorded voice note as `ftyp` + `moov` + `mdat` and
 * nothing else. System encoders leave a placeholder behind (iOS writes a
 * ~31 KB `free` box, Android's `MPEG4Writer` reserves room for `moov`), which
 * would eat a good share of a carrier's undetectable space, and the movie,
 * track and media headers record when the note was made, which shouldn't
 * travel with it. Mirrors iOS `AudioNoteCompactor`; the output is what both
 * platforms play.
 *
 * Anything unexpected (two `moov` or `mdat` boxes, a chunk outside `mdat`, an
 * unknown top-level box) returns the input untouched: a note with padding is
 * better than a lost one.
 */
object AudioNoteCompactor {

    /** Top-level padding and metadata that's dropped. */
    private val DROPPED_TOP_LEVEL = setOf("free", "skip", "wide", "uuid", "udta")

    /** Metadata dropped from inside `moov` (and its tracks): names, tool versions, dates. */
    private val DROPPED_METADATA = setOf("udta", "meta")

    /** Boxes descended into, down to the chunk offset tables in `stbl`. */
    private val CONTAINERS = setOf("moov", "trak", "mdia", "minf", "stbl")

    /** Full boxes that start with creation and modification times. */
    private val TIMED_HEADERS = setOf("mvhd", "tkhd", "mdhd")

    fun compact(bytes: ByteArray): ByteArray =
        try {
            rebuild(bytes) ?: bytes
        } catch (_: RuntimeException) {
            // Every read is bounds-checked; this only guards against a slip.
            bytes
        }

    private fun rebuild(bytes: ByteArray): ByteArray? {
        val top = Mp4BoxReader(bytes, AudioNoteFormat.MAX_BOXES).children(0, bytes.size, allowToEnd = true)
            ?: return null
        val ftyp = top.firstOrNull()?.takeIf { it.type == "ftyp" } ?: return null
        val rest = top.drop(1)
        if (rest.any { it.type !in DROPPED_TOP_LEVEL && it.type != "moov" && it.type != "mdat" }) return null
        val moov = rest.singleOrNull { it.type == "moov" } ?: return null
        val mdat = rest.singleOrNull { it.type == "mdat" } ?: return null

        // The new moov is as long whatever the shift, so measure it first,
        // then build it again with chunk offsets pointing into the new mdat.
        val measured = Pass(bytes, mdat, delta = 0L).container(moov) ?: return null
        val dataStart = ftyp.size.toLong() + measured.size + MDAT_HEADER
        val delta = dataStart - mdat.contentStart
        val newMoov = Pass(bytes, mdat, delta).container(moov) ?: return null

        val data = mdat.end - mdat.contentStart
        val out = ByteArrayOutputStream(ftyp.size + newMoov.size + MDAT_HEADER + data)
        out.write(bytes, ftyp.start, ftyp.size)
        out.write(newMoov)
        out.write(boxHeader("mdat", data))
        out.write(bytes, mdat.contentStart, data)
        return out.toByteArray()
    }

    /** One walk over `moov`, shifting chunk offsets by [delta]. */
    private class Pass(private val bytes: ByteArray, private val mdat: Mp4Box, private val delta: Long) {

        private val reader = Mp4BoxReader(bytes, AudioNoteFormat.MAX_BOXES)

        fun container(box: Mp4Box): ByteArray? {
            val children = reader.children(box.contentStart, box.end, allowToEnd = false) ?: return null
            val content = ByteArrayOutputStream(box.size)
            for (child in children) {
                if ((box.type == "moov" || box.type == "trak") && child.type in DROPPED_METADATA) continue
                val rebuilt = when (child.type) {
                    in CONTAINERS -> container(child)
                    in TIMED_HEADERS -> withoutTimes(child)
                    "stco" -> shiftedOffsets(child, width = 4)
                    "co64" -> shiftedOffsets(child, width = 8)
                    else -> bytes.copyOfRange(child.contentStart, child.end)
                } ?: return null
                content.write(boxHeader(child.type, rebuilt.size))
                content.write(rebuilt)
            }
            return if (box.type == "moov") {
                boxHeader("moov", content.size()) + content.toByteArray()
            } else {
                content.toByteArray()
            }
        }

        /** Contents with creation and modification times zeroed (version 0: 32-bit, 1: 64-bit). */
        private fun withoutTimes(box: Mp4Box): ByteArray? {
            val content = bytes.copyOfRange(box.contentStart, box.end)
            val timesLength = when (content.firstOrNull()?.toInt()) {
                0 -> 8
                1 -> 16
                else -> return null
            }
            if (content.size < 4 + timesLength) return null
            content.fill(0.toByte(), 4, 4 + timesLength)
            return content
        }

        /**
         * Contents of `stco` (32-bit) or `co64` (64-bit) with every chunk
         * offset moved by [delta]. Each must point into the old `mdat` data.
         */
        private fun shiftedOffsets(box: Mp4Box, width: Int): ByteArray? {
            val content = bytes.copyOfRange(box.contentStart, box.end)
            if (content.size < 8) return null
            val count = Mp4BoxReader.readU32(content, 4)
            if (count > (content.size - 8L) / width) return null
            for (i in 0 until count.toInt()) {
                val at = 8 + i * width
                val offset = if (width == 4) Mp4BoxReader.readU32(content, at) else Mp4BoxReader.readU64(content, at) ?: return null
                if (offset < mdat.contentStart || offset >= mdat.end) return null
                val shifted = offset + delta
                if (width == 4) {
                    if (shifted !in 0..0xFFFF_FFFFL) return null
                    Mp4BoxReader.writeU32(content, at, shifted)
                } else {
                    Mp4BoxReader.writeU64(content, at, shifted)
                }
            }
            return content
        }
    }

    /** Plain 8-byte header; nothing here comes near 4 GB. */
    private const val MDAT_HEADER = 8

    private fun boxHeader(type: String, contentSize: Int): ByteArray {
        val header = ByteArray(8)
        Mp4BoxReader.writeU32(header, 0, contentSize + 8L)
        type.toByteArray(Charsets.ISO_8859_1).copyInto(header, 4)
        return header
    }
}
