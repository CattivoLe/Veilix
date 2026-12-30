package cattivole.veilix.core.contacts

import cattivole.veilix.core.stego.ContactKeys
import cattivole.veilix.core.stego.StegoSecret
import java.text.BreakIterator
import java.text.Normalizer
import java.util.Base64
import java.util.Locale

/** Someone keys were exchanged with. */
class Contact(val id: String, val name: String, val keys: ContactKeys) {
    fun renamed(name: String) = Contact(id, name, keys)
}

object ContactName {
    const val MAX_LENGTH = 40

    /** The name as it will be stored, or null if there's nothing usable in it. */
    fun normalized(raw: String): String? {
        val clean = StringBuilder()
        raw.codePoints().forEach { cp -> if (!isUnwanted(cp)) clean.appendCodePoint(cp) }
        val name = Normalizer.normalize(clean, Normalizer.Form.NFC).trim()
        return name.takeIf { it.isNotEmpty() && lengthOf(it) <= MAX_LENGTH }
    }

    fun isTaken(name: String, contacts: List<Contact>, exceptId: String? = null): Boolean =
        contacts.any { it.id != exceptId && folded(it.name) == folded(name) }

    /** Upper and then lower case, so that `ß`, `SS` and `ss` are the same name. */
    private fun folded(name: String) = name.uppercase(Locale.ROOT).lowercase(Locale.ROOT)

    /** Control characters, and marks that turn text around on the screen. */
    private fun isUnwanted(cp: Int): Boolean = when (Character.getType(cp).toByte()) {
        Character.CONTROL, Character.LINE_SEPARATOR, Character.PARAGRAPH_SEPARATOR, Character.SURROGATE -> true
        else -> cp in 0x202A..0x202E || cp in 0x2066..0x2069 || cp == 0x200E || cp == 0x200F
    }

    /** As people count: "й" or a flag is one, however many code points it takes. */
    private fun lengthOf(name: String): Int {
        val boundaries = BreakIterator.getCharacterInstance(Locale.ROOT)
        boundaries.setText(name)
        var count = 0
        while (boundaries.next() != BreakIterator.DONE) count++
        return count
    }
}

/** The contacts record: `{"v":1,"contacts":[{"id","name","send","receive"}]}`. */
object ContactRecord {
    const val MAX_CONTACTS = 100
    private const val VERSION = 1L

    /** Written by a later version. It must not be overwritten. */
    class NewerVersion : Exception()
    class Malformed : Exception()

    fun encode(contacts: List<Contact>): ByteArray {
        val base64 = Base64.getEncoder()
        val items = contacts.joinToString(",") { contact ->
            "{\"id\":${Json.quote(contact.id)}," +
                "\"name\":${Json.quote(contact.name)}," +
                "\"send\":\"${base64.encodeToString(contact.keys.send)}\"," +
                "\"receive\":\"${base64.encodeToString(contact.keys.receive)}\"}"
        }
        return "{\"v\":$VERSION,\"contacts\":[$items]}".toByteArray(Charsets.UTF_8)
    }

    fun decode(data: ByteArray): List<Contact> {
        val root = try {
            Json.parse(String(data, Charsets.UTF_8)) as? Map<*, *>
        } catch (_: Json.SyntaxError) {
            null
        } ?: throw Malformed()
        if (root["v"] != VERSION) throw if (root["v"] is Long) NewerVersion() else Malformed()
        val items = root["contacts"] as? List<*> ?: throw Malformed()
        return items.map { item ->
            val fields = item as? Map<*, *> ?: throw Malformed()
            fun text(name: String) = fields[name] as? String ?: throw Malformed()
            Contact(text("id"), text("name"), ContactKeys(key(text("send")), key(text("receive"))))
        }
    }

    private fun key(text: String): ByteArray {
        val bytes = try {
            Base64.getDecoder().decode(text)
        } catch (_: IllegalArgumentException) {
            throw Malformed()
        }
        if (bytes.size != StegoSecret.ContactKey.SIZE) throw Malformed()
        return bytes
    }
}
