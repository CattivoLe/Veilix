package cattivole.veilix.core

import cattivole.veilix.core.TestMp4.box
import cattivole.veilix.core.TestMp4.recording
import cattivole.veilix.core.format.AudioNoteCompactor
import cattivole.veilix.core.format.AudioNoteFormat
import org.junit.Assert.*
import org.junit.Test

/** Packing a recording: padding and dates go, the audio and its offsets stay intact. */
class AudioNoteCompactorTest {

    private val iosNote = TestImages.resource("audio/voice-ios.m4a")
    private val androidNote = TestImages.resource("audio/voice-android.m4a")

    /** Shape, metadata and times of a packed file, and that every chunk still points at its bytes. */
    private fun assertPacked(source: ByteArray, packed: ByteArray) {
        assertEquals(listOf("ftyp", "moov", "mdat"), TestMp4.topLevel(packed).map { it.type })
        val types = TestMp4.allTypes(packed)
        for (dropped in listOf("free", "skip", "wide", "uuid", "udta", "meta")) assertFalse(dropped, dropped in types)
        for (path in listOf("moov/mvhd", "moov/trak/tkhd", "moov/trak/mdia/mdhd")) {
            assertEquals(path, 0L to 0L, TestMp4.times(packed, TestMp4.find(packed, path)!!))
        }
        assertTrue(AudioNoteFormat.isAudioNote(packed))
        assertEquals(AudioNoteFormat.durationMs(source), AudioNoteFormat.durationMs(packed))

        val before = TestMp4.chunkOffsets(source)
        val after = TestMp4.chunkOffsets(packed)
        assertEquals(before.size, after.size)
        assertTrue(after.isNotEmpty())
        // Same frame bytes at the first, the last and every other chunk.
        for (i in before.indices) {
            val old = before[i].toInt()
            val new = after[i].toInt()
            val n = minOf(32, source.size - old, packed.size - new)
            assertArrayEquals("chunk $i", source.copyOfRange(old, old + n), packed.copyOfRange(new, new + n))
        }
        // The audio itself is carried over byte for byte.
        val oldMdat = TestMp4.topLevel(source).single { it.type == "mdat" }
        val newMdat = TestMp4.topLevel(packed).single { it.type == "mdat" }
        assertArrayEquals(
            source.copyOfRange(oldMdat.contentStart, oldMdat.end),
            packed.copyOfRange(newMdat.contentStart, newMdat.end)
        )
    }

    @Test fun ios_recording_loses_its_free_box() {
        val packed = AudioNoteCompactor.compact(iosNote)
        assertPacked(iosNote, packed)
        assertTrue("saved ${iosNote.size - packed.size}", iosNote.size - packed.size >= 30_000)
    }

    @Test fun android_recording_loses_its_padding_and_meta() {
        val packed = AudioNoteCompactor.compact(androidNote)
        assertPacked(androidNote, packed)
        // 2 091 bytes of free, the 118-byte meta box, and 8 from the mdat
        // header: MPEG4Writer writes a 64-bit size even for a short file.
        assertEquals(androidNote.size - 2091 - 118 - 8, packed.size)
    }

    @Test fun packing_twice_changes_nothing() {
        for (note in listOf(iosNote, androidNote, recording())) {
            val once = AudioNoteCompactor.compact(note)
            assertArrayEquals(once, AudioNoteCompactor.compact(once))
        }
    }

    @Test fun synthetic_layouts() {
        for (moovFirst in listOf(true, false)) for (co64 in listOf(false, true)) for (version in listOf(0, 1)) {
            val source = recording(moovFirst = moovFirst, co64 = co64, headerVersion = version)
            val packed = AudioNoteCompactor.compact(source)
            assertPacked(source, packed)
            assertTrue(packed.size < source.size)
        }
    }

    @Test fun known_padding_types_are_dropped() {
        val extra = box("skip", ByteArray(10)) + box("wide") + box("uuid", ByteArray(16)) + box("udta", ByteArray(5))
        val source = recording(extraTopLevel = extra)
        assertPacked(source, AudioNoteCompactor.compact(source))
    }

    @Test fun unsuitable_files_are_returned_unchanged() {
        val cases = mapOf(
            "two mdat" to recording(extraTopLevel = box("mdat", ByteArray(8))),
            "two moov" to recording(extraTopLevel = box("moov")),
            "unknown top-level box" to recording(extraTopLevel = box("moof", ByteArray(8))),
            "offset before mdat" to recording(offsetsOverride = { it.mapIndexed { i, o -> if (i == 0) 10L else o } }),
            "offset past mdat" to recording(offsetsOverride = { it.map { o -> o + 10_000 } }),
            "no moov" to TestMp4.ftyp() + box("mdat", ByteArray(20)),
            "pdf" to "%PDF-1.7\n".toByteArray() + ByteArray(50),
            "truncated" to iosNote.copyOf(iosNote.size - 100),
            "empty" to ByteArray(0)
        )
        for ((name, source) in cases) {
            assertSame(name, source, AudioNoteCompactor.compact(source))
        }
    }
}
