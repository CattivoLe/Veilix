package cattivole.veilix.contacts

import cattivole.veilix.core.qr.QrCodes
import org.junit.Assert.*
import org.junit.Test

class QrCodesTest {
    /** Draws a code as a camera would see its brightness, with a padded row. */
    private fun frame(text: String, module: Int, quarterTurns: Int = 0): String? {
        val matrix = QrCodes.encode(text)
        val side = (matrix.size + 8) * module
        val stride = side + 17
        val luma = ByteArray(stride * side) { 0x7F }
        for (y in 0 until side) for (x in 0 until side) {
            var mx = x / module - 4
            var my = y / module - 4
            repeat(quarterTurns) { val t = mx; mx = my; my = matrix.size - 1 - t }
            val dark = mx in 0 until matrix.size && my in 0 until matrix.size && matrix.isDark(mx, my)
            luma[y * stride + x] = if (dark) 20 else 230.toByte()
        }
        return QrCodes.decode(luma, stride, side, side)
    }

    @Test fun codes_drawn_here_are_read_back_at_any_turn() {
        for (text in listOf(PairingVectors.OFFER_QR, PairingVectors.ANSWER_QR)) {
            for (turns in 0..3) assertEquals(text, frame(text, module = 6, quarterTurns = turns))
        }
    }

    @Test fun a_frame_without_a_code_gives_nothing() {
        assertNull(QrCodes.decode(ByteArray(640 * 480) { (it * 31).toByte() }, 640, 640, 480))
    }
}
