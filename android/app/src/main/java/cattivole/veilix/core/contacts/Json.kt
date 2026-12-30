package cattivole.veilix.core.contacts

/**
 * Just enough JSON for the contacts record. `org.json` is part of Android and
 * only a stub in JVM tests, and one small record isn't worth a library.
 *
 * Values are Map, List, String, Long, Double, Boolean and null.
 */
internal object Json {
    class SyntaxError : Exception("Not valid JSON")

    fun quote(text: String): String = buildString {
        append('"')
        for (c in text) when {
            c == '"' || c == '\\' -> append('\\').append(c)
            c < ' ' -> append("\\u%04x".format(c.code))
            else -> append(c)
        }
        append('"')
    }

    fun parse(text: String): Any? = Parser(text).document()

    private class Parser(private val text: String) {
        private var at = 0

        fun document(): Any? {
            val value = value(depth = 0)
            skipSpace()
            if (at != text.length) throw SyntaxError()
            return value
        }

        private fun value(depth: Int): Any? {
            if (depth > MAX_DEPTH) throw SyntaxError()
            skipSpace()
            return when (peek()) {
                '{' -> objectValue(depth)
                '[' -> arrayValue(depth)
                '"' -> string()
                't' -> literal("true", true)
                'f' -> literal("false", false)
                'n' -> literal("null", null)
                else -> number()
            }
        }

        private fun objectValue(depth: Int): Map<String, Any?> {
            val out = LinkedHashMap<String, Any?>()
            at++
            skipSpace()
            if (takeIf('}')) return out
            while (true) {
                skipSpace()
                val key = string()
                skipSpace()
                take(':')
                out[key] = value(depth + 1)
                skipSpace()
                if (takeIf('}')) return out
                take(',')
            }
        }

        private fun arrayValue(depth: Int): List<Any?> {
            val out = ArrayList<Any?>()
            at++
            skipSpace()
            if (takeIf(']')) return out
            while (true) {
                out += value(depth + 1)
                skipSpace()
                if (takeIf(']')) return out
                take(',')
            }
        }

        private fun string(): String {
            take('"')
            val out = StringBuilder()
            while (true) {
                when (val c = next()) {
                    '"' -> return out.toString()
                    '\\' -> out.append(escaped())
                    else -> if (c < ' ') throw SyntaxError() else out.append(c)
                }
            }
        }

        private fun escaped(): Char = when (val c = next()) {
            '"', '\\', '/' -> c
            'b' -> '\b'
            'f' -> '\u000C'
            'n' -> '\n'
            'r' -> '\r'
            't' -> '\t'
            'u' -> {
                var code = 0
                repeat(4) {
                    val digit = Character.digit(next(), 16)
                    if (digit < 0) throw SyntaxError()
                    code = code * 16 + digit
                }
                code.toChar()
            }
            else -> throw SyntaxError()
        }

        private fun number(): Any {
            val from = at
            while (at < text.length && (text[at].isLetterOrDigit() || text[at] in "+-.")) at++
            val raw = text.substring(from, at)
            return raw.toLongOrNull() ?: raw.toDoubleOrNull() ?: throw SyntaxError()
        }

        private fun literal(word: String, value: Any?): Any? {
            if (!text.startsWith(word, at)) throw SyntaxError()
            at += word.length
            return value
        }

        private fun skipSpace() {
            while (at < text.length && text[at] in " \t\r\n") at++
        }

        private fun peek(): Char = if (at < text.length) text[at] else throw SyntaxError()
        private fun next(): Char = peek().also { at++ }
        private fun take(c: Char) { if (next() != c) throw SyntaxError() }
        private fun takeIf(c: Char): Boolean = (peek() == c).also { if (it) at++ }
    }

    private const val MAX_DEPTH = 32
}
