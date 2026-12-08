package cattivole.veilix.ui.image

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ImageDecoder
import android.graphics.Paint
import cattivole.veilix.core.image.PhotoCompressionSettings
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.nio.ByteBuffer
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Recompresses a photo picked for attaching into a plain JPEG: scaled down,
 * orientation baked into the pixels, sRGB, transparency on white. Nothing
 * from the original file is copied, and `Bitmap.compress` writes no EXIF, so
 * the date, device and location stay behind. Blocking: call off the main
 * thread.
 */
object PhotoAttachmentCompressor {

    class Result(
        val jpeg: ByteArray,
        /** The JPEG decoded back, so the preview shows the real artifacts. */
        val preview: Bitmap,
        val settings: PhotoCompressionSettings
    )

    /**
     * [checkCancelled] runs between the slow steps and may throw to stop
     * work nobody is waiting for any more.
     */
    fun compress(
        source: ByteArray,
        settings: PhotoCompressionSettings,
        checkCancelled: () -> Unit = {}
    ): Result {
        val bitmap = decodeScaled(source, settings.maxEdge)
        val jpeg = try {
            checkCancelled()
            encodeJpeg(bitmap, settings.quality)
        } finally {
            bitmap.recycle()
        }
        checkCancelled()
        val preview = BitmapFactory.decodeByteArray(jpeg, 0, jpeg.size)
            ?: throw IOException("JPEG didn't decode back")
        return Result(jpeg, preview, settings)
    }

    /**
     * Decodes straight to at most [maxEdge] on the long side (never larger
     * than the original), so the full-size photo is never held as pixels.
     * `ImageDecoder` applies the EXIF orientation itself.
     */
    fun decodeScaled(source: ByteArray, maxEdge: Int): Bitmap {
        val decoded = ImageDecoder.decodeBitmap(ImageDecoder.createSource(ByteBuffer.wrap(source))) { decoder, info, _ ->
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            val width = info.size.width
            val height = info.size.height
            val longEdge = max(width, height)
            if (longEdge > maxEdge) {
                val scale = maxEdge.toDouble() / longEdge
                decoder.setTargetSize(
                    (width * scale).roundToInt().coerceIn(1, maxEdge),
                    (height * scale).roundToInt().coerceIn(1, maxEdge)
                )
            }
        }
        // A fresh ARGB_8888 bitmap is sRGB; drawing into it converts wide-gamut
        // sources, and the white fill replaces transparency JPEG can't keep.
        val flat = Bitmap.createBitmap(decoded.width, decoded.height, Bitmap.Config.ARGB_8888)
        try {
            Canvas(flat).apply {
                drawColor(Color.WHITE)
                drawBitmap(decoded, 0f, 0f, Paint(Paint.FILTER_BITMAP_FLAG))
            }
        } catch (t: Throwable) {
            flat.recycle()
            throw t
        } finally {
            decoded.recycle()
        }
        return flat
    }

    fun encodeJpeg(bitmap: Bitmap, quality: Int): ByteArray =
        ByteArrayOutputStream().use { os ->
            if (!bitmap.compress(Bitmap.CompressFormat.JPEG, quality, os)) throw IOException("JPEG encoding failed")
            os.toByteArray()
        }
}
