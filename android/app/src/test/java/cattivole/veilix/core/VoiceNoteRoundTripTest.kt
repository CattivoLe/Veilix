package cattivole.veilix.core

import cattivole.veilix.core.audio.VoiceNoteBudget
import cattivole.veilix.core.format.AudioNoteCompactor
import cattivole.veilix.core.format.AudioNoteFormat
import cattivole.veilix.core.format.Payload
import cattivole.veilix.core.format.PayloadEnvelope
import cattivole.veilix.core.image.PreviewPolicy
import cattivole.veilix.core.stego.CompressionAlgorithm
import cattivole.veilix.core.stego.EncryptionAlgorithm
import cattivole.veilix.core.stego.StegoOptions
import cattivole.veilix.core.stego.SteganographyService
import org.junit.Assert.*
import org.junit.Test

/**
 * A voice note travels as an ordinary `voice.m4a` file envelope, so the
 * format is unchanged. Recorded fixtures from both platforms stand in for
 * the recorder, which needs a device.
 */
class VoiceNoteRoundTripTest {
    // Room for the larger (Android, ≈21 KB) fixture.
    private val w = 320
    private val h = 320

    @Test fun voice_note_survives_v4_embed_png_export_and_extract() {
        val notes = listOf("audio/voice-android.m4a", "audio/voice-ios.m4a")
            .map { AudioNoteCompactor.compact(TestImages.resource(it)) }
        for (note in notes) for (enc in listOf(EncryptionAlgorithm.AES_GCM, EncryptionAlgorithm.CHACHA_POLY)) {
            val options = StegoOptions(enc, CompressionAlgorithm.NONE, "пароль", null)
            val pixels = SteganographyService.encode(
                Payload.File(VoiceNoteBudget.FILE_NAME, note), TestImages.noise(w, h), w, h, options
            )
            val png = TestImages.encodePng(pixels, w, h)
            val back = png.inputStream().use(MiniPngDecoder::decode)

            assertFalse(SteganographyService.probe(back.pixels, w, h).hasHiddenData)
            val got = SteganographyService.decode(back.pixels, w, h, "пароль") as Payload.File
            assertEquals(VoiceNoteBudget.FILE_NAME, got.name)
            assertArrayEquals(note, got.data)
            assertTrue(AudioNoteFormat.isAudioNote(got.data))
            assertFalse(PreviewPolicy.isPreviewableFormat(got.data))
        }
    }

    @Test fun envelope_overhead_matches_the_budget() {
        val note = TestImages.resource("audio/voice-android.m4a")
        val envelope = PayloadEnvelope.encode(Payload.File(VoiceNoteBudget.FILE_NAME, note))
        assertEquals(note.size + VoiceNoteBudget.ENVELOPE_OVERHEAD, envelope.size)
        assertEquals(envelope.size + 16, VoiceNoteBudget.usedBytes(note.size, hasPassword = true))
    }

    @Test fun packed_android_note_is_within_the_estimate() {
        val raw = TestImages.resource("audio/voice-android.m4a")
        val packed = AudioNoteCompactor.compact(raw)
        val seconds = AudioNoteFormat.durationMs(raw)!! / 1000.0
        assertTrue(packed.size <= seconds * VoiceNoteBudget.BYTES_PER_SECOND + VoiceNoteBudget.HEADER_RESERVE)
    }
}
