package cattivole.veilix.contacts

import cattivole.veilix.core.crypto.ContactPairing
import cattivole.veilix.core.crypto.ContactPairing.Message
import cattivole.veilix.core.crypto.P256
import cattivole.veilix.core.crypto.PairingSession
import cattivole.veilix.core.crypto.PairingSession.Phase
import cattivole.veilix.core.crypto.PairingSession.Problem
import org.junit.Assert.*
import org.junit.Test

class ContactPairingTest {
    private var now = 1_000L
    private fun session() = PairingSession(clock = { now })

    // ─── Control values (AC-2) ────────────────────────────────────────────

    @Test fun offer_and_answer_match_the_control_values() {
        val offer = ContactPairing.offer(PairingVectors.initiatorKey.publicPoint)
        assertEquals(67, offer.size)
        assertEquals(PairingVectors.OFFER_QR, ContactPairing.qrText(offer))
        val answer = ContactPairing.answer(offer, PairingVectors.responderKey.publicPoint)
        assertEquals(83, answer.size)
        assertEquals(PairingVectors.ANSWER_QR, ContactPairing.qrText(answer))
    }

    @Test fun shared_secret_keys_and_code_match_the_control_values() {
        val shared = PairingVectors.initiatorKey.sharedSecret(PairingVectors.answer.publicPoint)
        assertArrayEquals(PairingVectors.SHARED, shared)
        assertArrayEquals(shared, PairingVectors.responderKey.sharedSecret(PairingVectors.offer.publicPoint))

        val transcript = ContactPairing.transcript(PairingVectors.offer.bytes, PairingVectors.answer.bytes)
        assertArrayEquals(PairingVectors.TRANSCRIPT, transcript)

        val keys = ContactPairing.deriveKeys(shared, transcript, ContactPairing.Role.INITIATOR)
        assertArrayEquals(PairingVectors.TO_RESPONDER, keys.send)
        assertArrayEquals(PairingVectors.TO_INITIATOR, keys.receive)

        assertEquals(PairingVectors.CODE, ContactPairing.code(transcript))
        assertEquals("3341 0804 0832", ContactPairing.grouped(PairingVectors.CODE))
    }

    @Test fun sessions_reproduce_the_control_values() {
        val initiator = PairingSession({ now }, { PairingVectors.initiatorKey })
        val responderKeys = ArrayDeque(listOf(P256.generate(), PairingVectors.responderKey))
        val responder = PairingSession({ now }, { responderKeys.removeFirst() })
        assertEquals(PairingVectors.OFFER_QR, initiator.qrText)
        assertNull(responder.accept(initiator.qrText!!))
        assertEquals(PairingVectors.ANSWER_QR, responder.qrText)
        assertNull(initiator.accept(responder.qrText!!))
        assertArrayEquals(PairingVectors.TO_RESPONDER, initiator.keys!!.send)
        assertArrayEquals(PairingVectors.TO_INITIATOR, responder.keys!!.send)
    }

    // ─── Exchange ─────────────────────────────────────────────────────────

    @Test fun both_sides_get_mirrored_keys_and_one_code() {
        val a = session()
        val b = session()
        assertNull(b.accept(a.qrText!!))
        assertEquals(Phase.ANSWERED, b.phase)
        assertNull(a.accept(b.qrText!!))
        assertEquals(Phase.COMPLETE, a.phase)
        assertNull("nothing left to show", a.qrText)

        assertArrayEquals(a.keys!!.send, b.keys!!.receive)
        assertArrayEquals(a.keys!!.receive, b.keys!!.send)
        assertFalse(a.keys!!.send.contentEquals(a.keys!!.receive))
        val code = ContactPairing.code(a.transcript!!)
        assertEquals(code, ContactPairing.code(b.transcript!!))
        assertEquals(12, code.length)
    }

    /** Someone in the middle shows each phone a code of their own. */
    @Test fun a_swapped_key_changes_the_code() {
        val a = session()
        val b = session()
        val middleToB = session()
        val middleToA = session()
        assertNull(middleToA.accept(a.qrText!!))
        assertNull(a.accept(middleToA.qrText!!))
        assertNull(b.accept(middleToB.qrText!!))
        assertNotEquals(ContactPairing.code(a.transcript!!), ContactPairing.code(b.transcript!!))
    }

    @Test fun every_scan_of_an_offer_makes_a_new_key() {       // AC-7
        val a = session()
        val b = session()
        b.accept(a.qrText!!)
        val first = b.qrText
        val firstKeys = b.keys!!
        assertNull(b.accept(a.qrText!!))
        assertNotEquals(first, b.qrText)
        assertTrue("the previous keys are wiped", firstKeys.send.all { it == 0.toByte() })
    }

    // ─── Lifetime (AC-7) ──────────────────────────────────────────────────

    @Test fun an_offer_lives_five_minutes_and_is_replaced_with_a_new_key() {
        val a = session()
        val first = a.qrText
        now += 5 * 60_000 - 1
        assertEquals(1L, a.millisUntilExpiry())
        assertFalse(a.refreshIfExpired())
        assertEquals(first, a.qrText)
        now += 1
        assertTrue(a.refreshIfExpired())
        assertNotEquals(first, a.qrText)
        assertEquals(5 * 60_000L, a.millisUntilExpiry())
    }

    @Test fun an_answer_to_an_expired_offer_is_refused() {     // AC-5
        val a = session()
        val b = session()
        b.accept(a.qrText!!)
        now += 5 * 60_000
        val expired = a.qrText
        assertEquals(Problem.OTHER_OFFER, a.accept(b.qrText!!))
        assertNull(a.keys)
        assertEquals(Phase.OFFERING, a.phase)
        assertNotEquals("the old offer isn't shown again", expired, a.qrText)
        // Nor after the replacement.
        assertEquals(Problem.OTHER_OFFER, a.accept(b.qrText!!))
    }

    @Test fun an_answer_just_in_time_is_taken() {
        val a = session()
        val b = session()
        b.accept(a.qrText!!)
        now += 5 * 60_000 - 1
        assertNull(a.accept(b.qrText!!))
    }

    // ─── What is refused (AC-5) ───────────────────────────────────────────

    @Test fun own_codes_are_refused() {
        val a = session()
        assertEquals(Problem.OWN, a.accept(a.qrText!!))
        val b = session()
        val ownOffer = b.qrText!!
        b.accept(a.qrText!!)
        assertEquals(Problem.OWN, b.accept(b.qrText!!))
        assertEquals(Problem.OWN, b.accept(ownOffer))
        assertEquals(Phase.ANSWERED, b.phase)
    }

    @Test fun an_answer_to_someone_elses_offer_is_refused() {
        val a = session()
        val other = session()
        val b = session()
        b.accept(other.qrText!!)
        val shown = a.qrText
        assertEquals(Problem.OTHER_OFFER, a.accept(b.qrText!!))
        assertNull(a.keys)
        assertEquals(shown, a.qrText)
    }

    @Test fun phones_that_answered_each_other_are_told_so() {
        val a = session()
        val b = session()
        val offerA = a.qrText!!
        val offerB = b.qrText!!
        assertNull(a.accept(offerB))
        assertNull(b.accept(offerA))
        val answerB = b.qrText!!
        assertEquals(Problem.BOTH_ANSWERED, a.accept(answerB))
        // Back to the start, with nothing kept of the failed exchange.
        assertEquals(Phase.OFFERING, a.phase)
        assertNull(a.keys)
        assertNotEquals(offerA, a.qrText)
        // And from there it works.
        assertNull(b.accept(a.qrText!!))
        assertNull(a.accept(b.qrText!!))
    }

    @Test fun bad_codes_are_refused_without_a_crash() {
        val offer = PairingVectors.offer.bytes
        val answer = PairingVectors.answer.bytes
        fun changed(bytes: ByteArray, at: Int, value: Int) = bytes.copyOf().also { it[at] = value.toByte() }
        fun qr(bytes: ByteArray) = ContactPairing.qrText(bytes)

        val foreign = mapOf(
            "empty" to "",
            "a link" to "https://veilixlab.com",
            "only the prefix" to "VEILIX:",
            "prefix in lower case" to PairingVectors.OFFER_QR.lowercase(),
            "not base64" to "VEILIX:!!!!",
            "padded" to PairingVectors.OFFER_QR + "==",
            "space at the end" to PairingVectors.OFFER_QR + " ",
            "stray bits at the end" to PairingVectors.OFFER_QR.dropLast(1) + "R",
            "version 0" to qr(changed(offer, 0, 0)),
            "only the version" to qr(byteArrayOf(1)),
            "unknown type" to qr(changed(offer, 1, 3)),
            "short offer" to qr(offer.copyOf(66)),
            "long offer" to qr(offer.copyOf(68)),
            "short answer" to qr(answer.copyOf(82)),
            "long answer" to qr(answer.copyOf(84)),
            "answer marked as an offer" to qr(changed(answer, 1, 1)),
            "compressed point" to qr(changed(offer, 2, 2)),
            "offer off the curve" to qr(changed(offer, 66, offer[66] + 1)),
            "answer off the curve" to qr(changed(answer, 82, answer[82] + 1)),
            "zero point" to qr(byteArrayOf(1, 1, 4) + ByteArray(64)),
            "coordinates over the field" to qr(byteArrayOf(1, 1, 4) + ByteArray(64) { -1 })
        )
        for ((name, text) in foreign) {
            val session = session()
            assertEquals(name, Problem.FOREIGN, session.accept(text))
            assertEquals(name, Phase.OFFERING, session.phase)
            assertNull(name, session.keys)
        }
        assertEquals(Problem.NEWER, session().accept(qr(changed(offer, 0, 2))))
        assertEquals(Problem.NEWER, session().accept(qr(byteArrayOf(-1, 9, 9))))
    }

    @Test fun curve_check_accepts_real_keys() {
        repeat(20) { assertTrue(P256.isOnCurve(P256.generate().publicPoint)) }
        assertTrue(ContactPairing.parse(PairingVectors.OFFER_QR) is Message.Offer)
    }

    @Test fun discard_wipes_the_keys() {
        val a = session()
        val b = session()
        b.accept(a.qrText!!)
        val keys = b.keys!!
        b.discard()
        assertTrue((keys.send + keys.receive).all { it == 0.toByte() })
        assertNull(b.keys)
        assertNull(b.qrText)
        assertNotNull(b.accept(a.qrText!!))
    }
}
