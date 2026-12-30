package cattivole.veilix.contacts

import cattivole.veilix.core.contacts.Contact
import cattivole.veilix.core.contacts.ContactRecord
import cattivole.veilix.data.ContactStore
import cattivole.veilix.data.DirectoryFiles
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.io.IOException

class ContactStoreTest {
    @get:Rule val folder = TemporaryFolder()

    private val files = FakeFiles()
    private val hash = CountingHash()
    private val dataKey get() = ByteArray(32) { 5 }
    private val wrapped = ByteArray(60) { 9 }

    private fun record(vararg names: String) =
        ContactRecord.encode(names.map { Contact(it, it, PairingVectors.initiator()) })

    private fun saved(vararg names: String, password: String? = null) = ContactStore(files, hash).apply {
        start(dataKey, wrapped)
        if (password == null) save(record(*names)) else setPassword(password, record(*names))
    }

    @Test fun saved_contacts_come_back() {
        saved("Маша", "Миша")
        val store = ContactStore(files, hash)
        assertTrue(store.exists)
        assertArrayEquals(wrapped, store.wrappedKey())
        assertEquals(listOf("Маша", "Миша"), store.open(dataKey)!!.map { it.name })
        assertFalse(store.hasPassword)
    }

    @Test fun the_file_shows_neither_names_nor_how_many() {
        saved("Маша")
        val one = files.stored[ContactStore.FILE]!!
        assertFalse(String(one, Charsets.UTF_8).contains("Маша"))
        saved()
        val none = files.stored[ContactStore.FILE]!!
        saved(*Array(100) { "Контакт $it" })
        val hundred = files.stored[ContactStore.FILE]!!
        saved("Маша", password = "long enough")
        val withPassword = files.stored[ContactStore.FILE]!!
        assertEquals(setOf(one.size), setOf(none.size, hundred.size, withPassword.size))
    }

    @Test fun every_save_uses_a_new_nonce() {
        val store = saved("a")
        val first = files.stored[ContactStore.FILE]!!
        store.save(record("a"))
        val second = files.stored[ContactStore.FILE]!!
        val nonceAt = 2 + wrapped.size
        assertFalse(first.copyOfRange(nonceAt, nonceAt + 12).contentEquals(second.copyOfRange(nonceAt, nonceAt + 12)))
    }

    @Test fun a_password_is_needed_on_top_of_the_owner() {     // AC-19
        saved("Маша", password = "contacts pw")
        val store = ContactStore(files, hash)
        assertNull("the owner's key alone isn't enough", store.open(dataKey))
        assertFalse(store.canSave)
        assertNull(store.openWithPassword("wrong"))
        assertFalse(store.canSave)
        assertEquals("Маша", store.openWithPassword("contacts pw")!!.single().name)
        assertTrue(store.canSave)
        assertTrue(store.isPassword("contacts pw"))
        assertFalse(store.isPassword("wrong"))

        // The password survives later saves, and goes when turned off.
        store.save(record("Маша", "Миша"))
        assertNull(ContactStore(files, hash).open(dataKey))
        store.setPassword(null, record("Маша"))
        assertEquals(1, ContactStore(files, hash).open(dataKey)!!.size)
    }

    @Test fun a_wrong_or_damaged_key_opens_nothing() {
        saved("Маша")
        val store = ContactStore(files, hash)
        assertThrows(ContactStore.Unreadable::class.java) { store.open(ByteArray(32)) }
        assertFalse(store.canSave)
        files.stored[ContactStore.FILE] = byteArrayOf(1)
        assertThrows(ContactStore.Unreadable::class.java) { store.wrappedKey() }
    }

    @Test fun a_newer_file_is_left_alone() {
        val store = ContactStore(files, hash)
        store.start(dataKey, wrapped)
        store.save("""{"v":2,"groups":[]}""".toByteArray())
        val written = files.stored[ContactStore.FILE]!!
        val reopened = ContactStore(files, hash)
        assertThrows(ContactRecord.NewerVersion::class.java) { reopened.open(dataKey) }
        assertFalse(reopened.canSave)
        assertThrows(ContactStore.Unreadable::class.java) { reopened.save(record()) }
        assertArrayEquals(written, files.stored[ContactStore.FILE])

        files.stored[ContactStore.FILE] = byteArrayOf(2, 0, 0)
        assertThrows(ContactRecord.NewerVersion::class.java) { reopened.wrappedKey() }
    }

    @Test fun locking_wipes_the_data_key() {
        val key = dataKey
        val store = ContactStore(files, hash)
        store.start(key, wrapped)
        store.lock()
        assertTrue(key.all { it == 0.toByte() })
        assertFalse(store.canSave)
    }

    @Test fun a_failed_save_keeps_the_previous_file() {
        val store = saved("Маша")
        files.beforeChange = { throw IOException() }
        assertThrows(IOException::class.java) { store.save(record()) }
        files.beforeChange = {}
        assertEquals(1, ContactStore(files, hash).open(dataKey)!!.size)
    }

    // ─── Real files ───────────────────────────────────────────────────────

    @Test fun files_are_replaced_whole_and_dont_tell_when() {
        val dir = File(folder.root, "contacts")
        val real = DirectoryFiles(dir)
        assertNull(real.read("a"))
        real.write("a", byteArrayOf(1))
        real.write("a", byteArrayOf(2, 3))
        assertArrayEquals(byteArrayOf(2, 3), real.read("a"))
        assertEquals("no drafts left", listOf("a"), dir.list()!!.toList())
        assertEquals(315_532_800_000L, File(dir, "a").lastModified())
        real.delete("a")
        real.delete("a")
        assertFalse(real.exists("a"))
        assertEquals(315_532_800_000L, dir.lastModified())
    }
}
