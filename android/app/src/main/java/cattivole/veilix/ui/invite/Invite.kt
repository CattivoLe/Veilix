package cattivole.veilix.ui.invite

/**
 * An invitation to install Veilix. The link is the same for everyone: nothing
 * in it says who invited whom, and where it leads is up to the page.
 */
object Invite {
    const val LINK = "https://veilixlab.com/get"

    /** The link as people read it. */
    val address = LINK.removePrefix("https://")

    /** What is sent; [template] is `invite_message` as written, with one `%s`. */
    fun message(template: String): String = String.format(template, LINK)
}
