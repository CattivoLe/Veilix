package cattivole.veilix.core.format

/**
 * Recognises an extracted file as a sound-only MP4 (`.m4a`, a voice note
 * from either platform or a Voice Memos file), so it gets a player. Only the
 * bytes count, never the name. The file is someone else's, so the walk is
 * bounded: at most [MAX_BOXES] boxes and [MAX_DEPTH] levels, and any size
 * that doesn't add up means "not audio" rather than an exception. Mirrors
 * iOS `AudioNoteFormat`.
 */
object AudioNoteFormat {

    const val MAX_BOXES = 4096

    /** moov → trak → mdia → hdlr. */
    const val MAX_DEPTH = 4

    /** At least one sound track and no video track. */
    fun isAudioNote(bytes: ByteArray): Boolean {
        val reader = Mp4BoxReader(bytes, MAX_BOXES)
        val top = topLevel(reader, bytes) ?: return false
        var sound = 0
        for (moov in top.filter { it.type == "moov" }) {
            val tracks = reader.children(moov.contentStart, moov.end, allowToEnd = false) ?: return false
            for (trak in tracks.filter { it.type == "trak" }) {
                val trakBoxes = reader.children(trak.contentStart, trak.end, allowToEnd = false) ?: return false
                for (mdia in trakBoxes.filter { it.type == "mdia" }) {
                    val mdiaBoxes = reader.children(mdia.contentStart, mdia.end, allowToEnd = false) ?: return false
                    for (hdlr in mdiaBoxes.filter { it.type == "hdlr" }) {
                        when (handlerType(bytes, hdlr) ?: return false) {
                            "soun" -> sound++
                            "vide" -> return false
                        }
                    }
                }
            }
        }
        return sound > 0
    }

    /**
     * Duration from the movie header (`mvhd`), or null if there's none. The
     * recorder's own clock can run ahead of the audio when the microphone
     * starts late, so the note's length is read from the file it produced.
     */
    fun durationMs(bytes: ByteArray): Long? {
        val reader = Mp4BoxReader(bytes, MAX_BOXES)
        val top = topLevel(reader, bytes) ?: return null
        val moov = top.firstOrNull { it.type == "moov" } ?: return null
        val mvhd = reader.children(moov.contentStart, moov.end, allowToEnd = false)
            ?.firstOrNull { it.type == "mvhd" } ?: return null
        val at = mvhd.contentStart
        val version = bytes.getOrNull(at)?.toInt() ?: return null
        // version/flags, then creation and modification times of 4 or 8 bytes each.
        val (timescaleAt, duration) = when (version) {
            0 -> {
                if (mvhd.end - at < 20) return null
                at + 12 to Mp4BoxReader.readU32(bytes, at + 16)
            }
            1 -> {
                if (mvhd.end - at < 32) return null
                at + 20 to (Mp4BoxReader.readU64(bytes, at + 24) ?: return null)
            }
            else -> return null
        }
        val timescale = Mp4BoxReader.readU32(bytes, timescaleAt)
        if (timescale == 0L || duration > Long.MAX_VALUE / 1000) return null
        return duration * 1000 / timescale
    }

    /** Top-level boxes, provided the first one is `ftyp` and all sizes add up. */
    private fun topLevel(reader: Mp4BoxReader, bytes: ByteArray): List<Mp4Box>? {
        if (bytes.size < 8 || Mp4BoxReader.fourCC(bytes, 4) != "ftyp") return null
        val top = reader.children(0, bytes.size, allowToEnd = true) ?: return null
        return top.takeIf { it.firstOrNull()?.type == "ftyp" }
    }

    /** `hdlr` is a full box: version and flags, `pre_defined`, then the handler type. */
    private fun handlerType(bytes: ByteArray, hdlr: Mp4Box): String? {
        val at = hdlr.contentStart + 8
        if (at + 4 > hdlr.end) return null
        return Mp4BoxReader.fourCC(bytes, at)
    }
}
