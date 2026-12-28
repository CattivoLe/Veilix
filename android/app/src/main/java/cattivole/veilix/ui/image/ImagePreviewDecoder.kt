package cattivole.veilix.ui.image

import android.graphics.Bitmap
import android.graphics.ImageDecoder
import cattivole.veilix.core.image.PreviewPolicy
import java.nio.ByteBuffer
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Preview of an extracted file that turns out to be an image. The bytes are
 * someone else's, so the format is checked by signature, the size is read
 * from the header before any pixels are allocated, and anything broken or
 * too large simply gets no preview. Blocking: call off the main thread.
 */
object ImagePreviewDecoder {

    fun decode(data: ByteArray, maxEdge: Int = PreviewPolicy.PREVIEW_MAX_EDGE): Bitmap? {
        if (!PreviewPolicy.isPreviewableFormat(data)) return null
        return try {
            ImageDecoder.decodeBitmap(ImageDecoder.createSource(ByteBuffer.wrap(data))) { decoder, info, _ ->
                val width = info.size.width
                val height = info.size.height
                // Thrown from the header callback, this stops the decode before allocation.
                if (!PreviewPolicy.allowsDimensions(width, height)) throw TooLarge()
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                val longEdge = max(width, height)
                if (longEdge > maxEdge) {
                    val scale = maxEdge.toDouble() / longEdge
                    decoder.setTargetSize(
                        (width * scale).roundToInt().coerceIn(1, maxEdge),
                        (height * scale).roundToInt().coerceIn(1, maxEdge)
                    )
                }
            }
        } catch (_: Throwable) {
            // DecodeException for truncated or corrupt data, TooLarge, or out of memory.
            null
        }
    }

    /** Small copy for the attachment row. */
    fun thumbnail(bitmap: Bitmap, maxEdge: Int = THUMBNAIL_EDGE): Bitmap {
        val longEdge = max(bitmap.width, bitmap.height)
        if (longEdge <= maxEdge) return bitmap
        val scale = maxEdge.toDouble() / longEdge
        return Bitmap.createScaledBitmap(
            bitmap,
            (bitmap.width * scale).roundToInt().coerceAtLeast(1),
            (bitmap.height * scale).roundToInt().coerceAtLeast(1),
            true
        )
    }

    private class TooLarge : RuntimeException()

    private const val THUMBNAIL_EDGE = 192
}
