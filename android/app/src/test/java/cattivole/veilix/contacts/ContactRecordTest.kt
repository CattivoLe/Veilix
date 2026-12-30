package cattivole.veilix.contacts

import cattivole.veilix.core.contacts.Contact
import cattivole.veilix.core.contacts.ContactName
import cattivole.veilix.core.contacts.ContactRecord
import org.junit.Assert.*
import org.junit.Test
import java.util.Base64

class ContactRecordTest {
    private fun contact(name: String, id: String = "id-$name") = Contact(id, name, PairingVectors.initiator())

    @Test fun round_trip() {
        val names = listOf("Маша", "O\"Neil \\ co", "山田", "👩‍👩‍👧", "a/b<c>")
        val back = ContactRecord.decode(ContactRecord.encode(names.map { contact(it) }))
        assertEquals(names, back.map { it.name })
        assertEquals("id-Маша", back[0].id)
        assertArrayEquals(PairingVectors.TO_RESPONDER, back[0].keys.send)
        assertArrayEquals(PairingVectors.TO_INITIATOR, back[0].keys.receive)
        assertTrue(ContactRecord.decode(ContactRecord.encode(emptyList())).isEmpty())
    }

    @Test fun record_has_the_agreed_shape() {
        val base64 = Base64.getEncoder()
        assertEquals(
            """{"v":1,"contacts":[{"id":"1","name":"Маша",""" +
                """"send":"${base64.encodeToString(PairingVectors.TO_RESPONDER)}",""" +
                """"receive":"${base64.encodeToString(PairingVectors.TO_INITIATOR)}"}]}""",
            String(ContactRecord.encode(listOf(contact("Маша", id = "1"))))
        )
    }

    @Test fun unknown_fields_and_spacing_are_accepted() {
        val key = Base64.getEncoder().encodeToString(ByteArray(32))
        val json = """ { "extra" : [1, -2.5e3, true, false, null, {"a":"\u041c\n"}] , "v" : 1,
            "contacts" : [ { "id":"1", "note":"x", "name":"\u041c\u0430", "send":"$key", "receive":"$key" } ] } """
        assertEquals("Ма", ContactRecord.decode(json.toByteArray()).single().name)
    }

    @Test(expected = ContactRecord.NewerVersion::class)
    fun a_newer_record_is_recognised() {
        ContactRecord.decode("""{"v":2,"people":[]}""".toByteArray())
    }

    @Test fun damaged_records_are_refused() {
        val key = Base64.getEncoder().encodeToString(ByteArray(31))
        val bad = listOf(
            "", "[]", "{", "{}", """{"v":"1","contacts":[]}""", """{"v":1}""", """{"v":1,"contacts":[]}x""",
            """{"v":1,"contacts":[1]}""", """{"v":1,"contacts":[{"id":"1","name":"a","send":"$key","receive":"$key"}]}""",
            """{"v":1,"contacts":[{"id":"1","name":"a","send":"!","receive":"!"}]}""", "[".repeat(10_000)
        )
        for (text in bad) {
            try {
                ContactRecord.decode(text.toByteArray())
                fail("accepted: ${text.take(40)}")
            } catch (_: ContactRecord.Malformed) { /* expected */ }
        }
    }

    // ─── Names ────────────────────────────────────────────────────────────

    @Test fun names_are_cleaned_up() {
        assertEquals("Маша", ContactName.normalized("  Маша\n"))
        assertEquals("ab", ContactName.normalized("a\u0000\u202Eb"))
        assertEquals("й", ContactName.normalized("и\u0306"))
        for (empty in listOf("", "   ", "\n\t", "\u202E")) assertNull(ContactName.normalized(empty))
    }

    @Test fun names_are_up_to_forty_characters() {
        assertNotNull(ContactName.normalized("я".repeat(40)))
        assertNull(ContactName.normalized("я".repeat(41)))
        // One character for a person, two code units in memory.
        assertNotNull(ContactName.normalized("😀".repeat(40)))
        assertNull(ContactName.normalized("😀".repeat(41)))
    }

    @Test fun names_dont_repeat_whatever_the_case() {
        val list = listOf(contact("Маша"), contact("Straße"))
        assertTrue(ContactName.isTaken("МАША", list))
        assertTrue(ContactName.isTaken("strasse", list))
        assertFalse(ContactName.isTaken("Миша", list))
        assertFalse(ContactName.isTaken("маша", list, exceptId = "id-Маша"))
    }
}
