package cattivole.veilix.core.photo

/**
 * Reads and removes what a photo file says besides the picture: EXIF, GPS,
 * IPTC, XMP, maker notes, thumbnails, embedded videos. Works on the file
 * itself, so the picture is never decoded or recompressed.
 */
object PhotoMetadata {

    /** What's in the file, in terms a person cares about. */
    fun inspect(data: ByteArray): PhotoFindings {
        val out = FindingsCollector()
        val format = PhotoFormat.sniff(data)
        when {
            format != null -> if (!format.container.read(data, out)) out.unlisted()
            // TIFF and the RAW formats built on it are EXIF all the way through.
            ExifReader.parse(data, 0, data.size) != null -> out.exif(data, 0, data.size)
        }
        return out.findings()
    }

    /** The same file without metadata, or null if this format can't be repacked. */
    fun strip(data: ByteArray): ByteArray? = PhotoFormat.sniff(data)?.container?.strip(data)

    /**
     * True only if every byte of the file is accounted for as picture, colour
     * profile or orientation. An unknown format is never clean.
     */
    fun isClean(data: ByteArray): Boolean {
        val format = PhotoFormat.sniff(data) ?: return false
        val out = FindingsCollector()
        return format.container.read(data, out) && !out.foundAnything
    }
}
