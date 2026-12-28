package cattivole.veilix.core

import cattivole.veilix.core.TestMp4.ascii
import cattivole.veilix.core.TestMp4.box
import cattivole.veilix.core.TestMp4.ftyp
import cattivole.veilix.core.TestMp4.movie
import cattivole.veilix.core.TestMp4.timedHeader
import cattivole.veilix.core.TestMp4.track
import cattivole.veilix.core.TestMp4.u32
import cattivole.veilix.core.format.AudioNoteCompactor
import cattivole.veilix.core.format.AudioNoteFormat
import org.junit.Assert.*
import org.junit.Test

/** Which extracted files get a player: sound-only MP4 by structure, and nothing hostile gets through. */
class AudioNoteFormatTest {

    private val iosNote = TestImages.resource("audio/voice-ios.m4a")
    private val androidNote = TestImages.resource("audio/voice-android.m4a")

    @Test fun recordings_from_both_platforms_are_audio_notes() {
        assertTrue(AudioNoteFormat.isAudioNote(iosNote))
        assertTrue(AudioNoteFormat.isAudioNote(androidNote))
        assertTrue(AudioNoteFormat.isAudioNote(AudioNoteCompactor.compact(iosNote)))
        assertTrue(AudioNoteFormat.isAudioNote(AudioNoteCompactor.compact(androidNote)))
    }

    @Test fun duration_comes_from_the_movie_header() {
        // iOS: 68 608 / 22 050; Android: 49 691 / 10 000.
        assertEquals(3111L, AudioNoteFormat.durationMs(iosNote))
        assertEquals(4969L, AudioNoteFormat.durationMs(androidNote))
        assertEquals(3000L, AudioNoteFormat.durationMs(movie("soun")))
        val v1 = ftyp() + box("moov", timedHeader("mvhd", 1, timescale = 22050, duration = 44100)) + box("mdat")
        assertEquals(2000L, AudioNoteFormat.durationMs(v1))
        assertNull(AudioNoteFormat.durationMs(ascii("%PDF-1.7") + ByteArray(40)))
    }

    @Test fun sound_only_tracks() {
        assertTrue(AudioNoteFormat.isAudioNote(movie("soun")))
        assertTrue(AudioNoteFormat.isAudioNote(movie("soun", "soun")))
        // Tracks that are neither sound nor video (e.g. chapters) don't matter.
        assertTrue(AudioNoteFormat.isAudioNote(movie("soun", "text")))
    }

    @Test fun video_or_no_sound_is_not() {
        assertFalse(AudioNoteFormat.isAudioNote(movie("soun", "vide")))
        assertFalse(AudioNoteFormat.isAudioNote(movie("vide")))
        assertFalse(AudioNoteFormat.isAudioNote(movie()))
        assertFalse(AudioNoteFormat.isAudioNote(ftyp() + box("mdat", ByteArray(16))))
    }

    @Test fun other_files_are_not() {
        assertFalse(AudioNoteFormat.isAudioNote(byteArrayOf(0xFF.toByte(), 0xD8.toByte(), 0xFF.toByte(), 0xE0.toByte()) + ByteArray(100)))
        assertFalse(AudioNoteFormat.isAudioNote(ascii("%PDF-1.7\n") + ByteArray(100)))
        assertFalse(AudioNoteFormat.isAudioNote(TestImages.encodePng(TestImages.noise(4, 4), 4, 4)))
        assertFalse(AudioNoteFormat.isAudioNote(ByteArray(0)))
        assertFalse(AudioNoteFormat.isAudioNote(ByteArray(7)))
        assertFalse(AudioNoteFormat.isAudioNote(ftyp().copyOf(7)))
        // moov first, ftyp later: the first box must be ftyp.
        assertFalse(AudioNoteFormat.isAudioNote(box("moov", track("soun")) + ftyp()))
    }

    @Test fun broken_sizes_are_not_and_do_not_throw() {
        val good = movie("soun")
        // A box claiming more than there is.
        assertFalse(AudioNoteFormat.isAudioNote(good.copyOf(good.size - 1)))
        assertFalse(AudioNoteFormat.isAudioNote(good + ByteArray(3)))
        val tooBig = good.copyOf().also { u32(good.size + 100L).copyInto(it, 0) }
        assertFalse(AudioNoteFormat.isAudioNote(tooBig))
        // Size smaller than its own header.
        val tiny = good.copyOf().also { u32(4).copyInto(it, 0) }
        assertFalse(AudioNoteFormat.isAudioNote(tiny))
        // Zero size inside moov ("to the end" is for the top level only).
        val zeroInside = ftyp() + box("moov", timedHeader("mvhd", 0), u32(0) + ascii("trak") + ByteArray(8))
        assertFalse(AudioNoteFormat.isAudioNote(zeroInside))
        // Truncated hdlr.
        val shortHdlr = ftyp() + box("moov", box("trak", box("mdia", box("hdlr", ByteArray(6)))))
        assertFalse(AudioNoteFormat.isAudioNote(shortHdlr))
    }

    @Test fun sixty_four_bit_and_open_ended_sizes() {
        val moov = box("moov", track("soun"))
        assertTrue(AudioNoteFormat.isAudioNote(ftyp() + TestMp4.largeBox("moov", track("soun")) + box("mdat")))
        // Top-level size 0 runs to the end of the data.
        assertTrue(AudioNoteFormat.isAudioNote(ftyp() + moov + u32(0) + ascii("mdat") + ByteArray(50)))
        // A 64-bit size that doesn't fit, or runs past the data.
        val huge = u32(1) + ascii("free") + u32(0x7FFF_FFFFL) + u32(0xFFFF_FFFFL)
        assertFalse(AudioNoteFormat.isAudioNote(ftyp() + moov + huge))
        val negative = u32(1) + ascii("free") + u32(0xFFFF_FFFFL) + u32(0xFFFF_FFFFL)
        assertFalse(AudioNoteFormat.isAudioNote(ftyp() + moov + negative))
    }

    @Test fun too_many_boxes_are_refused_quickly() {
        val empties = ByteArray(5000 * 8).also { all ->
            for (i in 0 until 5000) {
                u32(8).copyInto(all, i * 8)
                ascii("free").copyInto(all, i * 8 + 4)
            }
        }
        assertFalse(AudioNoteFormat.isAudioNote(ftyp() + box("moov", track("soun")) + empties))
        // Just under the limit is fine.
        val fewer = empties.copyOf(4000 * 8)
        assertTrue(AudioNoteFormat.isAudioNote(ftyp() + box("moov", track("soun")) + fewer))
    }

    @Test fun name_does_not_matter() {
        // Recognition takes bytes only; the same bytes under any name give the same answer.
        assertTrue(AudioNoteFormat.isAudioNote(iosNote))
        assertFalse(AudioNoteFormat.isAudioNote(ascii("%PDF-1.7\n") + ByteArray(100)))
    }
}
