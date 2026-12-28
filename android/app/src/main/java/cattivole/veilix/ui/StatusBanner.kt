package cattivole.veilix.ui

/**
 * Categorical UI banner (info / success / error). Carrying the kind lets
 * the banner tint its icon and fill by state (see `StatusBannerView`), so
 * errors don't read like polite hints.
 */
data class StatusBanner(
    val kind: Kind,
    val text: String
) {
    enum class Kind { Info, Success, Error }
}
