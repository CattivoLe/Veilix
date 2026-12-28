package cattivole.veilix.core.photo

import cattivole.veilix.core.format.Mp4Box
import cattivole.veilix.core.format.Mp4BoxReader
import java.io.ByteArrayOutputStream

/**
 * HEIC and AVIF: a list of items (picture, tiles, thumbnail, EXIF, XMP, depth
 * map) described by the `meta` box, with their bytes elsewhere in the file.
 * Cleaning writes a new file with only the main picture, the tiles it's made
 * of and its transparency. Turning is a property of the picture here, so it
 * stays without any EXIF.
 */
internal object HeifContainer : PhotoContainer {

    private const val MAX_BOXES = 50_000
    private const val NAMELESS_HANDLER = 33

    private val HEIC_BRANDS = setOf("heic", "heix", "heim", "heis", "hevc", "hevx", "mif1", "msf1")
    private val AVIF_BRANDS = setOf("avif", "avis")
    /** Brands that promise a still picture and nothing a cleaned file has lost. */
    private val STILL_BRANDS = setOf("mif1", "mif2", "miaf", "heic", "heix", "heim", "heis", "avif", "MA1A", "MA1B")

    private val PICTURE_ITEMS = setOf("hvc1", "hev1", "av01", "grid", "iovl", "iden")
    private val DERIVED_ITEMS = setOf("grid", "iovl", "iden")
    private val PICTURE_REFERENCES = setOf("dimg", "auxl", "prem")
    /** Decoder setup, size, colour, turning and cropping. */
    private val PICTURE_PROPERTIES = setOf(
        "hvcC", "av1C", "ispe", "colr", "pixi", "irot", "imir", "clap", "pasp", "auxC",
        "clli", "mdcv", "cclv", "amve", "lsel", "a1op", "a1lx"
    )
    private val ALPHA = setOf(
        "urn:mpeg:hevc:2015:auxid:1", "urn:mpeg:avc:2015:auxid:1",
        "urn:mpeg:mpegB:cicp:systems:auxiliary:alpha"
    )

    private class Item(val id: Int, val type: String, val isHidden: Boolean, val hasName: Boolean, val contentType: String?)

    /** Where an item's bytes are: in the file, or in the `idat` box when [inIdat]. */
    private class Location(val inIdat: Boolean, val extents: List<IntRange>) {
        val size get() = extents.sumOf { it.last - it.first + 1 }
    }

    private class Reference(val type: String, val from: Int, val to: List<Int>)

    private class Association(val property: Int, val isEssential: Boolean)

    private class Parsed(
        val majorBrand: String,
        val brands: List<String>,
        val primary: Int,
        val items: Map<Int, Item>,
        val locations: Map<Int, Location>,
        val references: List<Reference>,
        val properties: List<Mp4Box>,
        val associations: Map<Int, List<Association>>,
        /** Boxes around the picture that a cleaned file doesn't have. */
        val extraBoxes: List<Mp4Box>,
        val hasTrailer: Boolean,
        /** Contents of every `mdat` and `idat`. */
        val storedBytes: Long
    )

    fun formatOf(data: ByteArray): PhotoFormat? {
        if (data.size < 16) return null
        val end = minOf(data.u32be(0), data.size.toLong(), 256L).toInt()
        val brands = (listOf(8) + (16..end - 4 step 4)).filter { it + 4 <= end }.map { Mp4BoxReader.fourCC(data, it) }
        return when {
            brands.isEmpty() -> null
            brands.first() in AVIF_BRANDS -> PhotoFormat.AVIF
            brands.any { it in AVIF_BRANDS } && brands.none { it in setOf("heic", "heix") } -> PhotoFormat.AVIF
            brands.any { it in HEIC_BRANDS } -> PhotoFormat.HEIC
            else -> null
        }
    }

    // ─── Reading ──────────────────────────────────────────────────────

    override fun read(data: ByteArray, out: FindingsCollector): Boolean {
        val file = parse(data) ?: return false
        val kept = keptItems(data, file) ?: return false

        for (item in file.items.values) {
            if (item.hasName) out.residue()
            if (item.id in kept) continue
            val location = file.locations[item.id]
            val bytes = location?.let { bytes(data, it) } ?: ByteArray(0)
            when {
                item.type == "Exif" -> {
                    // The first four bytes say how far the TIFF block is.
                    val start = if (bytes.size >= 4) bytes.u32be(0) + 4 else Long.MAX_VALUE
                    if (start < bytes.size) out.exif(bytes, start.toInt(), bytes.size) else out.unlisted()
                }
                item.type == "mime" && item.contentType == "application/rdf+xml" -> out.xmp(bytes, 0, bytes.size)
                item.type == "tmap" || isGainMap(data, file, item.id) -> out.hdrLayer()
                // Tiles of a dropped picture: the picture itself is reported.
                file.references.any { it.type == "dimg" && item.id in it.to } -> out.residue()
                else -> out.unlisted()
            }
        }
        val usedProperties = kept.flatMap { id -> file.associations[id].orEmpty().map { it.property } }.toSet()
        file.properties.forEachIndexed { index, box ->
            when {
                box.type !in PICTURE_PROPERTIES -> out.unlisted()
                index + 1 !in usedProperties -> out.residue()
            }
        }
        for (box in file.extraBoxes) {
            when (box.type) {
                "free", "skip", "hdlr", "dinf", "grpl" -> out.residue()
                "mpvd" -> out.video()
                else -> if (data.indexOfAscii("ftyp", box.start).let { it in box.start until box.end }) out.video() else out.unlisted()
            }
        }
        if (file.hasTrailer) out.unlisted()
        // Bytes no item points at could hold anything.
        if (file.storedBytes != kept.sumOf { file.locations.getValue(it).size.toLong() }) out.residue()
        return true
    }

    /** The primary picture, everything it is assembled from, and its transparency. */
    private fun keptItems(data: ByteArray, file: Parsed): Set<Int>? {
        val kept = LinkedHashSet<Int>()
        val queue = ArrayDeque(listOf(file.primary))
        while (queue.isNotEmpty()) {
            val id = queue.removeFirst()
            if (!kept.add(id)) continue
            val item = file.items[id] ?: return null
            if (item.type !in PICTURE_ITEMS || file.locations[id] == null) return null
            if (item.type in DERIVED_ITEMS) {
                file.references.filter { it.type == "dimg" && it.from == id }.forEach { queue += it.to }
            }
            file.references.filter { it.type == "auxl" && id in it.to && auxiliaryType(data, file, it.from) in ALPHA }
                .forEach { queue += it.from }
        }
        return kept
    }

    private fun auxiliaryType(data: ByteArray, file: Parsed, id: Int): String? =
        file.associations[id].orEmpty()
            .mapNotNull { file.properties.getOrNull(it.property - 1) }
            .firstOrNull { it.type == "auxC" && it.end - it.contentStart > 4 }
            ?.let { String(data, it.contentStart + 4, it.end - it.contentStart - 4, Charsets.ISO_8859_1).substringBefore('\u0000') }

    private fun isGainMap(data: ByteArray, file: Parsed, id: Int) =
        auxiliaryType(data, file, id)?.contains("gainmap", ignoreCase = true) == true

    private fun bytes(data: ByteArray, location: Location): ByteArray {
        val out = ByteArrayOutputStream(location.size)
        location.extents.forEach { out.write(data, it.first, it.last - it.first + 1) }
        return out.toByteArray()
    }

    // ─── Writing ──────────────────────────────────────────────────────

    override fun strip(data: ByteArray): ByteArray? {
        val file = parse(data) ?: return null
        val kept = keptItems(data, file)?.sorted() ?: return null
        val format = formatOf(data) ?: return null

        // Properties are shared between items, so they're renumbered once.
        val properties = ArrayList<Int>()
        val associations = LinkedHashMap<Int, List<Association>>()
        for (id in kept) {
            associations[id] = file.associations[id].orEmpty().mapNotNull { association ->
                val box = file.properties.getOrNull(association.property - 1) ?: return null
                if (box.type !in PICTURE_PROPERTIES) {
                    // Without it the picture might come out wrong.
                    if (association.isEssential) return null
                    return@mapNotNull null
                }
                if (association.property !in properties) properties += association.property
                Association(properties.indexOf(association.property) + 1, association.isEssential)
            }
        }
        val references = file.references.filter { reference ->
            reference.type in PICTURE_REFERENCES && reference.from in kept && reference.to.all { it in kept }
        }

        val idat = ByteArrayOutputStream()
        val mdat = ByteArrayOutputStream(data.size)
        val places = kept.associateWith { id ->
            val location = file.locations.getValue(id)
            val target = if (location.inIdat) idat else mdat
            val at = target.size()
            location.extents.forEach { target.write(data, it.first, it.last - it.first + 1) }
            at
        }

        val ftyp = box("ftyp") {
            val major = if (file.majorBrand in STILL_BRANDS) file.majorBrand else format.extension
            ascii(major); u32(0)
            (listOf(major, "mif1") + file.brands.filter { it in STILL_BRANDS }).distinct().forEach(::ascii)
        }
        fun meta(mdatStart: Int) = box("meta") {
            u32(0)
            box("hdlr") { u32(0); u32(0); ascii("pict"); u32(0); u32(0); u32(0); u8(0) }
            box("pitm") { u32(0); u16(file.primary) }
            box("iloc") {
                u32(1L shl 24); u16(0x4400); u16(kept.size)
                for (id in kept) {
                    val location = file.locations.getValue(id)
                    u16(id); u16(if (location.inIdat) 1 else 0); u16(0); u16(1)
                    u32(places.getValue(id) + if (location.inIdat) 0L else mdatStart.toLong())
                    u32(location.size.toLong())
                }
            }
            box("iinf") {
                u32(0); u16(kept.size)
                for (id in kept) {
                    val item = file.items.getValue(id)
                    box("infe") { u32((2L shl 24) or if (item.isHidden) 1 else 0); u16(id); u16(0); ascii(item.type); u8(0) }
                }
            }
            if (references.isNotEmpty()) box("iref") {
                u32(0)
                for (reference in references) {
                    box(reference.type) { u16(reference.from); u16(reference.to.size); reference.to.forEach(::u16) }
                }
            }
            box("iprp") {
                box("ipco") {
                    for (index in properties) {
                        val property = file.properties[index - 1]
                        bytes(data, property.start, property.size)
                    }
                }
                box("ipma") {
                    val isWide = properties.size > 127
                    u32(if (isWide) 1 else 0); u32(associations.size.toLong())
                    for ((id, list) in associations) {
                        u16(id); u8(list.size)
                        for (association in list) {
                            if (isWide) u16(association.property or if (association.isEssential) 0x8000 else 0)
                            else u8(association.property or if (association.isEssential) 0x80 else 0)
                        }
                    }
                }
            }
            if (idat.size() > 0) box("idat") { bytes(idat.toByteArray(), 0, idat.size()) }
        }

        // Offsets have a fixed width, so the first draft already has the final size.
        val mdatStart = ftyp.size + meta(0).size + 8
        val out = ByteArrayOutputStream(mdatStart + mdat.size())
        out.write(ftyp, 0, ftyp.size)
        meta(mdatStart).let { out.write(it, 0, it.size) }
        BoxWriter(out).apply { u32(mdat.size() + 8L); ascii("mdat") }
        mdat.writeTo(out)
        return out.toByteArray()
    }

    private class BoxWriter(private val out: ByteArrayOutputStream) {
        fun u8(value: Int) = out.write(value)
        fun u16(value: Int) { u8(value ushr 8); u8(value) }
        fun u32(value: Long) { u16((value ushr 16).toInt()); u16(value.toInt()) }
        fun ascii(text: String) = text.forEach { u8(it.code) }
        fun bytes(data: ByteArray, start: Int, size: Int) = out.write(data, start, size)
        fun box(type: String, contents: BoxWriter.() -> Unit) = HeifContainer.box(type, contents).let { bytes(it, 0, it.size) }
    }

    private fun box(type: String, contents: BoxWriter.() -> Unit): ByteArray {
        val body = ByteArrayOutputStream().also { BoxWriter(it).contents() }
        return ByteArrayOutputStream(body.size() + 8).also {
            BoxWriter(it).apply { u32(body.size() + 8L); ascii(type) }
            body.writeTo(it)
        }.toByteArray()
    }

    // ─── Parsing ──────────────────────────────────────────────────────

    /** Null for anything broken or built in a way we don't handle. */
    private fun parse(data: ByteArray): Parsed? = try {
        Parser(data).parse()
    } catch (_: IndexOutOfBoundsException) {
        null
    }

    /** Fields of one box, read front to back and never past its end. */
    private class Cursor(private val data: ByteArray, var at: Int, private val end: Int) {
        fun uint(bytes: Int): Long {
            if (at + bytes > end) throw IndexOutOfBoundsException()
            var value = 0L
            repeat(bytes) { value = (value shl 8) or data.u8(at++).toLong() }
            return value
        }
        fun u8() = uint(1).toInt()
        fun u16() = uint(2).toInt()
        fun fourCC() = String(CharArray(4) { u8().toChar() })
        fun string(): String = buildString {
            while (at < end) {
                val c = u8()
                if (c == 0) break
                append(c.toChar())
            }
        }
        val hasMore get() = at < end
    }

    private class Parser(private val data: ByteArray) {
        private val reader = Mp4BoxReader(data, MAX_BOXES)

        fun parse(): Parsed? {
            val (boxes, hasTrailer) = topLevel()
            val ftyp = boxes.firstOrNull()?.takeIf { it.type == "ftyp" && it.size >= it.headerSize + 8 } ?: return null
            val meta = boxes.singleOrNull { it.type == "meta" } ?: return null
            val parts = reader.children(meta.contentStart + 4, meta.end, allowToEnd = false) ?: return null
            fun part(type: String) = parts.firstOrNull { it.type == type }

            val pitm = cursor(part("pitm") ?: return null)
            val primary = pitm.version().let { pitm.uint(if (it == 0) 2 else 4) }.toInt()
            val idat = part("idat")
            val iprp = part("iprp")?.let { reader.children(it.contentStart, it.end, false) } ?: return null
            val ipco = iprp.firstOrNull { it.type == "ipco" } ?: return null
            val associations = HashMap<Int, List<Association>>()
            iprp.filter { it.type == "ipma" }.forEach { readAssociations(it, associations) }

            val items = readItems(part("iinf") ?: return null) ?: return null
            // Written back as 16-bit numbers.
            if (items.keys.any { it !in 1..0xFFFF } || items.size > 0xFFFF) return null
            val brands = (ftyp.contentStart + 8..ftyp.end - 4 step 4).map { Mp4BoxReader.fourCC(data, it) }
            return Parsed(
                majorBrand = Mp4BoxReader.fourCC(data, ftyp.contentStart),
                brands = brands,
                primary = primary,
                items = items,
                locations = readLocations(part("iloc") ?: return null, idat) ?: return null,
                references = part("iref")?.let { readReferences(it) ?: return null } ?: emptyList(),
                properties = reader.children(ipco.contentStart, ipco.end, false) ?: return null,
                associations = associations,
                extraBoxes = boxes.filter { it.type !in setOf("ftyp", "meta", "mdat") } +
                    parts.filter { it.type !in setOf("hdlr", "pitm", "iloc", "iinf", "iref", "iprp", "idat") } +
                    // The handler box can carry the name of the program that wrote the file.
                    parts.filter { it.type == "hdlr" && it.size != NAMELESS_HANDLER },
                hasTrailer = hasTrailer,
                storedBytes = (boxes.filter { it.type == "mdat" } + listOfNotNull(idat))
                    .sumOf { (it.end - it.contentStart).toLong() }
            )
        }

        /** Phones append their own data after the last box, so a bad box just ends the list. */
        private fun topLevel(): Pair<List<Mp4Box>, Boolean> {
            val boxes = ArrayList<Mp4Box>()
            var at = 0
            while (at < data.size) {
                val size = if (data.size - at < 8) 0 else when (val size32 = data.u32be(at)) {
                    0L -> (data.size - at).toLong()
                    1L -> if (data.size - at < 16) 0 else Mp4BoxReader.readU64(data, at + 8) ?: 0
                    else -> size32
                }
                val header = if (data.size - at >= 8 && data.u32be(at) == 1L) 16 else 8
                if (size < header || size > data.size - at || boxes.size > 1000) return boxes to true
                boxes += Mp4Box(Mp4BoxReader.fourCC(data, at + 4), at, header, at + size.toInt())
                at += size.toInt()
            }
            return boxes to false
        }

        private fun cursor(box: Mp4Box) = Cursor(data, box.contentStart, box.end)

        /** Version of a full box; its flags are skipped. */
        private fun Cursor.version() = (uint(4) shr 24).toInt()

        private fun readItems(iinf: Mp4Box): Map<Int, Item>? {
            val header = cursor(iinf)
            header.uint(if (header.version() == 0) 2 else 4)
            val items = LinkedHashMap<Int, Item>()
            for (box in reader.children(header.at, iinf.end, false) ?: return null) {
                if (box.type != "infe") return null
                val entry = cursor(box)
                val versionAndFlags = entry.uint(4)
                val version = (versionAndFlags shr 24).toInt()
                if (version !in 2..3) return null
                val id = entry.uint(if (version == 2) 2 else 4).toInt()
                if (entry.u16() != 0) return null // encrypted
                val type = entry.fourCC()
                val name = entry.string()
                val contentType = if (type == "mime") entry.string() else null
                items[id] = Item(id, type, versionAndFlags and 1L == 1L, name.isNotEmpty(), contentType)
            }
            return items
        }

        private fun readLocations(iloc: Mp4Box, idat: Mp4Box?): Map<Int, Location>? {
            val c = cursor(iloc)
            val version = c.version()
            if (version !in 0..2) return null
            val sizes = c.u16()
            val offsetSize = sizes shr 12
            val lengthSize = (sizes shr 8) and 0xF
            val baseSize = (sizes shr 4) and 0xF
            val indexSize = if (version == 0) 0 else sizes and 0xF
            if (listOf(offsetSize, lengthSize, baseSize, indexSize).any { it != 0 && it != 4 && it != 8 }) return null
            val count = c.uint(if (version < 2) 2 else 4)
            if (count > 0xFFFF) return null
            val locations = HashMap<Int, Location>()
            for (i in 0 until count) {
                val id = c.uint(if (version < 2) 2 else 4).toInt()
                val method = if (version == 0) 0 else c.u16() and 0xF
                if (c.u16() != 0) return null // stored in another file
                val base = c.uint(baseSize)
                val inIdat = method == 1
                val from = if (inIdat) (idat ?: return null).contentStart else 0
                val limit = if (inIdat) idat!!.end else data.size
                val extents = ArrayList<IntRange>()
                repeat(c.u16()) {
                    c.uint(indexSize)
                    val start = from + base + c.uint(offsetSize)
                    val length = c.uint(lengthSize)
                    if (base < 0 || start < from || length < 1 || length > limit || start > limit - length) return null
                    extents += start.toInt() until (start + length).toInt()
                }
                if (method > 1 || extents.isEmpty()) continue
                if (extents.sumOf { it.last.toLong() - it.first + 1 } > data.size) return null
                locations[id] = Location(inIdat, extents)
            }
            return locations
        }

        private fun readReferences(iref: Mp4Box): List<Reference>? {
            val idSize = if (cursor(iref).version() == 0) 2 else 4
            return (reader.children(iref.contentStart + 4, iref.end, false) ?: return null).map { box ->
                val c = cursor(box)
                val from = c.uint(idSize).toInt()
                Reference(box.type, from, List(c.u16()) { c.uint(idSize).toInt() })
            }
        }

        private fun readAssociations(ipma: Mp4Box, into: HashMap<Int, List<Association>>) {
            val c = cursor(ipma)
            val versionAndFlags = c.uint(4)
            val idSize = if (versionAndFlags shr 24 == 0L) 2 else 4
            val isWide = versionAndFlags and 1L == 1L
            repeat(c.uint(4).coerceAtMost(0xFFFF).toInt()) {
                val id = c.uint(idSize).toInt()
                into[id] = List(c.u8()) {
                    val value = if (isWide) c.u16() else c.u8()
                    val essential = if (isWide) 0x8000 else 0x80
                    Association(value and (essential - 1), value and essential != 0)
                }.filter { it.property != 0 }
            }
        }
    }
}
