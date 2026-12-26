package cattivole.veilix.ui.image

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import cattivole.veilix.core.format.ImageSourceFormat
import cattivole.veilix.core.photo.WebpContainer
import java.io.IOException
import java.nio.ByteBuffer

/**
 * Opens the picture a message is hidden in or read from. Blocking: call off
 * the main thread.
 *
 * Cameras store a portrait shot lying on its side, with a note on how to turn
 * it. `BitmapFactory` ignores the note, `ImageDecoder` follows it, so photos
 * go through the latter. Lossless pictures don't: a message lives in their
 * exact pixels, in their stored order, and they have to come out untouched.
 */
object CarrierDecoder {

    fun decode(data: ByteArray): Bitmap? =
        (if (isLossy(data)) decodeUpright(data) else null)
            ?: BitmapFactory.decodeByteArray(data, 0, data.size)

    private fun isLossy(data: ByteArray): Boolean = when (ImageSourceFormat.sniff(data)) {
        ImageSourceFormat.JPEG, ImageSourceFormat.HEIF, ImageSourceFormat.LOSSY_WEBP -> true
        // WebP with an orientation is always of the extended kind, which sniffing leaves out.
        ImageSourceFormat.UNKNOWN -> WebpContainer.isLossyPicture(data)
        else -> false
    }

    private fun decodeUpright(data: ByteArray): Bitmap? = try {
        ImageDecoder.decodeBitmap(ImageDecoder.createSource(ByteBuffer.wrap(data))) { decoder, _, _ ->
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            // As with BitmapFactory, a photo cut short still shows what it has.
            decoder.setOnPartialImageListener { true }
        }
    } catch (_: IOException) {
        null
    }
}
