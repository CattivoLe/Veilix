package cattivole.veilix.core

import cattivole.veilix.core.format.Mp4Box
import cattivole.veilix.core.format.Mp4BoxReader

/** Builds small MP4 files box by box, and reads boxes back for assertions. */
internal object TestMp4 {

    fun ascii(text: String) = text.toByteArray(Charsets.ISO_8859_1)

    fun u32(value: Long) = ByteArray(4) { ((value ushr (24 - 8 * it)) and 0xFF).toByte() }
    fun u64(value: Long) = u32(value ushr 32) + u32(value and 0xFFFF_FFFFL)

    fun concat(parts: Array<out ByteArray>): ByteArray =
        parts.fold(ByteArray(0)) { acc, part -> acc + part }

    fun box(type: String, vararg parts: ByteArray): ByteArray {
        val content = concat(parts)
        return u32(content.size + 8L) + ascii(type) + content
    }

    /** Box with a 64-bit size (size field 1). */
    fun largeBox(type: String, vararg parts: ByteArray): ByteArray {
        val content = concat(parts)
        return u32(1) + ascii(type) + u64(content.size + 16L) + content
    }

    fun fullBox(type: String, version: Int, vararg parts: ByteArray): ByteArray =
        box(type, byteArrayOf(version.toByte(), 0, 0, 0), *parts)

    fun ftyp(brand: String = "M4A ") = box("ftyp", ascii(brand), u32(0), ascii("isom"))

    fun hdlr(handler: String) = fullBox("hdlr", 0, u32(0), ascii(handler), ByteArray(12), byteArrayOf(0))

    /** mvhd, tkhd or mdhd with set creation and modification times. */
    fun timedHeader(type: String, version: Int, time: Long = 3_879_584_862L, timescale: Long = 1000, duration: Long = 3000): ByteArray =
        if (version == 0) {
            fullBox(type, 0, u32(time), u32(time + 1), u32(timescale), u32(duration), ByteArray(16))
        } else {
            fullBox(type, 1, u64(time), u64(time + 1), u32(timescale), u64(duration), ByteArray(16))
        }

    fun stco(offsets: List<Long>) = fullBox("stco", 0, u32(offsets.size.toLong()), *offsets.map(::u32).toTypedArray())
    fun co64(offsets: List<Long>) = fullBox("co64", 0, u32(offsets.size.toLong()), *offsets.map(::u64).toTypedArray())

    fun track(handler: String, chunkTable: ByteArray = stco(emptyList()), headerVersion: Int = 0) = box(
        "trak",
        timedHeader("tkhd", headerVersion),
        box(
            "mdia",
            timedHeader("mdhd", headerVersion),
            hdlr(handler),
            box("minf", box("stbl", fullBox("stsd", 0, u32(0)), chunkTable))
        )
    )

    /** ftyp + moov with one track per handler + mdat: just enough for recognition. */
    fun movie(vararg handlers: String): ByteArray =
        ftyp() + box("moov", timedHeader("mvhd", 0), *handlers.map { track(it) }.toTypedArray()) + box("mdat", ByteArray(32))

    /**
     * A sound file in the shape recorders write: padding, metadata and set
     * times, with [chunks] chunks of 40 numbered bytes in `mdat`. Offsets are
     * laid out for real, so they point at those chunks.
     */
    fun recording(
        moovFirst: Boolean = true,
        co64: Boolean = false,
        headerVersion: Int = 0,
        chunks: Int = 5,
        freeSize: Int = 2000,
        extraTopLevel: ByteArray = ByteArray(0),
        offsetsOverride: ((List<Long>) -> List<Long>)? = null
    ): ByteArray {
        val chunkSize = 40
        val data = ByteArray(chunks * chunkSize) { (it * 7 + 3).toByte() }
        val ftyp = ftyp("mp42")
        val free = box("free", ByteArray(freeSize))
        fun moov(offsets: List<Long>): ByteArray {
            val table = if (co64) co64(offsets) else stco(offsets)
            return box(
                "moov",
                timedHeader("mvhd", headerVersion),
                box("meta", ByteArray(30)),
                track("soun", table, headerVersion),
                box("udta", box("©too", ByteArray(12)))
            )
        }
        val moovSize = moov(List(chunks) { 0L }).size
        val dataStart = if (moovFirst) ftyp.size + moovSize + free.size + extraTopLevel.size + 8 else ftyp.size + free.size + 8
        var offsets = List(chunks) { dataStart.toLong() + it * chunkSize }
        offsetsOverride?.let { offsets = it(offsets) }
        val mdat = box("mdat", data)
        return if (moovFirst) ftyp + moov(offsets) + free + extraTopLevel + mdat
        else ftyp + free + mdat + moov(offsets) + extraTopLevel
    }

    // ─── Reading back ─────────────────────────────────────────────────

    fun topLevel(bytes: ByteArray): List<Mp4Box> =
        Mp4BoxReader(bytes, 4096).children(0, bytes.size, allowToEnd = true)!!

    fun children(bytes: ByteArray, box: Mp4Box): List<Mp4Box> =
        Mp4BoxReader(bytes, 4096).children(box.contentStart, box.end, allowToEnd = false)!!

    /** First box of [type] at the end of [path] below the top level, e.g. `moov/trak/mdia/mdhd`. */
    fun find(bytes: ByteArray, path: String): Mp4Box? {
        var boxes = topLevel(bytes)
        var found: Mp4Box? = null
        for (type in path.split('/')) {
            found = boxes.firstOrNull { it.type == type } ?: return null
            boxes = if (type in setOf("moov", "trak", "mdia", "minf", "stbl")) children(bytes, found) else emptyList()
        }
        return found
    }

    fun allTypes(bytes: ByteArray): List<String> {
        val out = ArrayList<String>()
        fun walk(boxes: List<Mp4Box>) {
            for (b in boxes) {
                out += b.type
                if (b.type in setOf("moov", "trak", "mdia", "minf", "stbl")) walk(children(bytes, b))
            }
        }
        walk(topLevel(bytes))
        return out
    }

    /** Creation and modification times of a timed header. */
    fun times(bytes: ByteArray, box: Mp4Box): Pair<Long, Long> {
        val at = box.contentStart
        return if (bytes[at].toInt() == 0) {
            Mp4BoxReader.readU32(bytes, at + 4) to Mp4BoxReader.readU32(bytes, at + 8)
        } else {
            Mp4BoxReader.readU64(bytes, at + 4)!! to Mp4BoxReader.readU64(bytes, at + 12)!!
        }
    }

    /** Chunk offsets from every track's `stco` or `co64`. */
    fun chunkOffsets(bytes: ByteArray): List<Long> {
        val out = ArrayList<Long>()
        val moov = topLevel(bytes).first { it.type == "moov" }
        for (trak in children(bytes, moov).filter { it.type == "trak" }) {
            val mdia = children(bytes, trak).first { it.type == "mdia" }
            val minf = children(bytes, mdia).first { it.type == "minf" }
            val stbl = children(bytes, minf).first { it.type == "stbl" }
            for (table in children(bytes, stbl).filter { it.type == "stco" || it.type == "co64" }) {
                val width = if (table.type == "stco") 4 else 8
                val count = Mp4BoxReader.readU32(bytes, table.contentStart + 4).toInt()
                for (i in 0 until count) {
                    val at = table.contentStart + 8 + i * width
                    out += if (width == 4) Mp4BoxReader.readU32(bytes, at) else Mp4BoxReader.readU64(bytes, at)!!
                }
            }
        }
        return out
    }
}
