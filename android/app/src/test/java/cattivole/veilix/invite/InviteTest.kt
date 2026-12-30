package cattivole.veilix.invite

import cattivole.veilix.ui.invite.Invite
import org.junit.Assert.*
import org.junit.Test
import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

class InviteTest {
    private val folders = listOf("values", "values-ru", "values-sr", "values-ja", "values-zh-rCN")
    private val keys = listOf(
        "invite_title", "invite_question", "invite_scan", "invite_send", "invite_message", "invite_note"
    )

    private fun strings(folder: String): Map<String, String> {
        val nodes = DocumentBuilderFactory.newInstance().newDocumentBuilder()
            .parse(File("src/main/res/$folder/strings.xml")).getElementsByTagName("string")
        return (0 until nodes.length).map { nodes.item(it) as Element }
            .associate { it.getAttribute("name") to it.textContent }
    }

    @Test fun every_language_has_the_strings_with_one_place_for_the_link() {
        for (folder in folders) {
            val strings = strings(folder)
            for (key in keys) {
                val text = strings[key]
                assertFalse("$folder/$key", text.isNullOrBlank())
                val places = if (key == "invite_message") 1 else 0
                assertEquals("$folder/$key", places, text!!.split("%s").size - 1)
                assertEquals("$folder/$key", places, text.count { it == '%' })
            }
        }
    }

    /** The message is the fixed text and the fixed link; there is nowhere for anything else to go. */
    @Test fun the_message_is_the_text_and_the_exact_link() {
        assertEquals("https://veilixlab.com/get", Invite.LINK)
        assertEquals("veilixlab.com/get", Invite.address)
        for (folder in folders) {
            val template = strings(folder).getValue("invite_message")
            val message = Invite.message(template)
            assertEquals(folder, template.replace("%s", "https://veilixlab.com/get"), message)
            assertTrue(folder, message.endsWith(Invite.LINK))
            assertEquals("the same every time", message, Invite.message(template))
        }
    }
}
