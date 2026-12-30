package cattivole.veilix.contacts

import cattivole.veilix.core.MiniPngDecoder
import cattivole.veilix.core.TestImages
import cattivole.veilix.core.crypto.CryptoService
import cattivole.veilix.core.format.Payload
import cattivole.veilix.core.stego.CompressionAlgorithm
import cattivole.veilix.core.stego.ContactDirection
import cattivole.veilix.core.stego.ContactKeys
import cattivole.veilix.core.stego.EncryptionAlgorithm
import cattivole.veilix.core.stego.StealthFormat
import cattivole.veilix.core.stego.StegoError
import cattivole.veilix.core.stego.StegoOptions
import cattivole.veilix.core.stego.StegoSecret
import cattivole.veilix.core.stego.SteganographyService
import org.junit.Assert.*
import org.junit.Test
import java.io.File

/** Format v4 closed with a contact's key instead of a password. */
class ContactFormatTest {
    private val w = 160
    private val h = 120
    private val ciphers = listOf(EncryptionAlgorithm.AES_GCM, EncryptionAlgorithm.CHACHA_POLY)

    private fun embed(
        payload: Payload,
        key: ByteArray,
        encryption: EncryptionAlgorithm = EncryptionAlgorithm.AES_GCM,
        compression: CompressionAlgorithm = CompressionAlgorithm.ZLIB,
        width: Int = w,
        height: Int = h
    ) = SteganographyService.encode(
        payload, TestImages.noise(width, height), width, height,
        StegoOptions(encryption, compression, StegoSecret.ContactKey(key), null)
    )

    private fun read(pixels: ByteArray, contacts: List<ContactKeys>, width: Int = w, height: Int = h) =
        SteganographyService.decodeForContacts(pixels, width, height, contacts)

    private fun stranger() = ContactKeys(CryptoService.randomBytes(32), CryptoService.randomBytes(32))

    @Test fun derived_keys_match_the_control_values() {        // AC-2
        val secret = StegoSecret.ContactKey(PairingVectors.TO_RESPONDER)
        val salt = ByteArray(16) { it.toByte() }
        assertArrayEquals(PairingVectors.MASTER, StealthFormat.deriveMaster(secret, salt))
        val keys = StealthFormat.deriveKeys(secret, salt)
        assertArrayEquals(PairingVectors.META, keys.meta)
        assertArrayEquals(PairingVectors.BODY, keys.body)
        assertArrayEquals(PairingVectors.POSITIONS, keys.positions)
    }

    @Test fun both_directions_with_both_ciphers() {            // AC-3, AC-15
        val initiator = PairingVectors.initiator()
        val responder = PairingVectors.responder()
        for (cipher in ciphers) {
            for ((sender, recipient) in listOf(initiator to responder, responder to initiator)) {
                val image = embed(Payload.Text("привет, $cipher"), sender.send, cipher)

                val received = read(image, listOf(stranger(), recipient, stranger()))
                assertEquals("привет, $cipher", (received.decoded.payload as Payload.Text).text)
                assertEquals(1, received.contactIndex)
                assertEquals(ContactDirection.FROM_CONTACT, received.direction)
                assertEquals(cipher, received.decoded.encryption)

                // The sender can open their own picture too.
                val own = read(image, listOf(stranger(), stranger(), sender))
                assertEquals("привет, $cipher", (own.decoded.payload as Payload.Text).text)
                assertEquals(2, own.contactIndex)
                assertEquals(ContactDirection.TO_CONTACT, own.direction)
            }
        }
    }

    @Test fun a_large_body_reads_after_many_failed_keys() {
        val data = ByteArray(5_000) { (it * 7).toByte() }
        val keys = stranger()
        val image = embed(Payload.File("a.bin", data), keys.send, compression = CompressionAlgorithm.NONE)
        val result = read(image, List(99) { stranger() } + keys)
        assertArrayEquals(data, (result.decoded.payload as Payload.File).data)
        assertEquals(99, result.contactIndex)
    }

    @Test fun every_failure_looks_the_same() {                 // AC-4
        val contacts = List(3) { stranger() }
        val withPassword = SteganographyService.encode(
            Payload.Text("secret"), TestImages.noise(w, h), w, h,
            StegoOptions(EncryptionAlgorithm.AES_GCM, CompressionAlgorithm.ZLIB, "password", null)
        )
        val images = mapOf(
            "someone else's" to embed(Payload.Text("x"), CryptoService.randomBytes(32)),
            "clean" to TestImages.noise(w, h),
            "with a password" to withPassword
        )
        for ((name, image) in images) for (list in listOf(contacts, emptyList())) {
            try {
                read(image, list)
                fail("$name: expected an error")
            } catch (e: StegoError) {
                assertEquals(name, StegoError.WrongPasswordOrCorrupted, e)
            }
        }
        // An old image with a readable header and a password as well.
        val old = TestImages.png("v3-aes.png")
        try {
            read(old.pixels, contacts, old.width, old.height)
            fail("expected an error")
        } catch (e: StegoError) {
            assertEquals(StegoError.WrongPasswordOrCorrupted, e)
        }
    }

    @Test fun nothing_in_the_image_tells_a_contact_from_a_password() {
        val probe = SteganographyService.probe(embed(Payload.Text("x"), CryptoService.randomBytes(32)), w, h)
        assertFalse(probe.hasHiddenData)
        assertNull(probe.encryption)
    }

    @Test fun an_unprotected_image_opens_without_naming_anyone() {
        val image = SteganographyService.encode(
            Payload.Text("open"), TestImages.noise(w, h), w, h,
            StegoOptions(EncryptionAlgorithm.NONE, CompressionAlgorithm.ZLIB, "", null)
        )
        val result = read(image, listOf(stranger()))
        assertEquals("open", (result.decoded.payload as Payload.Text).text)
        assertNull(result.contactIndex)
        assertNull(result.direction)
    }

    @Test fun a_damaged_body_is_refused() {
        val keys = stranger()
        val image = embed(Payload.File("x", ByteArray(4_000) { it.toByte() }), keys.send, compression = CompressionAlgorithm.NONE)
        for (i in image.indices step 400) if (i % 4 != 3) image[i] = (image[i].toInt() xor 1).toByte()
        try {
            read(image, listOf(keys))
            fail("expected an error")
        } catch (e: StegoError) {
            assertEquals(StegoError.WrongPasswordOrCorrupted, e)
        }
    }

    /** AC-17 is about a real phone; this only catches work done per contact by mistake. */
    @Test fun a_hundred_contacts_on_a_large_image_are_quick() {
        val side = 4096
        val image = TestImages.noise(side, 3072)
        val contacts = List(100) { stranger() }
        val started = System.nanoTime()
        try { read(image, contacts, side, 3072); fail() } catch (_: StegoError.WrongPasswordOrCorrupted) {}
        val ms = (System.nanoTime() - started) / 1_000_000
        println("100 contacts on 4096×3072: $ms ms")
        assertTrue("took $ms ms", ms < 2_000)
    }

    // ─── iOS test vectors (AC-3) ──────────────────────────────────────────

    @Test fun decodes_ios_contact_aes() {
        val image = TestImages.png("v4-contact-aes.png")
        val result = read(image.pixels, listOf(stranger(), PairingVectors.responder()), image.width, image.height)
        assertEquals("v4 contact from iOS", (result.decoded.payload as Payload.Text).text)
        assertEquals(EncryptionAlgorithm.AES_GCM, result.decoded.encryption)
        assertEquals(1, result.contactIndex)
        assertEquals(ContactDirection.FROM_CONTACT, result.direction)
    }

    @Test fun decodes_ios_contact_chacha_file() {
        val image = TestImages.png("v4-contact-chacha.png")
        val result = read(image.pixels, listOf(PairingVectors.responder()), image.width, image.height)
        val file = result.decoded.payload as Payload.File
        assertEquals("доклад.txt", file.name)
        assertEquals("v4 contact file", String(file.data))
        assertEquals(EncryptionAlgorithm.CHACHA_POLY, result.decoded.encryption)
    }

    // ─── For the iOS side ─────────────────────────────────────────────────

    /** Images for the iOS decoder, from the responder. They go to app/build/ios-check. */
    @Test fun writes_contact_images_for_ios_check() {
        val dir = File("build/ios-check").apply { mkdirs() }
        val width = 240
        val height = 200
        val aes = embed(
            Payload.Text("v4 contact from Android"), PairingVectors.TO_INITIATOR,
            EncryptionAlgorithm.AES_GCM, CompressionAlgorithm.ZLIB, width, height
        )
        val chacha = embed(
            Payload.File("доклад.txt", "v4 contact file".toByteArray()), PairingVectors.TO_INITIATOR,
            EncryptionAlgorithm.CHACHA_POLY, CompressionAlgorithm.NONE, width, height
        )
        File(dir, "contact-aes.png").writeBytes(TestImages.encodePng(aes, width, height))
        File(dir, "contact-chacha.png").writeBytes(TestImages.encodePng(chacha, width, height))

        // Read back from the files, as the initiator would.
        val initiator = listOf(PairingVectors.initiator())
        val text = File(dir, "contact-aes.png").inputStream().use(MiniPngDecoder::decode)
            .let { read(it.pixels, initiator, it.width, it.height) }
        assertEquals("v4 contact from Android", (text.decoded.payload as Payload.Text).text)
        assertEquals(ContactDirection.FROM_CONTACT, text.direction)
        val file = File(dir, "contact-chacha.png").inputStream().use(MiniPngDecoder::decode)
            .let { read(it.pixels, initiator, it.width, it.height).decoded.payload as Payload.File }
        assertEquals("доклад.txt", file.name)
        assertEquals("v4 contact file", String(file.data))
    }
}
