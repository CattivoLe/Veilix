package cattivole.veilix.core

import cattivole.veilix.core.image.PreviewPolicy
import org.junit.Assert.*
import org.junit.Test

/** Which extracted files get a preview: by signature only, and not too many pixels. */
class PreviewPolicyTest {

    private fun bytes(vararg values: Int) = ByteArray(values.size) { values[it].toByte() }
    private fun ascii(text: String) = text.toByteArray(Charsets.US_ASCII)
    private fun riff(chunk: String) = ascii("RIFF") + bytes(0x24, 0, 0, 0) + ascii("WEBP") + ascii(chunk) + ByteArray(16)

    @Test fun image_signatures_are_previewable() {
        assertTrue(PreviewPolicy.isPreviewableFormat(bytes(0xFF, 0xD8, 0xFF, 0xE0, 0, 0x10)))
        assertTrue(PreviewPolicy.isPreviewableFormat(TestImages.encodePng(TestImages.noise(4, 4), 4, 4)))
        assertTrue(PreviewPolicy.isPreviewableFormat(bytes(0, 0, 0, 0x18) + ascii("ftypheic") + ByteArray(8)))
        assertTrue(PreviewPolicy.isPreviewableFormat(bytes(0, 0, 0, 0x18) + ascii("ftypmif1") + ByteArray(8)))
        assertTrue(PreviewPolicy.isPreviewableFormat(riff("VP8 ")))
        assertTrue(PreviewPolicy.isPreviewableFormat(riff("VP8L")))
        assertTrue(PreviewPolicy.isPreviewableFormat(riff("VP8X")))
    }

    @Test fun other_bytes_are_not() {
        assertFalse(PreviewPolicy.isPreviewableFormat(ascii("GIF89a") + ByteArray(10)))
        assertFalse(PreviewPolicy.isPreviewableFormat(ascii("%PDF-1.7\n") + ByteArray(10)))
        assertFalse(PreviewPolicy.isPreviewableFormat(ByteArray(0)))
        assertFalse(PreviewPolicy.isPreviewableFormat(bytes(0xFF, 0xD8)))
        assertFalse(PreviewPolicy.isPreviewableFormat(ascii("RIFF") + ByteArray(4) + ascii("WAVEfmt ")))
        assertFalse(PreviewPolicy.isPreviewableFormat(ascii("PK") + bytes(3, 4) + ByteArray(20)))
    }

    @Test fun pixel_limit() {
        assertFalse(PreviewPolicy.allowsDimensions(20_000, 20_000))
        assertFalse(PreviewPolicy.allowsDimensions(Int.MAX_VALUE, Int.MAX_VALUE))
        assertFalse(PreviewPolicy.allowsDimensions(0, 100))
        assertFalse(PreviewPolicy.allowsDimensions(100, -1))
        assertTrue(PreviewPolicy.allowsDimensions(8000, 5000))
        assertTrue(PreviewPolicy.allowsDimensions(4032, 3024))
        assertFalse(PreviewPolicy.allowsDimensions(8000, 5001))
    }
}
