package cattivole.veilix.ui.image

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.Matrix
import android.media.ExifInterface
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import cattivole.veilix.core.bitmap.BitmapPixels
import cattivole.veilix.core.bitmap.RgbaBuffer
import cattivole.veilix.core.format.Payload
import cattivole.veilix.core.stego.CompressionAlgorithm
import cattivole.veilix.core.stego.EncryptionAlgorithm
import cattivole.veilix.core.stego.SteganographyService
import cattivole.veilix.core.stego.StegoOptions
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.math.abs
import kotlin.random.Random

/** Which way up the picked picture opens, and that lossless ones aren't touched. */
@RunWith(AndroidJUnit4::class)
class CarrierDecoderTest {

    /** The samples are stored 160×120 with a note to turn them clockwise. */
    @Test
    fun turnedPhotosOpenUpright() {
        // The JPEG as stored, turned here by hand: the same picture is in every sample.
        val upright = quarters(turned(raw(sample("photo.jpg")), ExifInterface.ORIENTATION_ROTATE_90))
        for (name in listOf("photo.jpg", "photo.heic", "tiled.heic", "photo.webp")) {
            val bitmap = CarrierDecoder.decode(sample(name))!!
            assertTrue("$name: ${bitmap.width}×${bitmap.height}", bitmap.height > bitmap.width)
            quarters(bitmap).zip(upright).forEachIndexed { i, (actual, expected) -> assertClose("$name, quarter $i", expected, actual) }
        }
    }

    @Test
    fun everyOrientationIsFollowed() {
        val file = File(InstrumentationRegistry.getInstrumentation().targetContext.cacheDir, "turned.jpg")
        try {
            for (orientation in 1..8) {
                file.writeBytes(sample("photo.jpg"))
                ExifInterface(file.path).apply {
                    setAttribute(ExifInterface.TAG_ORIENTATION, orientation.toString())
                    saveAttributes()
                }
                val data = file.readBytes()
                val expected = turned(raw(data), orientation)
                val actual = CarrierDecoder.decode(data)!!
                assertEquals("$orientation", expected.width to expected.height, actual.width to actual.height)
                quarters(actual).zip(quarters(expected)).forEachIndexed { i, (a, e) -> assertClose("$orientation, quarter $i", e, a) }
            }
        } finally {
            file.delete()
        }
    }

    @Test
    fun losslessPicturesKeepTheirPixelsInPlace() {
        // Both carry a note to turn them, and neither may be turned.
        for ((name, data) in listOf("photo.png" to sample("photo.png"), "lossless WebP" to turnedLosslessWebp())) {
            val before = raw(data)
            val after = CarrierDecoder.decode(data)!!
            assertTrue(name, after.width > after.height)
            assertTrue(name, before.sameAs(after))
            assertEquals(name, before.colorSpace, after.colorSpace)
        }
    }

    /** The whole way of a portrait shot: open, hide, export, open again, read. */
    @Test
    fun aMessageInATurnedPhotoIsExportedUprightAndRead() {
        for (name in listOf("photo.jpg", "photo.heic", "photo.webp")) {
            val photo = CarrierDecoder.decode(sample(name))!!
            val rgba = BitmapPixels.toRgba(BitmapPixels.prepareCarrier(photo, null))
            val options = StegoOptions(EncryptionAlgorithm.AES_GCM, CompressionAlgorithm.ZLIB, "password", null)
            val out = SteganographyService.encode(Payload.Text("Привет"), rgba.pixels, rgba.width, rgba.height, options)
            val png = ByteArrayOutputStream().also {
                BitmapPixels.fromRgba(RgbaBuffer(out, rgba.width, rgba.height)).compress(Bitmap.CompressFormat.PNG, 100, it)
            }.toByteArray()

            val reopened = CarrierDecoder.decode(png)!!
            assertEquals(name, photo.width to photo.height, reopened.width to reopened.height)
            assertTrue(name, reopened.height > reopened.width)
            val read = BitmapPixels.toRgba(reopened)
            assertEquals(name, Payload.Text("Привет"), SteganographyService.decode(read.pixels, read.width, read.height, "password"))
        }
    }

    @Test
    fun brokenFiles() {
        assertNull(CarrierDecoder.decode(ByteArray(0)))
        assertNull(CarrierDecoder.decode("just text".toByteArray()))
        assertNull(CarrierDecoder.decode(sample("photo.jpg").copyOf(20)))
    }

    private fun sample(name: String): ByteArray =
        InstrumentationRegistry.getInstrumentation().context.assets.open("photos/$name").use { it.readBytes() }

    /** Pixels as stored, orientation ignored. */
    private fun raw(data: ByteArray): Bitmap = BitmapFactory.decodeByteArray(data, 0, data.size)

    private fun turned(bitmap: Bitmap, orientation: Int): Bitmap {
        val matrix = Matrix().apply {
            when (orientation) {
                ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> setScale(-1f, 1f)
                ExifInterface.ORIENTATION_ROTATE_180 -> setRotate(180f)
                ExifInterface.ORIENTATION_FLIP_VERTICAL -> setScale(1f, -1f)
                ExifInterface.ORIENTATION_TRANSPOSE -> { setRotate(90f); postScale(-1f, 1f) }
                ExifInterface.ORIENTATION_ROTATE_90 -> setRotate(90f)
                ExifInterface.ORIENTATION_TRANSVERSE -> { setRotate(-90f); postScale(-1f, 1f) }
                ExifInterface.ORIENTATION_ROTATE_270 -> setRotate(-90f)
            }
        }
        return Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, false)
    }

    private fun quarters(bitmap: Bitmap): List<Int> = listOf(1 to 1, 3 to 1, 1 to 3, 3 to 3)
        .map { (x, y) -> bitmap.getPixel(bitmap.width * x / 4, bitmap.height * y / 4) }

    private fun assertClose(message: String, expected: Int, actual: Int) {
        val difference = maxOf(
            abs(Color.red(expected) - Color.red(actual)),
            abs(Color.green(expected) - Color.green(actual)),
            abs(Color.blue(expected) - Color.blue(actual))
        )
        assertTrue("$message: off by $difference", difference <= 12)
    }

    /** 32×24 of noise in the extended layout, with a note to turn it. */
    private fun turnedLosslessWebp(): ByteArray {
        val random = Random(7)
        val bitmap = Bitmap.createBitmap(32, 24, Bitmap.Config.ARGB_8888)
        for (y in 0 until 24) for (x in 0 until 32) bitmap.setPixel(x, y, random.nextInt() or (0xFF shl 24))
        val file = File(InstrumentationRegistry.getInstrumentation().targetContext.cacheDir, "lossless.webp")
        try {
            file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.WEBP_LOSSLESS, 100, it) }
            ExifInterface(file.path).apply {
                setAttribute(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_ROTATE_90.toString())
                saveAttributes()
            }
            assertEquals(ExifInterface.ORIENTATION_ROTATE_90, ExifInterface(file.path).getAttributeInt(ExifInterface.TAG_ORIENTATION, 0))
            return file.readBytes()
        } finally {
            file.delete()
        }
    }
}
