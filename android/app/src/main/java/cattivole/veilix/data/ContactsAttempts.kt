package cattivole.veilix.data

import cattivole.veilix.core.AttemptDelay

/** Counts wrong contacts passwords. Survives a restart, or it would be no obstacle. */
class ContactsAttempts(
    private val log: Log,
    private val now: () -> Long = System::currentTimeMillis
) {
    interface Log {
        var failures: Int
        var lastFailureMs: Long
        var lockedUntilMs: Long

        /** Leaves no trace that there was ever a count. */
        fun clear()
    }

    val lockedUntilMs: Long get() = log.lockedUntilMs
    val isLocked: Boolean get() = log.lockedUntilMs > now()

    fun onFailure() {
        if (now() - log.lastFailureMs > AttemptDelay.FORGET_AFTER_MS) log.failures = 0
        val failures = log.failures + 1
        log.failures = failures
        log.lastFailureMs = now()
        val delay = AttemptDelay.millisAfter(failures)
        log.lockedUntilMs = if (delay > 0) now() + delay else 0
    }

    fun clear() = log.clear()
}
