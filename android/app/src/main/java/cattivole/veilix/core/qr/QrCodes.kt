package cattivole.veilix.core.qr

import com.google.zxing.BarcodeFormat
import com.google.zxing.BinaryBitmap
import com.google.zxing.EncodeHintType
import com.google.zxing.PlanarYUVLuminanceSource
import com.google.zxing.ReaderException
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.qrcode.QRCodeReader
import com.google.zxing.qrcode.QRCodeWriter
import com.google.zxing.qrcode.decoder.ErrorCorrectionLevel

/** Dark modules of a QR code, without the quiet zone around it. */
class QrMatrix(val size: Int, private val dark: BooleanArray) {
    fun isDark(x: Int, y: Int): Boolean = dark[y * size + x]
}

/** Draws and reads QR codes with ZXing, on the device and without Google services. */
object QrCodes {
    fun encode(text: String): QrMatrix {
        val hints = mapOf(
            EncodeHintType.ERROR_CORRECTION to ErrorCorrectionLevel.M,
            EncodeHintType.MARGIN to 0
        )
        // Asked for 1×1, ZXing returns one pixel per module.
        val bits = QRCodeWriter().encode(text, BarcodeFormat.QR_CODE, 1, 1, hints)
        return QrMatrix(bits.width, BooleanArray(bits.width * bits.height) { bits.get(it % bits.width, it / bits.width) })
    }

    /**
     * Looks for a QR code in a camera frame. [luma] is its brightness plane,
     * [rowStride] bytes per row. Rotation doesn't matter to the reader.
     */
    fun decode(luma: ByteArray, rowStride: Int, width: Int, height: Int): String? {
        val source = PlanarYUVLuminanceSource(luma, rowStride, height, 0, 0, width, height, false)
        return try {
            QRCodeReader().decode(BinaryBitmap(HybridBinarizer(source))).text
        } catch (_: ReaderException) {
            null
        }
    }
}
