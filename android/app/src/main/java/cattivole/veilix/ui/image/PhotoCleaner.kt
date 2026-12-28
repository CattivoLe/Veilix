package cattivole.veilix.ui.image

import android.graphics.Bitmap
import android.graphics.ColorSpace
import android.graphics.ImageDecoder
import android.media.ExifInterface
import android.os.Build
import cattivole.veilix.core.photo.PhotoFormat
import cattivole.veilix.core.photo.PhotoMetadata
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.nio.ByteBuffer
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Makes a copy of a photo without hidden data. Metadata is cut out of the
 * file without recompressing the picture wherever the format allows it;
 * anything else is saved anew in high quality. The result is read back, and
 * only one that is clean and looks the same is handed over. Blocking: call
 * off the main thread.
 */
object PhotoCleaner {

    class Cleaned(
        val data: ByteArray,
        val format: PhotoFormat,
        /** The picture was compressed again, not just repacked. */
        val isRecompressed: Boolean,
        /** The source had a brightness layer for HDR screens, and it's gone. */
        val lostHdr: Boolean
    )

    /** The file isn't a picture this phone can open. */
    class Unreadable : IOException("Not a readable picture")

    /** The result still held metadata or came out different. */
    class NotClean : IOException("Couldn't produce a clean copy")

    const val RECOMPRESSION_QUALITY = 95

    /** Mean difference per colour channel allowed between previews, out of 255. */
    private const val REPACKED_TOLERANCE = 1.0
    private const val RECOMPRESSED_TOLERANCE = 6.0
    private const val PREVIEW_EDGE = 256

    fun clean(source: ByteArray): Cleaned {
        val original = look(source) ?: throw Unreadable()
        val lostHdr = PhotoMetadata.inspect(source).hasHdrLayer
        return repack(source, original, lostHdr) ?: saveAnew(source, original, lostHdr)
    }

    private fun repack(source: ByteArray, original: Look, lostHdr: Boolean): Cleaned? {
        PhotoMetadata.strip(source)?.let { repacked ->
            if (isClean(repacked) && original.matches(look(repacked), REPACKED_TOLERANCE)) {
                return Cleaned(repacked, PhotoFormat.sniff(repacked)!!, isRecompressed = false, lostHdr)
            }
        }
        return null
    }

    /** The way for formats that can't be repacked. */
    internal fun saveAnew(source: ByteArray): Cleaned = saveAnew(source, look(source) ?: throw Unreadable(), lostHdr = false)

    private fun saveAnew(source: ByteArray, original: Look, lostHdr: Boolean): Cleaned {
        // The encoder writes no EXIF, but may add blocks of its own.
        val recompressed = PhotoMetadata.strip(recompress(source)) ?: throw NotClean()
        if (!isClean(recompressed) || !original.matches(look(recompressed), RECOMPRESSED_TOLERANCE)) throw NotClean()
        return Cleaned(recompressed, PhotoFormat.sniff(recompressed)!!, isRecompressed = true, lostHdr)
    }

    /**
     * Two readers have to agree: ours, which accounts for every byte, and the
     * system's, which knows nothing about how the file was made.
     */
    fun isClean(data: ByteArray): Boolean = PhotoMetadata.isClean(data) && !systemSeesMetadata(data)

    private fun systemSeesMetadata(data: ByteArray): Boolean {
        val exif = try {
            ExifInterface(ByteArrayInputStream(data))
        } catch (_: IOException) {
            return false // a format it doesn't read
        }
        return exif.hasThumbnail() || exif.latLong() || TELLING_TAGS.any { exif.getAttribute(it) != null }
    }

    private fun ExifInterface.latLong() = getLatLong(FloatArray(2))

    private val TELLING_TAGS = listOf(
        ExifInterface.TAG_GPS_LATITUDE, ExifInterface.TAG_GPS_LONGITUDE, ExifInterface.TAG_GPS_DATESTAMP,
        ExifInterface.TAG_DATETIME, ExifInterface.TAG_DATETIME_ORIGINAL, ExifInterface.TAG_DATETIME_DIGITIZED,
        ExifInterface.TAG_MAKE, ExifInterface.TAG_MODEL, ExifInterface.TAG_SOFTWARE, ExifInterface.TAG_ARTIST,
        ExifInterface.TAG_COPYRIGHT, ExifInterface.TAG_IMAGE_DESCRIPTION, ExifInterface.TAG_USER_COMMENT,
        ExifInterface.TAG_MAKER_NOTE, ExifInterface.TAG_IMAGE_UNIQUE_ID, ExifInterface.TAG_XMP
    )

    // ─── Same picture? ────────────────────────────────────────────────

    /** Size after turning, colour space and a small preview, as the system shows them. */
    private class Look(val width: Int, val height: Int, val colorSpace: ColorSpace?, val pixels: IntArray) {
        fun matches(other: Look?, tolerance: Double): Boolean {
            if (other == null || width != other.width || height != other.height || pixels.size != other.pixels.size) return false
            if (colorSpace?.isWideGamut != other.colorSpace?.isWideGamut) return false
            var difference = 0L
            for (i in pixels.indices) for (shift in 0..24 step 8) {
                difference += abs((pixels[i] ushr shift and 0xFF) - (other.pixels[i] ushr shift and 0xFF))
            }
            return difference <= tolerance * pixels.size * 4
        }
    }

    private fun look(data: ByteArray): Look? {
        var width = 0
        var height = 0
        val bitmap = decode(data) { decoder, info ->
            width = info.size.width
            height = info.size.height
            val scale = PREVIEW_EDGE.toDouble() / max(width, height)
            if (scale < 1) decoder.setTargetSize(
                (width * scale).roundToInt().coerceAtLeast(1),
                (height * scale).roundToInt().coerceAtLeast(1)
            )
        } ?: return null
        val pixels = IntArray(bitmap.width * bitmap.height)
        bitmap.getPixels(pixels, 0, bitmap.width, 0, 0, bitmap.width, bitmap.height)
        return Look(width, height, bitmap.colorSpace, pixels).also { bitmap.recycle() }
    }

    /** Preview for the screen; null if the file isn't a picture. */
    fun thumbnail(data: ByteArray, edge: Int): Bitmap? = decode(data) { decoder, info ->
        val scale = edge.toDouble() / max(info.size.width, info.size.height)
        if (scale < 1) decoder.setTargetSize(
            (info.size.width * scale).roundToInt().coerceAtLeast(1),
            (info.size.height * scale).roundToInt().coerceAtLeast(1)
        )
    }

    private fun decode(data: ByteArray, configure: (ImageDecoder, ImageDecoder.ImageInfo) -> Unit): Bitmap? = try {
        ImageDecoder.decodeBitmap(ImageDecoder.createSource(ByteBuffer.wrap(data))) { decoder, info, _ ->
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            // A photo cut short still shows what it has.
            decoder.setOnPartialImageListener { true }
            configure(decoder, info)
        }
    } catch (_: IOException) {
        null
    }

    // ─── Saving anew ──────────────────────────────────────────────────

    /**
     * Full size, turned upright, in the source's own colour space, which the
     * encoder describes with a profile. Transparent and uncompressed pictures
     * become PNG, which loses nothing; the rest become JPEG.
     */
    private fun recompress(source: ByteArray): ByteArray {
        val bitmap = decode(source) { decoder, info ->
            // HDR transfer curves have no place in an 8-bit file.
            val curve = (info.colorSpace as? ColorSpace.Rgb)?.transferParameters
            if (info.colorSpace?.isWideGamut == true && curve == null) {
                decoder.setTargetColorSpace(ColorSpace.get(ColorSpace.Named.DISPLAY_P3))
            }
        } ?: throw Unreadable()
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) bitmap.gainmap = null
            val isUncompressed = source.size > 2 && source[0] == 'B'.code.toByte() && source[1] == 'M'.code.toByte()
            val format = if (bitmap.hasAlpha() || isUncompressed) Bitmap.CompressFormat.PNG else Bitmap.CompressFormat.JPEG
            return ByteArrayOutputStream().use { out ->
                if (!bitmap.compress(format, RECOMPRESSION_QUALITY, out)) throw NotClean()
                out.toByteArray()
            }
        } finally {
            bitmap.recycle()
        }
    }
}
