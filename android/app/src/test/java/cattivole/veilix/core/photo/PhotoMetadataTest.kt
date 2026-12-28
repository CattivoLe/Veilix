package cattivole.veilix.core.photo

import cattivole.veilix.core.MiniPngDecoder
import cattivole.veilix.core.TestImages
import cattivole.veilix.core.format.Payload
import cattivole.veilix.core.photo.PhotoFindings.Other
import cattivole.veilix.core.stego.CompressionAlgorithm
import cattivole.veilix.core.stego.EncryptionAlgorithm
import cattivole.veilix.core.stego.StegoOptions
import cattivole.veilix.core.stego.SteganographyService
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDateTime
import java.util.Random

class PhotoMetadataTest {

    // ─── What's found ─────────────────────────────────────────────────

    @Test
    fun `real containers show place, date, camera and the rest`() {
        for (name in TestPhotos.FILES) {
            val found = PhotoMetadata.inspect(TestPhotos.file(name))
            assertTrue(name, found.hasLocation)
            assertEquals(name, 55.7558, found.coordinates!!.latitude, 1e-3)
            assertEquals(name, 37.6173, found.coordinates!!.longitude, 1e-3)
            assertEquals(name, LocalDateTime.of(2026, 12, 12, 14, 3), found.date)
            assertEquals(name, "Google Pixel 8", found.device)
            assertTrue(name, found.other.containsAll(setOf(Other.AUTHOR, Other.CAPTION, Other.SOFTWARE, Other.TECHNICAL)))
            assertFalse(name, PhotoMetadata.isClean(TestPhotos.file(name)))
        }
    }

    @Test
    fun `south and west are negative`() {
        val found = PhotoMetadata.inspect(jpegWithExif(
            gps = listOf(
                TestPhotos.text(1, "S"), TestPhotos.rationals(2, 33 to 1, 51 to 1, 36 to 1),
                TestPhotos.text(3, "W"), TestPhotos.rationals(4, 151 to 1, 12 to 1, 0 to 1)
            )
        ))
        assertEquals(-33.86, found.coordinates!!.latitude, 1e-6)
        assertEquals(-151.2, found.coordinates!!.longitude, 1e-6)
    }

    @Test
    fun `a location blanked by Android is reported as withheld, not found`() {
        val zero = 0 to 0
        val found = PhotoMetadata.inspect(jpegWithExif(
            gps = listOf(TestPhotos.rationals(2, zero, zero, zero), TestPhotos.rationals(4, zero, zero, zero))
        ))
        assertFalse(found.hasLocation)
        assertTrue(found.isLocationWithheld)
        assertFalse(found.isEmpty)
    }

    @Test
    fun `blank dates and texts aren't findings`() {
        val found = PhotoMetadata.inspect(jpegWithExif(
            main = listOf(TestPhotos.text(0x010E, "        "), TestPhotos.text(0x0132, "    :  :     :  :  "))
        ))
        assertTrue(found.isEmpty)
    }

    @Test
    fun `maker's name isn't repeated`() {
        val found = PhotoMetadata.inspect(jpegWithExif(
            main = listOf(TestPhotos.text(0x010F, "Canon"), TestPhotos.text(0x0110, "Canon EOS R6"))
        ))
        assertEquals("Canon EOS R6", found.device)
    }

    @Test
    fun `the video of a motion photo is found and cut off`() {
        val still = TestPhotos.cleanJpeg()
        val motion = still + ByteArray(16) + TestPhotos.ascii("\u0000\u0000\u0000\u0018ftypmp42") + ByteArray(4000)
        assertTrue(Other.VIDEO in PhotoMetadata.inspect(motion).other)
        assertArrayEquals(still, PhotoMetadata.strip(motion))
    }

    @Test
    fun `an HDR layer is noticed`() {
        val xmp = TestPhotos.ascii("http://ns.adobe.com/xap/1.0/\u0000<x hdrgm:Version=\"1.0\"/>")
        assertTrue(PhotoMetadata.inspect(TestPhotos.jpegWith(TestPhotos.segment(0xE1, xmp))).hasHdrLayer)
        assertFalse(PhotoMetadata.inspect(TestPhotos.file("photo.jpg")).hasHdrLayer)
    }

    // ─── What's left ──────────────────────────────────────────────────

    @Test
    fun `nothing but picture, colour and orientation is left`() {
        for (name in TestPhotos.FILES) {
            val clean = PhotoMetadata.strip(TestPhotos.file(name))
            assertNotNull(name, clean)
            assertTrue(name, PhotoMetadata.isClean(clean!!))
            assertTrue(name, PhotoMetadata.inspect(clean).isEmpty)
            assertEquals(name, PhotoFormat.sniff(TestPhotos.file(name)), PhotoFormat.sniff(clean))
            // Doing it again changes nothing.
            assertArrayEquals(name, clean, PhotoMetadata.strip(clean))
            // No text of ours anywhere in the file, whatever the readers think.
            for (secret in listOf("Google", "Pixel", "HDR+", "2026", "Test Author", "A c", "Moscow", "xmpmeta", "8BIM")) {
                assertEquals("$name: $secret", -1, clean.indexOfAscii(secret))
            }
        }
    }

    @Test
    fun `the colour profile stays`() {
        for (name in TestPhotos.FILES) {
            val clean = PhotoMetadata.strip(TestPhotos.file(name))!!
            when (PhotoFormat.sniff(clean)) {
                PhotoFormat.PNG -> {
                    assertTrue(name, clean.indexOfAscii("iCCP") > 0)
                    assertTrue(name, clean.indexOfAscii("cICP") > 0)
                }
                else -> assertTrue(name, clean.indexOfAscii("acsp") > 0)
            }
        }
    }

    @Test
    fun `a turned JPEG, PNG and WebP keep one EXIF tag`() {
        for (name in listOf("photo.jpg", "photo.png", "photo.webp")) {
            val clean = PhotoMetadata.strip(TestPhotos.file(name))!!
            assertTrue(name, clean.indexOfAscii(String(OrientationExif.block(6), Charsets.ISO_8859_1)) > 0)
        }
    }

    @Test
    fun `an unturned photo keeps no EXIF at all`() {
        val upright = jpegWithExif(main = listOf(TestPhotos.short(0x0112, 1), TestPhotos.text(0x010F, "Maker")))
        assertEquals(-1, PhotoMetadata.strip(upright)!!.indexOfAscii("Exif"))
    }

    @Test
    fun `HEIC keeps turning as a property and drops EXIF`() {
        for (name in listOf("photo.heic", "tiled.heic", "photo.avif")) {
            val clean = PhotoMetadata.strip(TestPhotos.file(name))!!
            assertTrue(name, clean.indexOfAscii("irot") > 0)
            assertEquals(name, -1, clean.indexOfAscii("Exif"))
            assertEquals(name, -1, clean.indexOfAscii("thmb"))
        }
    }

    @Test
    fun `compressed JPEG data isn't touched`() {
        val source = TestPhotos.file("photo.jpg")
        assertArrayEquals(TestPhotos.jpegPicture(source), TestPhotos.jpegPicture(PhotoMetadata.strip(source)!!))
    }

    @Test
    fun `unknown JPEG parts, comments and thumbnails go`() {
        val dirty = TestPhotos.jpegWith(
            TestPhotos.segment(0xE0, TestPhotos.ascii("JFXX\u0000\u0010thumb")),
            TestPhotos.segment(0xE5, TestPhotos.ascii("something new")),
            TestPhotos.segment(0xE2, TestPhotos.ascii("ICC_PROFILE\u0000\u0001\u0001not a profile")),
            TestPhotos.segment(0xFE, TestPhotos.ascii("a comment"))
        )
        val clean = PhotoMetadata.strip(dirty)!!
        for (text in listOf("JFXX", "something", "not a profile", "comment")) assertEquals(text, -1, clean.indexOfAscii(text))
        assertTrue(PhotoMetadata.isClean(clean))
    }

    @Test
    fun `PNG text and time go, including EXIF packed as text`() {
        val exif = TestPhotos.ascii("Exif\u0000\u0000") + TestPhotos.exif(listOf(TestPhotos.text(0x010F, "Maker")), gpsAt(10, 20))
        val hex = exif.joinToString("") { "%02x".format(it) }.chunked(72).joinToString("\n")
        val dirty = TestPhotos.pngWith(
            plainPng(),
            TestPhotos.chunk("tEXt", TestPhotos.ascii("Author\u0000Somebody")),
            TestPhotos.chunk("tEXt", TestPhotos.ascii("Raw profile type exif\u0000\nexif\n   ${exif.size}\n$hex\n")),
            TestPhotos.chunk("tIME", byteArrayOf(0x07, 0xEA.toByte(), 12, 24, 9, 30, 0)),
            TestPhotos.chunk("prVt", TestPhotos.ascii("private"))
        )
        val found = PhotoMetadata.inspect(dirty)
        assertEquals(10.0, found.coordinates!!.latitude, 1e-6)
        assertEquals(LocalDateTime.of(2026, 12, 24, 9, 30), found.date)
        assertTrue(found.other.containsAll(setOf(Other.AUTHOR, Other.TECHNICAL)))
        assertArrayEquals(plainPng(), PhotoMetadata.strip(dirty))
    }

    @Test
    fun `data after the end of the picture goes`() {
        for (source in listOf(TestPhotos.cleanJpeg(), plainPng(), TestPhotos.gif(withComment = false))) {
            val dirty = source + TestPhotos.ascii("trailing secret")
            assertFalse(PhotoMetadata.isClean(dirty))
            assertArrayEquals(source, PhotoMetadata.strip(dirty))
        }
    }

    @Test
    fun `GIF loses its comment and keeps its frames`() {
        val dirty = TestPhotos.gif(withComment = true)
        assertTrue(Other.CAPTION in PhotoMetadata.inspect(dirty).other)
        assertArrayEquals(TestPhotos.gif(withComment = false), PhotoMetadata.strip(dirty))
    }

    @Test
    fun `a message hidden in a PNG survives cleaning`() {
        val options = StegoOptions(EncryptionAlgorithm.AES_GCM, CompressionAlgorithm.NONE, "correct horse")
        val pixels = TestImages.noise()
        val encoded = SteganographyService.encode(Payload.Text("still here"), pixels, 128, 128, options)
        val dirty = TestPhotos.pngWith(
            TestImages.encodePng(encoded, 128, 128),
            TestPhotos.chunk("tEXt", TestPhotos.ascii("Software\u0000Editor"))
        )
        val clean = MiniPngDecoder.decode(PhotoMetadata.strip(dirty)!!.inputStream())
        assertEquals(
            Payload.Text("still here"),
            SteganographyService.decode(clean.pixels, clean.width, clean.height, "correct horse")
        )
    }

    // ─── Hostile input ────────────────────────────────────────────────

    @Test
    fun `lossy WebP is told from lossless in both layouts`() {
        fun webp(vararg chunks: String): ByteArray {
            val body = chunks.fold(ByteArray(0)) { all, name -> all + TestPhotos.ascii(name) + byteArrayOf(10, 0, 0, 0) + ByteArray(10) }
            return TestPhotos.ascii("RIFF") + byteArrayOf((body.size + 4).toByte(), 0, 0, 0) + TestPhotos.ascii("WEBP") + body
        }
        assertTrue(WebpContainer.isLossyPicture(TestPhotos.file("photo.webp")))
        assertTrue(WebpContainer.isLossyPicture(webp("VP8 ")))
        assertTrue(WebpContainer.isLossyPicture(webp("VP8X", "ALPH", "VP8 ", "EXIF")))
        assertFalse(WebpContainer.isLossyPicture(webp("VP8L")))
        assertFalse(WebpContainer.isLossyPicture(webp("VP8X", "VP8L", "EXIF")))
        assertFalse(WebpContainer.isLossyPicture(plainPng()))
        assertFalse(WebpContainer.isLossyPicture(ByteArray(0)))
    }

    @Test
    fun `damaged files never crash, and a repacked one is always clean`() {
        val random = Random(42)
        for (name in TestPhotos.FILES) {
            val source = TestPhotos.file(name)
            repeat(1500) { round ->
                val damaged = if (round % 3 == 0) source.copyOf(random.nextInt(source.size)) else source.copyOf().also { bytes ->
                    // Structure sits at the front, so that's where most damage goes.
                    val reach = if (round % 3 == 1) minOf(700, bytes.size) else bytes.size
                    repeat(1 + random.nextInt(6)) { bytes[random.nextInt(reach)] = random.nextInt(256).toByte() }
                }
                PhotoMetadata.inspect(damaged)
                PhotoMetadata.strip(damaged)?.let { assertTrue("$name, round $round", PhotoMetadata.isClean(it)) }
            }
        }
    }

    @Test
    fun `other formats aren't called clean`() {
        val bmp = TestPhotos.ascii("BM") + ByteArray(100)
        assertNull(PhotoMetadata.strip(bmp))
        assertFalse(PhotoMetadata.isClean(bmp))
        assertNull(PhotoMetadata.strip(ByteArray(0)))
        // A RAW photo is EXIF from the first byte, so it can still be described.
        val raw = TestPhotos.exif(listOf(TestPhotos.text(0x010F, "Maker")), gpsAt(10, 20))
        assertTrue(PhotoMetadata.inspect(raw).hasLocation)
        assertNull(PhotoMetadata.strip(raw))
    }

    // ─── Helpers ──────────────────────────────────────────────────────

    private fun plainPng() = TestImages.encodePng(TestImages.noise(8, 8), 8, 8)

    private fun gpsAt(latitude: Int, longitude: Int) = listOf(
        TestPhotos.text(1, "N"), TestPhotos.rationals(2, latitude to 1, 0 to 1, 0 to 1),
        TestPhotos.text(3, "E"), TestPhotos.rationals(4, longitude to 1, 0 to 1, 0 to 1)
    )

    private fun jpegWithExif(main: List<TestPhotos.Tag> = emptyList(), gps: List<TestPhotos.Tag> = emptyList()) =
        TestPhotos.jpegWith(
            TestPhotos.segment(0xE1, TestPhotos.ascii("Exif\u0000\u0000") + TestPhotos.exif(main, gps)),
            base = PhotoMetadata.strip(TestPhotos.file("photo.jpg"))!!.let { clean ->
                // Without the orientation tag of the sample, so ours is the only EXIF.
                val at = clean.indexOfAscii("Exif") - 4
                clean.copyOf(at) + clean.copyOfRange(at + 2 + clean.u16be(at + 2), clean.size)
            }
        )
}
