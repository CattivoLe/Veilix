package cattivole.veilix.contacts

import cattivole.veilix.R
import cattivole.veilix.core.TestImages
import cattivole.veilix.core.crypto.PairingSession
import cattivole.veilix.core.format.Payload
import cattivole.veilix.core.stego.CompressionAlgorithm
import cattivole.veilix.core.stego.ContactDirection
import cattivole.veilix.core.stego.EncryptionAlgorithm
import cattivole.veilix.core.stego.StegoError
import cattivole.veilix.core.stego.StegoOptions
import cattivole.veilix.core.stego.StegoSecret
import cattivole.veilix.core.stego.SteganographyService
import cattivole.veilix.data.ContactStore
import cattivole.veilix.ui.contacts.ContactsModel
import cattivole.veilix.ui.contacts.ContactsModel.Access
import cattivole.veilix.ui.contacts.ContactsModel.Screen
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.*
import org.junit.Test

class ContactsModelTest {
    private val world = ContactsWorld()
    private val runs = ArrayList<ContactsWorld.Run>()
    private fun launchApp() = world.Run().also { runs += it }
    private val app = launchApp()
    private val model = app.model

    @After fun stop() = runs.forEach { it.scope.cancel() }

    // ─── Opening and locking (AC-8, AC-9) ─────────────────────────────────

    @Test fun nothing_is_shown_until_the_owner_confirms() {
        model.showList()
        app.pair("Маша")
        model.close()
        assertTrue(model.contacts.isEmpty())

        world.ownerKey.confirms = false
        model.showList()
        assertEquals(Access.CLOSED, model.access)
        assertEquals(R.string.contacts_locked, model.notice)
        assertTrue(model.contacts.isEmpty())

        world.ownerKey.confirms = true
        model.unlock()
        assertEquals(listOf("Маша"), model.contacts.map { it.name })
        assertNull(model.notice)
    }

    @Test fun without_a_screen_lock_nothing_is_saved() {
        world.ownerKey.isAvailable = false
        model.showList()
        assertEquals(Access.NEEDS_SCREEN_LOCK, model.access)
        assertEquals(R.string.contacts_need_lock, model.notice)
        model.startPairing()
        assertEquals(Screen.LIST, model.screen)
        assertFalse(world.files.exists(ContactStore.FILE))

        world.ownerKey.isAvailable = true
        model.unlock()
        assertEquals(Access.OPEN, model.access)
    }

    @Test fun going_to_the_background_locks_at_once() {
        model.showList()
        app.pair("Маша")
        val contact = model.contacts.single()
        model.select(contact)
        model.onBackground()
        assertEquals(Access.CLOSED, model.access)
        assertNull(model.selected)
        assertNull(model.screen)
        assertTrue(model.contacts.isEmpty())
        assertFalse(app.store.canSave)
        assertTrue((contact.keys.send + contact.keys.receive).all { it == 0.toByte() })
    }

    @Test fun the_confirmation_screen_doesnt_count_as_background() {
        val answer = CompletableDeferred<Boolean>()
        world.ownerKey.pending = answer
        model.showList()
        model.onBackground()
        model.onForeground()
        answer.complete(true)
        assertEquals(Access.OPEN, model.access)
        assertEquals(Screen.LIST, model.screen)
    }

    @Test fun a_lost_key_erases_the_contacts_and_says_why() {
        model.showList()
        app.pair("Маша")
        model.close()
        world.ownerKey.key = null
        model.showList()
        assertEquals(R.string.contacts_lost, model.notice)
        assertFalse(world.files.exists(ContactStore.FILE))
        model.unlock()
        assertEquals(Access.OPEN, model.access)
        assertTrue(model.contacts.isEmpty())
    }

    @Test fun a_newer_file_asks_for_an_update_and_stays() {
        world.files.stored[ContactStore.FILE] = byteArrayOf(7, 0, 0)
        model.showList()
        assertEquals(R.string.contacts_newer, model.notice)
        assertEquals(Access.CLOSED, model.access)
        assertArrayEquals(byteArrayOf(7, 0, 0), world.files.stored[ContactStore.FILE])
    }

    // ─── Exchange (AC-6) ──────────────────────────────────────────────────

    private fun scanOffer(other: PairingSession = PairingSession({ world.now })) {
        model.showList()
        model.startPairing()
        model.pairing.openScanner()
        model.pairing.onScanned(other.qrText!!)
    }

    @Test fun a_contact_is_saved_only_after_the_codes_match_and_a_name() {
        val other = PairingSession({ world.now })
        scanOffer(other)
        assertEquals(12, model.pairing.code!!.length)
        model.savePaired("Маша")
        assertTrue("codes not confirmed", model.contacts.isEmpty())

        model.pairing.codesMatch()
        model.savePaired("   ")
        assertTrue("no name", model.contacts.isEmpty())
        assertFalse(world.files.exists(ContactStore.FILE))

        assertNull(other.accept(app.lastQr()))
        model.savePaired(" Маша ")
        val contact = model.contacts.single()
        assertEquals("Маша", contact.name)
        assertArrayEquals(other.keys!!.send, contact.keys.receive)
        assertArrayEquals(other.keys!!.receive, contact.keys.send)
        assertEquals(Screen.LIST, model.screen)
        assertNull("the exchange is over", model.pairing.code)

        val restarted = launchApp()
        restarted.model.showList()
        assertArrayEquals(contact.keys.send, restarted.model.contacts.single().keys.send)
    }

    @Test fun codes_that_differ_discard_the_exchange() {
        scanOffer()
        model.pairing.codesDiffer()
        assertEquals(R.string.pair_discarded, model.pairing.problem)
        assertDiscarded()
        model.startPairing()
        assertNotNull(model.pairing.qr)
    }

    @Test fun leaving_the_screen_discards_the_exchange() {
        scanOffer()
        model.pairing.codesMatch()
        model.back()
        assertDiscarded()
        assertEquals(Screen.LIST, model.screen)
    }

    @Test fun going_to_the_background_discards_the_exchange() {
        scanOffer()
        model.pairing.codesMatch()
        model.onBackground()
        assertDiscarded()
    }

    private fun assertDiscarded() {
        assertEquals(PairingSession.Phase.DISCARDED, model.pairing.phase)
        assertNull(model.pairing.code)
        assertNull(model.pairing.qr)
        assertNull(model.pairing.confirmedKeys())
        model.savePaired("Маша")
        assertTrue(model.contacts.isEmpty())
        assertFalse(world.files.exists(ContactStore.FILE))
    }

    /** The first save needs a new key, so the owner is asked in the middle of an exchange. */
    @Test fun the_exchange_survives_the_confirmation_of_the_first_save() {
        scanOffer()
        model.pairing.codesMatch()
        val answer = CompletableDeferred<Boolean>()
        world.ownerKey.pending = answer
        model.savePaired("Маша")
        model.onBackground()
        model.onForeground()
        answer.complete(true)
        assertEquals("Маша", model.contacts.single().name)
    }

    @Test fun a_failed_save_changes_nothing_and_can_be_repeated() {
        scanOffer()
        model.pairing.codesMatch()
        world.files.beforeChange = world.failing("write ${ContactStore.FILE}")
        model.savePaired("Маша")
        assertEquals(R.string.contacts_failed, model.notice)
        assertTrue(model.contacts.isEmpty())
        world.files.beforeChange = {}
        model.savePaired("Маша")
        assertEquals(1, model.contacts.size)
        assertTrue(model.contacts.single().keys.send.any { it != 0.toByte() })
    }

    @Test fun an_expired_offer_is_replaced_on_screen() {       // AC-7
        model.showList()
        model.startPairing()
        val first = app.lastQr()
        world.now += 5 * 60_000
        model.pairing.refresh()
        assertNotEquals(first, app.lastQr())
    }

    // ─── The list (AC-10) ─────────────────────────────────────────────────

    @Test fun deleting_erases_both_keys() {
        model.showList()
        app.pair("Маша")
        app.pair("Миша")
        val contact = model.contacts.first()
        model.delete(contact)
        assertEquals(listOf("Миша"), model.contacts.map { it.name })
        assertTrue((contact.keys.send + contact.keys.receive).all { it == 0.toByte() })
        model.close()
        model.showList()
        assertEquals(listOf("Миша"), model.contacts.map { it.name })
    }

    @Test fun names_are_unique_and_can_be_changed() {
        model.showList()
        app.pair("Маша")
        app.pair("маша")
        assertEquals(1, model.contacts.size)
        assertEquals(R.string.contact_name_taken, model.nameProblem("МАША"))
        model.back()
        val contact = model.contacts.single()
        model.rename(contact, "Мария")
        assertEquals("Мария", model.contacts.single().name)
        model.rename(model.contacts.single(), "мария")
        assertEquals("мария", model.contacts.single().name)
    }

    @Test fun no_more_than_a_hundred_contacts() {
        model.showList()
        app.pair("0")
        val many = List(100) { cattivole.veilix.core.contacts.Contact("$it", "c$it", PairingVectors.initiator()) }
        app.store.save(cattivole.veilix.core.contacts.ContactRecord.encode(many))
        model.close()
        model.showList()
        model.startPairing()
        assertEquals(R.string.contact_limit, model.notice)
        assertEquals(Screen.LIST, model.screen)
    }

    // ─── Images (AC-4, AC-11, AC-15) ──────────────────────────────────────

    private fun image(key: ByteArray) = ContactsModel.ReadableImage(
        SteganographyService.encode(
            Payload.Text("привет"), TestImages.noise(), 128, 128,
            StegoOptions(EncryptionAlgorithm.AES_GCM, CompressionAlgorithm.ZLIB, StegoSecret.ContactKey(key), null)
        ), 128, 128
    )

    @Test fun a_message_is_signed_with_who_and_which_way() = runBlocking {
        model.showList()
        app.pair("Миша")
        val other = app.pair("Маша")
        val incoming = model.read { image(other.keys!!.send) }
        assertEquals("Маша", incoming.name)
        assertEquals(ContactDirection.FROM_CONTACT, incoming.direction)
        val own = model.read { image(model.contacts.last().keys.send) }
        assertEquals("Маша", own.name)
        assertEquals(ContactDirection.TO_CONTACT, own.direction)
        assertTrue("the list keeps its keys", model.contacts.last().keys.send.any { it != 0.toByte() })
    }

    @Test fun a_failed_reading_leaves_no_trace() = runBlocking {
        model.showList()
        app.pair("Маша")
        val before = world.files.stored.mapValues { it.value.copyOf() }
        repeat(6) {
            try {
                model.read { image(ByteArray(32) { 3 }) }
                fail("expected an error")
            } catch (_: StegoError.WrongPasswordOrCorrupted) { /* expected */ }
        }
        assertTrue(world.log.isUntouched)
        assertEquals(before.keys, world.files.stored.keys)
        for ((name, data) in before) assertArrayEquals(data, world.files.stored[name])
    }
}
