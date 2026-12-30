package cattivole.veilix.contacts

import cattivole.veilix.R
import cattivole.veilix.core.crypto.SlowHash
import cattivole.veilix.data.ContactStore
import cattivole.veilix.data.DuressGuard
import cattivole.veilix.ui.contacts.ContactsModel.Access
import cattivole.veilix.ui.contacts.ProtectionModel.Form
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.*
import org.junit.Test
import java.io.IOException

class DuressGuardTest {
    private companion object {
        const val OPEN = "contacts password"
        const val WIPE = "wipe password"
        const val WRONG = "neither of them"
    }

    private val world = ContactsWorld()
    private val runs = ArrayList<ContactsWorld.Run>()
    private fun launchApp() = world.Run().also { runs += it }

    @After fun stop() = runs.forEach { it.scope.cancel() }

    /** One contact and both passwords, with the app closed since. */
    private fun protectedApp(withWipe: Boolean = true): ContactsWorld.Run {
        val app = launchApp()
        app.model.showList()
        app.pair("Маша")
        app.setContactsPassword(OPEN)
        if (withWipe) app.setWipePassword(WIPE)
        app.model.close()
        return app
    }

    private fun assertErased() {
        assertEquals(setOf(DuressGuard.VERIFIER), world.files.stored.keys)
        assertNull(world.ownerKey.key)
        assertTrue(world.log.isUntouched)
    }

    // ─── Setting up (AC-18) ───────────────────────────────────────────────

    @Test fun passwords_are_long_enough_repeated_and_different() {
        val app = launchApp()
        val protection = app.model.protection
        app.model.showList()
        app.model.showProtection()

        protection.openForm(Form.WIPE_PASSWORD)
        assertNull("only together with a contacts password", protection.form)

        protection.openForm(Form.CONTACTS_PASSWORD)
        protection.submit("1234567", "1234567")
        assertEquals(R.string.duress_too_short, protection.formProblem)
        protection.submit("12345678", "12345679")
        assertEquals(R.string.duress_not_matching, protection.formProblem)
        assertFalse(world.files.exists(ContactStore.FILE))
        // Works without a single contact.
        protection.submit(OPEN, OPEN)
        assertNull(protection.form)
        assertTrue(protection.hasContactsPassword)

        protection.openForm(Form.WIPE_PASSWORD)
        protection.submit(OPEN, OPEN)
        assertEquals(R.string.duress_same, protection.formProblem)
        protection.submit(WIPE, WIPE)
        assertNull(protection.form)

        protection.openForm(Form.CONTACTS_PASSWORD)
        protection.submit(WIPE, WIPE)
        assertEquals(R.string.duress_same, protection.formProblem)
        assertTrue(app.store.isPassword(OPEN))
    }

    @Test fun turning_the_contacts_password_off_drops_the_wipe_password() {
        val app = protectedApp()
        app.model.showList()
        app.model.submitPassword(OPEN)
        app.model.showProtection()
        app.model.protection.turnOff()
        assertFalse(app.model.protection.hasContactsPassword)
        assertFalse(app.guard.matches(WIPE))
        app.model.close()
        app.model.showList()
        assertEquals(1, app.model.contacts.size)
    }

    // ─── Opening (AC-19) ──────────────────────────────────────────────────

    @Test fun the_owner_alone_doesnt_open_the_contacts() {
        val app = protectedApp()
        app.model.showList()
        assertEquals(Access.NEEDS_PASSWORD, app.model.access)
        assertTrue(app.model.contacts.isEmpty())
        app.model.submitPassword(WRONG)
        assertEquals(Access.NEEDS_PASSWORD, app.model.access)
        assertEquals(R.string.contacts_wrong_password, app.model.notice)
        app.model.submitPassword(OPEN)
        assertEquals("Маша", app.model.contacts.single().name)
        assertTrue(world.log.isUntouched)
    }

    @Test fun mistakes_make_the_wait_grow() {
        val app = protectedApp()
        app.model.showList()
        repeat(2) { app.model.submitPassword(WRONG) }
        assertEquals(0L, app.model.passwordLockedUntilMs)
        app.model.submitPassword(WRONG)
        assertEquals(world.now + 30_000, app.model.passwordLockedUntilMs)

        // The right password gets the same answer until the wait is over.
        app.model.submitPassword(OPEN)
        assertEquals(Access.NEEDS_PASSWORD, app.model.access)
        assertEquals(R.string.contacts_wrong_password, app.model.notice)
        assertEquals("not counted while waiting", 3, world.log.failures)

        // A restart doesn't help.
        val restarted = launchApp()
        restarted.model.showList()
        restarted.model.submitPassword(OPEN)
        assertEquals(Access.NEEDS_PASSWORD, restarted.model.access)

        world.now += 30_001
        restarted.model.submitPassword(OPEN)
        assertEquals(Access.OPEN, restarted.model.access)
    }

    @Test fun a_forgotten_password_can_be_got_rid_of_with_the_contacts() {
        val app = protectedApp()
        app.model.showList()
        app.model.eraseContacts()
        assertErased()
        assertEquals(Access.OPEN, app.model.access)
        assertFalse(app.guard.matches(WIPE))
        assertEquals("only the contacts were asked about", 0, world.secretsCleared)
    }

    // ─── Wiping (AC-20, AC-21, AC-22) ─────────────────────────────────────

    @Test fun the_wipe_password_works_in_the_contacts_prompt() {
        val app = protectedApp()
        app.model.showList()
        app.model.submitPassword(WIPE)
        assertErased()
        assertEquals(1, world.secretsCleared)
        assertTrue(world.otherFilesDeleted > 0)
        assertFalse(app.guard.matches(WIPE))
        assertFalse(app.guard.matches(OPEN))
    }

    @Test fun it_works_during_the_wait_too() {
        val app = protectedApp()
        app.model.showList()
        repeat(5) { app.model.submitPassword(WRONG) }
        assertTrue(app.attempts.isLocked)
        app.model.submitPassword(WIPE)
        assertErased()
        assertEquals(Access.OPEN, app.model.access)
    }

    /** After a wipe the contacts look and behave as if they had never been used. */
    @Test fun the_answer_in_the_prompt_is_an_empty_list() {
        val app = protectedApp()
        app.model.showList()
        app.model.submitPassword(WIPE)
        val fresh = ContactsWorld()
        val untouched = fresh.Run().also { runs += it }
        untouched.model.showList()

        for (model in listOf(app.model, untouched.model)) {
            assertEquals(Access.OPEN, model.access)
            assertEquals(untouched.model.screen, model.screen)
            assertTrue(model.contacts.isEmpty())
            assertNull(model.notice)
            assertEquals(0L, model.passwordLockedUntilMs)
            model.showProtection()
            model.protection.refresh()
            assertFalse(model.protection.hasContactsPassword)
            model.back()
        }
        assertEquals(fresh.files.stored.keys, world.files.stored.keys)

        // Including how often the owner is asked when the next contact is saved.
        val asked = world.ownerKey.prompts
        val askedFresh = fresh.ownerKey.prompts
        app.pair("Миша")
        untouched.pair("Миша")
        assertEquals(1, app.model.contacts.size)
        assertEquals(fresh.ownerKey.prompts - askedFresh, world.ownerKey.prompts - asked)
    }

    @Test fun it_works_in_the_password_field_of_the_main_screen() = runBlocking {
        val app = protectedApp()
        var cleared = 0
        assertNull(app.model.wipeIfAsked(WRONG) { cleared++ })
        assertNull("the contacts password is nothing special here", app.model.wipeIfAsked(OPEN) { cleared++ })
        assertEquals(0, cleared)
        assertTrue(world.files.exists(ContactStore.FILE))
        app.model.wipeIfAsked(WIPE) { cleared++ }!!.join()
        assertEquals(1, cleared)
        assertErased()
        assertNull("only once", app.model.wipeIfAsked(WIPE) { cleared++ })
    }

    @Test fun a_wipe_closes_contacts_that_were_open() = runBlocking {
        val app = protectedApp()
        app.model.showList()
        app.model.submitPassword(OPEN)
        app.model.select(app.model.contacts.single())
        app.model.wipeIfAsked(WIPE) {}!!.join()
        assertEquals(Access.CLOSED, app.model.access)
        assertNull(app.model.selected)
        assertTrue(app.model.contacts.isEmpty())
        assertFalse(app.store.canSave)
    }

    /** What takes the time is the slow hash, so its calls are what to count. */
    @Test fun every_answer_costs_the_same() {
        fun cost(withWipe: Boolean, password: String, locked: Boolean = false): Int {
            val own = ContactsWorld()
            val app = own.Run().also { runs += it }
            app.model.showList()
            app.pair("Маша")
            app.setContactsPassword(OPEN)
            if (withWipe) app.setWipePassword(WIPE)
            app.model.close()
            app.model.showList()
            if (locked) repeat(3) { app.model.submitPassword(WRONG) }
            val before = own.hash.calls
            app.model.submitPassword(password)
            return own.hash.calls - before
        }
        val expected = cost(withWipe = false, WRONG)
        assertEquals(2, expected)
        for (locked in listOf(false, true)) {
            assertEquals(expected, cost(true, WRONG, locked))
            assertEquals(expected, cost(true, OPEN, locked))
            assertEquals(expected, cost(true, WIPE, locked))
        }
    }

    @Test fun the_password_field_check_costs_one_hash_either_way() = runBlocking {
        for (withWipe in listOf(false, true)) {
            for (password in listOf(WRONG, WIPE)) {
                val own = ContactsWorld()
                val app = own.Run().also { runs += it }
                app.model.showList()
                app.setContactsPassword(OPEN)
                if (withWipe) app.setWipePassword(WIPE)
                val before = own.hash.calls
                app.model.wipeIfAsked(password) {}?.join()
                assertEquals(1, own.hash.calls - before)
            }
        }
    }

    // ─── Interruptions (AC-23) ────────────────────────────────────────────

    private class Killed : Error()

    @Test fun the_key_goes_first() {
        val app = protectedApp()
        val order = ArrayList<String>()
        world.files.beforeChange = { order += it }
        world.ownerKey.beforeDelete = { order += "delete key" }
        runBlocking { app.guard.wipe { order += "memory" } }
        assertEquals(
            listOf("write pending", "delete key", "delete contacts", "memory", "write guard", "delete pending"),
            order
        )
    }

    @Test fun a_wipe_cut_short_anywhere_is_finished_at_the_next_launch() {
        // Killed right before each step in turn.
        for (step in listOf("delete key", "delete contacts", "memory", "write guard", "delete pending")) {
            val own = ContactsWorld()
            val app = own.Run().also { runs += it }
            app.model.showList()
            app.pair("Маша")
            app.setContactsPassword(OPEN)
            app.setWipePassword(WIPE)
            app.model.close()

            fun dieAt(what: String) { if (what == step) throw Killed() }
            own.files.beforeChange = ::dieAt
            own.ownerKey.beforeDelete = { dieAt("delete key") }
            try {
                runBlocking { app.guard.wipe { dieAt("memory") } }
                fail("$step: should have died")
            } catch (_: Killed) { /* expected */ }
            assertTrue(step, own.files.exists(DuressGuard.MARKER))

            own.files.beforeChange = {}
            own.ownerKey.beforeDelete = {}
            val restarted = own.Run().also { runs += it }
            assertEquals(step, setOf(DuressGuard.VERIFIER), own.files.stored.keys)
            assertNull(step, own.ownerKey.key)
            assertFalse(step, restarted.guard.matches(WIPE))
            restarted.model.showList()
            assertEquals(step, Access.OPEN, restarted.model.access)
            assertNull("no explanation: $step", restarted.model.notice)
        }
    }

    @Test fun a_failing_step_doesnt_stop_the_others() {
        val app = protectedApp()
        world.ownerKey.beforeDelete = { throw IOException() }
        runBlocking { app.guard.wipe {} }
        assertFalse(world.files.exists(ContactStore.FILE))
        assertFalse(app.guard.matches(WIPE))
        assertTrue("another try at the next launch", world.files.exists(DuressGuard.MARKER))
        world.ownerKey.beforeDelete = {}
        launchApp()
        assertErased()
    }

    // ─── No sign of it (AC-24) ────────────────────────────────────────────

    @Test fun a_verifier_exists_from_the_first_launch_and_looks_the_same() {
        val app = launchApp()
        val first = world.files.stored[DuressGuard.VERIFIER]!!.copyOf()
        assertEquals(DuressGuard.VERIFIER_SIZE, first.size)
        assertFalse(app.guard.matches(""))
        launchApp()
        assertArrayEquals("kept by later launches", first, world.files.stored[DuressGuard.VERIFIER])

        app.guard.setWipePassword(WIPE)
        assertEquals(first.size, world.files.stored[DuressGuard.VERIFIER]!!.size)
        assertTrue(app.guard.matches(WIPE))
        app.guard.clearWipePassword()
        assertEquals(first.size, world.files.stored[DuressGuard.VERIFIER]!!.size)
        assertFalse(first.contentEquals(world.files.stored[DuressGuard.VERIFIER]!!))
        assertFalse(app.guard.matches(WIPE))
    }

    @Test fun the_settings_look_the_same_with_and_without_it() {
        for (withWipe in listOf(false, true)) {
            val app = protectedApp(withWipe)
            app.model.showList()
            app.model.submitPassword(OPEN)
            app.model.showProtection()
            val protection = app.model.protection
            protection.refresh()
            assertTrue(protection.hasContactsPassword)
            assertFalse(protection.isDone)
            // Removing says "Done" even if there was nothing to remove.
            protection.removeWipePassword()
            assertTrue(protection.isDone)
            assertFalse(app.guard.matches(WIPE))
            app.model.close()
            world.files.stored.clear()
            world.ownerKey.key = null
        }
    }

    @Test fun the_real_hash_accepts_any_unicode_form() {
        val guard = DuressGuard(world.files, object : DuressGuard.Storage {
            override fun deleteKey() {}
            override fun deleteFiles() {}
        }, SlowHash.PBKDF2)
        guard.setWipePassword("пароль й")
        assertTrue(guard.matches("пароль и\u0306"))
        assertFalse(guard.matches("пароль и"))
    }
}
