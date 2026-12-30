package cattivole.veilix.core

/** Growing wait after wrong passwords, the same for images and for contacts. */
object AttemptDelay {
    /** After this long without a mistake, old ones are forgotten. */
    const val FORGET_AFTER_MS = 60 * 60 * 1000L

    /** 1st: 0s — 2nd: 0s — 3rd: 30s — 4th: 1m — 5th+: 10m */
    fun millisAfter(failures: Int): Long = when {
        failures <= 2 -> 0L
        failures == 3 -> 30_000L
        failures == 4 -> 60_000L
        else -> 600_000L
    }
}
