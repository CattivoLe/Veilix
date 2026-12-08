package cattivole.veilix.core

import cattivole.veilix.core.format.Payload
import cattivole.veilix.core.format.PayloadEnvelope
import cattivole.veilix.core.image.PhotoFitSearch
import cattivole.veilix.core.image.PreviewPolicy
import cattivole.veilix.core.stego.CompressionAlgorithm
import cattivole.veilix.core.stego.EncryptionAlgorithm
import cattivole.veilix.core.stego.SplitMix64
import cattivole.veilix.core.stego.StegoOptions
import cattivole.veilix.core.stego.SteganographyService
import org.junit.Assert.*
import org.junit.Test

/**
 * A recompressed photo travels as an ordinary `photo.jpg` file envelope, so
 * the format is unchanged. Fixed JPEG-like bytes stand in for the encoder,
 * which needs Android's Bitmap.
 */
class PhotoAttachmentRoundTripTest {
    private val w = 200
    private val h = 200

    /** SOI + APP0 marker, seeded noise, EOI: sniffs as JPEG. */
    private fun fakeJpeg(size: Int = 6000): ByteArray {
        val rng = SplitMix64(42)
        val out = ByteArray(size) { rng.next().toByte() }
        byteArrayOf(0xFF.toByte(), 0xD8.toByte(), 0xFF.toByte(), 0xE0.toByte()).copyInto(out)
        out[size - 2] = 0xFF.toByte(); out[size - 1] = 0xD9.toByte()
        return out
    }

    @Test fun photo_survives_v4_embed_png_export_and_extract() {
        val jpeg = fakeJpeg()
        for (enc in listOf(EncryptionAlgorithm.AES_GCM, EncryptionAlgorithm.CHACHA_POLY)) {
            val options = StegoOptions(enc, CompressionAlgorithm.NONE, "пароль", null)
            val pixels = SteganographyService.encode(
                Payload.File(PhotoFitSearch.FILE_NAME, jpeg), TestImages.noise(w, h), w, h, options
            )
            // Through a real PNG file, as the exported image goes.
            val png = TestImages.encodePng(pixels, w, h)
            val back = png.inputStream().use(MiniPngDecoder::decode)

            assertFalse(SteganographyService.probe(back.pixels, w, h).hasHiddenData)
            val got = SteganographyService.decode(back.pixels, w, h, "пароль") as Payload.File
            assertEquals(PhotoFitSearch.FILE_NAME, got.name)
            assertArrayEquals(jpeg, got.data)
            assertTrue(PreviewPolicy.isPreviewableFormat(got.data))
        }
    }

    @Test fun envelope_overhead_matches_fit_search() {
        val jpeg = fakeJpeg(1000)
        val envelope = PayloadEnvelope.encode(Payload.File(PhotoFitSearch.FILE_NAME, jpeg))
        assertEquals(jpeg.size + PhotoFitSearch.ENVELOPE_OVERHEAD, envelope.size)
        assertEquals(envelope.size + 16, PhotoFitSearch.usedBytes(jpeg.size, hasPassword = true))
        assertEquals(envelope.size, PhotoFitSearch.usedBytes(jpeg.size, hasPassword = false))
    }
}
