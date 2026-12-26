package cattivole.veilix.core.photo

import java.time.DateTimeException
import java.time.LocalDate
import java.time.LocalDateTime

/** What a photo file tells besides the picture: where, when, with what, and the rest. */
data class PhotoFindings(
    val hasLocation: Boolean = false,
    val coordinates: Coordinates? = null,
    /**
     * The file has location fields, but blanked: Android does that to photos
     * it hands to apps without the media location permission.
     */
    val isLocationWithheld: Boolean = false,
    val hasDate: Boolean = false,
    /** As the camera wrote it, in its local time; null if there's a date we can't read. */
    val date: LocalDateTime? = null,
    val hasDevice: Boolean = false,
    /** "Google Pixel 8"; null if only settings or a lens are named. */
    val device: String? = null,
    val other: Set<Other> = emptySet(),
    /** The picture has a brightness layer for HDR screens, which can't be kept. */
    val hasHdrLayer: Boolean = false
) {
    data class Coordinates(val latitude: Double, val longitude: Double)

    enum class Other { AUTHOR, CAPTION, SOFTWARE, VIDEO, TECHNICAL }

    val isEmpty: Boolean
        get() = !hasLocation && !isLocationWithheld && !hasDate && !hasDevice && other.isEmpty()
}

/** Gathers what the format readers come across and sorts it into [PhotoFindings]. */
internal class FindingsCollector {

    /** Anything at all beyond picture, colour profile and orientation. */
    var foundAnything = false
        private set

    private var hasLocation = false
    private var coordinates: PhotoFindings.Coordinates? = null
    private var withheld = false
    private var hasDate = false
    private var date: LocalDateTime? = null
    private var hasDevice = false
    private var device: String? = null
    private val other = LinkedHashSet<PhotoFindings.Other>()
    private var hasHdrLayer = false

    fun findings() = PhotoFindings(
        hasLocation = hasLocation,
        coordinates = coordinates,
        isLocationWithheld = withheld && !hasLocation,
        hasDate = hasDate,
        date = date,
        hasDevice = hasDevice,
        device = device,
        other = other.toSet(),
        hasHdrLayer = hasHdrLayer
    )

    /** Removable, but nothing to tell the user about (padding, resolution, an empty name). */
    fun residue() {
        foundAnything = true
    }

    /** Something with no plain name: camera settings, thumbnails, unknown blocks. */
    fun unlisted() = other(PhotoFindings.Other.TECHNICAL)

    fun video() = other(PhotoFindings.Other.VIDEO)

    fun hdrLayer() {
        foundAnything = true
        hasHdrLayer = true
    }

    private fun other(kind: PhotoFindings.Other) {
        foundAnything = true
        other += kind
    }

    private fun location() {
        foundAnything = true
        hasLocation = true
    }

    private fun date(text: String?) {
        foundAnything = true
        // Cameras without a set clock write blanks or zeros.
        if (text == null || text.none { it in '1'..'9' }) return
        hasDate = true
        if (date == null) date = parseDate(text)
    }

    private fun device(name: String?) {
        foundAnything = true
        hasDevice = true
        if (device == null) device = name
    }

    // ─── EXIF ─────────────────────────────────────────────────────────

    /** A TIFF block in [start, end). The orientation-only one we write ourselves isn't a finding. */
    fun exif(data: ByteArray, start: Int, end: Int) {
        if (OrientationExif.isExactly(data, start, end)) return
        foundAnything = true
        val exif = ExifReader.parse(data, start, end) ?: return unlisted()

        val latitude = exif.degrees(ExifReader.Directory.GPS, 0x02)
        val longitude = exif.degrees(ExifReader.Directory.GPS, 0x04)
        if (latitude != null && longitude != null) {
            location()
            coordinates = PhotoFindings.Coordinates(
                if (exif.text(ExifReader.Directory.GPS, 0x01) == "S") -latitude else latitude,
                if (exif.text(ExifReader.Directory.GPS, 0x03) == "W") -longitude else longitude
            )
        } else if (exif.has(ExifReader.Directory.GPS, 0x02) || exif.has(ExifReader.Directory.GPS, 0x04)) {
            withheld = true
        }

        val main = ExifReader.Directory.MAIN
        val photo = ExifReader.Directory.EXIF
        listOf(photo to 0x9003, photo to 0x9004, main to 0x0132, ExifReader.Directory.GPS to 0x1D)
            .forEach { (directory, tag) -> if (exif.has(directory, tag)) date(exif.text(directory, tag)) }

        val make = exif.text(main, 0x010F)
        val model = exif.text(main, 0x0110)
        when {
            // Some makers repeat their name: "Canon" and "Canon EOS R6".
            make != null && model != null ->
                device(if (model.startsWith(make, ignoreCase = true)) model else "$make $model")
            make != null || model != null -> device(model ?: make)
        }
        // Host computer, camera serial number, lens.
        listOf(main to 0x013C, photo to 0xA431, photo to 0xA434, photo to 0xA435)
            .forEach { (directory, tag) -> if (exif.has(directory, tag)) device(null) }

        // Artist, copyright, camera owner, XPAuthor.
        if (exif.hasText(main, 0x013B) || exif.hasText(main, 0x8298) || exif.hasText(photo, 0xA430) || exif.hasText(main, 0x9C9D)) {
            other(PhotoFindings.Other.AUTHOR)
        }
        // Description, user comment, XPTitle, XPComment, XPKeywords, XPSubject.
        if (exif.hasText(main, 0x010E) || exif.hasComment(photo, 0x9286) ||
            listOf(0x9C9B, 0x9C9C, 0x9C9E, 0x9C9F).any { exif.hasText(main, it) }
        ) {
            other(PhotoFindings.Other.CAPTION)
        }
        if (exif.hasText(main, 0x0131)) other(PhotoFindings.Other.SOFTWARE)

        // Embedded XMP and IPTC, as TIFF-based files store them.
        exif.range(main, 0x02BC)?.let { (from, to) -> xmp(data, from, to) }
        exif.range(main, 0x83BB)?.let { (from, to) -> iptc(data, from, to) }

        if (exif.hasThumbnail || exif.hasTechnicalFields) unlisted()
    }

    // ─── XMP ──────────────────────────────────────────────────────────

    /** Looks for known property names; the XML itself is never interpreted. */
    fun xmp(data: ByteArray, start: Int, end: Int) = xmp(String(data, start, end - start, Charsets.UTF_8))

    fun xmp(text: String) {
        foundAnything = true
        // Android blanks a whole XMP block that mentions a location.
        if (text.all { it == '\u0000' || it.isWhitespace() }) return
        fun has(vararg names: String) = names.any { text.contains(it) }
        fun value(name: String): String? =
            Regex("""$name\s*(?:=\s*["']([^"'<]*)["']|>([^<]*)<)""").find(text)
                ?.let { it.groupValues[1] + it.groupValues[2] }?.trim()?.takeIf { it.isNotEmpty() }

        var explained = false
        if (has("GPSLatitude", "GPSLongitude", "photoshop:City", "photoshop:State", "photoshop:Country",
                "Iptc4xmpCore:Location", "LocationShown", "LocationCreated")
        ) {
            location(); explained = true
        }
        listOf("exif:DateTimeOriginal", "photoshop:DateCreated", "xmp:CreateDate", "xmp:ModifyDate")
            .forEach { name -> value(name)?.let { date(it); explained = true } }
        if (has("tiff:Make", "tiff:Model")) {
            device(value("tiff:Model")); explained = true
        }
        if (has("dc:creator", "dc:rights")) {
            other(PhotoFindings.Other.AUTHOR); explained = true
        }
        if (has("dc:description", "dc:title", "dc:subject")) {
            other(PhotoFindings.Other.CAPTION); explained = true
        }
        if (has("xmp:CreatorTool")) {
            other(PhotoFindings.Other.SOFTWARE); explained = true
        }
        if (has("hdrgm:", "HDRGainMap")) {
            hdrLayer(); explained = true
        }
        if (!explained) unlisted()
    }

    // ─── IPTC ─────────────────────────────────────────────────────────

    /** IPTC-IIM records: 0x1C, record, dataset, 16-bit length, value. */
    fun iptc(data: ByteArray, start: Int, end: Int) {
        foundAnything = true
        var at = start
        var explained = false
        while (at + 5 <= end && data.u8(at) == 0x1C) {
            val record = data.u8(at + 1)
            val dataset = data.u8(at + 2)
            val length = data.u16be(at + 3)
            val from = at + 5
            if (length > 0x7FFF || from + length > end) break
            at = from + length
            if (record != 2 || length == 0) continue
            when (dataset) {
                90, 92, 95, 100, 101 -> location()
                55 -> date(String(data, from, length, Charsets.ISO_8859_1))
                80, 110, 115, 116 -> other(PhotoFindings.Other.AUTHOR)
                5, 25, 105, 120 -> other(PhotoFindings.Other.CAPTION)
                65 -> other(PhotoFindings.Other.SOFTWARE)
                else -> continue
            }
            explained = true
        }
        if (!explained) unlisted()
    }

    // ─── Text ─────────────────────────────────────────────────────────

    /** A named text, as PNG stores them. */
    fun text(key: String, value: String?) {
        when (key.lowercase()) {
            "author", "copyright" -> other(PhotoFindings.Other.AUTHOR)
            "title", "description", "comment", "disclaimer", "warning" -> other(PhotoFindings.Other.CAPTION)
            "software" -> other(PhotoFindings.Other.SOFTWARE)
            "source" -> device(value)
            "creation time", "create-date", "modify-date", "date:create", "date:modify", "date:timestamp" -> date(value)
            else -> unlisted()
        }
    }

    fun caption() = other(PhotoFindings.Other.CAPTION)

    fun timestamp(text: String) = date(text)

    private companion object {
        val DATE = Regex("""(\d{4})\D?(\d{2})\D?(\d{2})(?:\D+(\d{2}):(\d{2}))?""")

        fun parseDate(text: String): LocalDateTime? {
            val match = DATE.find(text) ?: return null
            val part = { i: Int -> match.groupValues[i].toIntOrNull() ?: 0 }
            return try {
                LocalDate.of(part(1), part(2), part(3)).atTime(part(4), part(5))
            } catch (_: DateTimeException) {
                null
            }
        }
    }
}
