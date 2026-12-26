package cattivole.veilix.ui.image

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.ImageDecoder
import android.media.ExifInterface
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import cattivole.veilix.core.photo.PhotoFormat
import cattivole.veilix.core.photo.PhotoMetadata
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.ByteArrayInputStream
import java.nio.ByteBuffer
import kotlin.math.abs

/** Cleaning with the system's own decoders. Needs a device: `./gradlew connectedDebugAndroidTest`. */
@RunWith(AndroidJUnit4::class)
class PhotoCleanerTest {

    @Test
    fun photosAreRepackedWithoutRecompression() {
        for (name in listOf("photo.jpg", "photo.png", "photo.heic", "tiled.heic", "photo.webp")) {
            val source = sample(name)
            val cleaned = PhotoCleaner.clean(source)
            assertFalse(name, cleaned.isRecompressed)
            assertEquals(name, PhotoFormat.sniff(source), cleaned.format)
            assertNoMetadata(name, cleaned.data)

            val before = decode(source)
            val after = decode(cleaned.data)
            assertTrue("$name: pixels", before.sameAs(after))
            assertEquals(name, before.colorSpace, after.colorSpace)
            assertTrue("$name: wide colour", after.colorSpace!!.isWideGamut)
            // Stored lying on its side, shown upright. Android doesn't turn PNG, cleaned or not.
            if (name != "photo.png") assertTrue("$name: turned", after.height > after.width)
        }
    }

    @Test
    fun savingAnewKeepsSizeTurnAndColour() {
        for (name in listOf("photo.heic", "photo.jpg")) {
            val source = sample(name)
            val cleaned = PhotoCleaner.saveAnew(source)
            assertTrue(name, cleaned.isRecompressed)
            assertEquals(name, PhotoFormat.JPEG, cleaned.format)
            assertNoMetadata(name, cleaned.data)

            val before = decode(source)
            val after = decode(cleaned.data)
            assertEquals(name, before.width to before.height, after.width to after.height)
            assertTrue("$name: wide colour", after.colorSpace!!.isWideGamut)
            for ((x, y) in listOf(20 to 20, 100 to 20, 20 to 140, 100 to 140)) {
                assertClose("$name at $x,$y", before.getPixel(x, y), after.getPixel(x, y))
            }
        }
    }

    @Test
    fun uncompressedPictureBecomesPngWithTheSamePixels() {
        val source = bmp()
        val cleaned = PhotoCleaner.clean(source)
        assertTrue(cleaned.isRecompressed)
        assertEquals(PhotoFormat.PNG, cleaned.format)
        assertTrue(PhotoMetadata.isClean(cleaned.data))
        val before = decode(source)
        val after = decode(cleaned.data)
        for (y in 0 until 4) for (x in 0 until 4) assertEquals(before.getPixel(x, y), after.getPixel(x, y))
    }

    @Test
    fun theSystemReaderStillSeesTheOriginalsData() {
        // Guards the check itself: it must be able to say no.
        assertFalse(PhotoCleaner.isClean(sample("photo.jpg")))
        assertEquals("Google", ExifInterface(ByteArrayInputStream(sample("photo.jpg"))).getAttribute(ExifInterface.TAG_MAKE))
    }

    @Test
    fun notAPictureIsRefused() {
        assertThrows(PhotoCleaner.Unreadable::class.java) { PhotoCleaner.clean("just text".toByteArray()) }
        assertThrows(PhotoCleaner.Unreadable::class.java) { PhotoCleaner.clean(ByteArray(0)) }
    }

    private fun sample(name: String): ByteArray =
        InstrumentationRegistry.getInstrumentation().context.assets.open("photos/$name").use { it.readBytes() }

    private fun assertNoMetadata(name: String, data: ByteArray) {
        assertTrue(name, PhotoMetadata.isClean(data))
        val exif = ExifInterface(ByteArrayInputStream(data))
        assertFalse(name, exif.getLatLong(FloatArray(2)))
        assertFalse(name, exif.hasThumbnail())
        for (tag in listOf(ExifInterface.TAG_MAKE, ExifInterface.TAG_MODEL, ExifInterface.TAG_DATETIME, ExifInterface.TAG_XMP)) {
            assertNull("$name: $tag", exif.getAttribute(tag))
        }
    }

    private fun decode(data: ByteArray): Bitmap =
        ImageDecoder.decodeBitmap(ImageDecoder.createSource(ByteBuffer.wrap(data))) { decoder, _, _ ->
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
        }

    private fun assertClose(message: String, expected: Int, actual: Int) {
        val difference = maxOf(
            abs(Color.red(expected) - Color.red(actual)),
            abs(Color.green(expected) - Color.green(actual)),
            abs(Color.blue(expected) - Color.blue(actual))
        )
        assertTrue("$message: off by $difference", difference <= 6)
    }

    /** 4×4, 24 bits per pixel, every pixel different. */
    private fun bmp(): ByteArray {
        val pixels = ByteArray(4 * 4 * 3) { (it * 5).toByte() }
        return ByteBuffer.allocate(54 + pixels.size).order(java.nio.ByteOrder.LITTLE_ENDIAN)
            .put("BM".toByteArray()).putInt(54 + pixels.size).putInt(0).putInt(54)
            .putInt(40).putInt(4).putInt(4).putShort(1).putShort(24).putInt(0).putInt(pixels.size)
            .putInt(2835).putInt(2835).putInt(0).putInt(0)
            .put(pixels).array()
    }
}
