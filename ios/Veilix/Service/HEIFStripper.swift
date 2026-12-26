//
//  HEIFStripper.swift
//  Veilix
//
//  Metadata removal for HEIC and AVIF. Such a file is a set of numbered items:
//  the tiles of the picture, the grid that joins them, thumbnails, depth maps,
//  EXIF, XMP. A table in the `meta` box says where each item's bytes are. This
//  writes a new file with only the items the main picture is made of, so the
//  compressed tiles are copied as they are.
//
//  Kept: the primary picture with everything it's built from, its transparency,
//  and its HDR version when that is described by a standard tone map (`tmap`).
//  Dropped: metadata items, thumbnails, depth and portrait mattes, other
//  pictures in the file, item names and descriptive properties.
//

import Foundation

nonisolated enum HEIFStripper {
    private typealias Failure = MetadataStripper.Failure

    private struct Item {
        var type = ""
        var isHidden = false
        var isProtected = false
    }

    private struct Location {
        /// 0: offsets into the file, 1: offsets into the `idat` box.
        var construction = 0
        var extents: [Range<Int>] = []
    }

    private struct Reference {
        let type: String
        let from: Int
        let to: [Int]
    }

    private struct Association {
        let property: Int // 1-based index
        let isEssential: Bool
    }

    private struct Box {
        let type: String
        let start: Int
        let body: Range<Int>
        let end: Int
    }

    private struct Meta {
        var primary: Int?
        var items: [Int: Item] = [:]
        var locations: [Int: Location] = [:]
        var references: [Reference] = []
        var properties: [Box] = []
        var associations: [Int: [Association]] = [:]
        var alternates: [(id: Int, items: [Int])] = []
        var itemData: Range<Int>?
    }

    /// Item types that hold a picture or describe how to build one.
    private static let pictureTypes: Set<String> = [
        "hvc1", "hev1", "av01", "avc1", "jpeg", "grid", "iovl", "iden", "tmap",
    ]

    /// Properties that affect decoding or display.
    private static let displayProperties: Set<String> = [
        "ispe", "hvcC", "av1C", "avcC", "jpgC", "colr", "pixi", "pasp", "clap",
        "irot", "imir", "auxC", "clli", "mdcv", "cclv", "amve",
        "lsel", "a1op", "a1lx", "rloc",
    ]

    private static let alphaTypes: Set<String> = [
        "urn:mpeg:mpegB:cicp:systems:auxiliary:alpha",
        "urn:mpeg:hevc:2015:auxid:1",
        "urn:mpeg:avc:2015:auxid:1",
    ]

    static func strip(
        _ bytes: UnsafeRawBufferPointer,
        container: MetadataStripper.Container
    ) throws -> MetadataStripper.Output {
        var fileType: Box?
        var metaBox: Box?
        var hasForeignBoxes = false
        for box in try boxes(in: 0..<bytes.count, of: bytes) {
            switch box.type {
            case "ftyp": fileType = box
            case "meta": metaBox = box
            case "moov": throw Failure.unsupported // an image sequence
            case "mdat", "free", "skip": break
            default: hasForeignBoxes = true
            }
        }
        guard let fileType, let metaBox else { throw Failure.malformed }

        let meta = try parse(metaBox, of: bytes)
        guard let primary = meta.primary else { throw Failure.malformed }

        let kept = try itemsToKeep(primary: primary, meta: meta, bytes: bytes).sorted()
        let keptSet = Set(kept)
        for id in kept {
            guard let item = meta.items[id], pictureTypes.contains(item.type), !item.isProtected else {
                throw Failure.unsupported
            }
        }

        // MARK: Properties, renumbered to those still in use

        var usedProperties: [Int] = []
        var associations: [(id: Int, list: [Association])] = []
        var droppedProperties = false
        for id in kept {
            var list: [Association] = []
            for association in meta.associations[id] ?? [] where association.property != 0 {
                guard meta.properties.indices.contains(association.property - 1) else { throw Failure.malformed }
                guard displayProperties.contains(meta.properties[association.property - 1].type) else {
                    // Decoders must understand an essential property, so the
                    // picture isn't the same without it.
                    guard !association.isEssential else { throw Failure.unsupported }
                    droppedProperties = true
                    continue
                }
                if !usedProperties.contains(association.property) { usedProperties.append(association.property) }
                list.append(association)
            }
            associations.append((id, list))
        }
        usedProperties.sort()
        let newIndex = Dictionary(uniqueKeysWithValues: usedProperties.enumerated().map { ($1, $0 + 1) })

        // MARK: Item bytes

        var media = Data()
        var itemData = Data()
        var newLocations: [(id: Int, construction: Int, offset: Int, length: Int)] = []
        for id in kept {
            guard let location = meta.locations[id], !location.extents.isEmpty else { continue }
            let length = location.extents.reduce(0) { $0 + $1.count }
            // Items may legally share bytes, but not so much that the copy
            // outgrows the file: that would be a way to exhaust memory.
            guard media.count + itemData.count + length <= bytes.count else { throw Failure.unsupported }
            if location.construction == 1 {
                newLocations.append((id, 1, itemData.count, length))
                for extent in location.extents { itemData.append(contentsOf: bytes[extent]) }
            } else {
                newLocations.append((id, 0, media.count, length))
                for extent in location.extents { media.append(contentsOf: bytes[extent]) }
            }
        }

        // MARK: The new `meta`

        let idSize = (kept.last ?? 0) > 0xFFFF ? 4 : 2
        let references = meta.references.compactMap { reference -> Reference? in
            guard ["dimg", "auxl", "prem"].contains(reference.type), keptSet.contains(reference.from) else { return nil }
            let targets = reference.to.filter(keptSet.contains)
            return targets.isEmpty ? nil : Reference(type: reference.type, from: reference.from, to: targets)
        }

        func makeMeta(mediaStart: Int) -> Data {
            var body = fullBoxHeader()
            body.append(makeBox("hdlr", fullBoxHeader() + Data(count: 4) + Data("pict".utf8) + Data(count: 13)))

            var pitm = fullBoxHeader(version: idSize == 4 ? 1 : 0)
            pitm.appendUInt(primary, bytes: idSize)
            body.append(makeBox("pitm", pitm))

            var iloc = fullBoxHeader(version: idSize == 4 ? 2 : 1)
            iloc.append(contentsOf: [0x44, 0x00]) // 4-byte offsets and lengths, no base
            iloc.appendUInt(newLocations.count, bytes: idSize)
            for location in newLocations {
                iloc.appendUInt(location.id, bytes: idSize)
                iloc.appendUInt(location.construction, bytes: 2)
                iloc.appendUInt(0, bytes: 2) // this file
                iloc.appendUInt(1, bytes: 2) // one extent
                iloc.appendUInt(location.offset + (location.construction == 0 ? mediaStart : 0), bytes: 4)
                iloc.appendUInt(location.length, bytes: 4)
            }
            body.append(makeBox("iloc", iloc))

            var iinf = fullBoxHeader(version: idSize == 4 ? 1 : 0)
            iinf.appendUInt(kept.count, bytes: idSize)
            for id in kept {
                guard let item = meta.items[id] else { continue }
                var infe = fullBoxHeader(version: idSize == 4 ? 3 : 2, flags: item.isHidden ? 1 : 0)
                infe.appendUInt(id, bytes: idSize)
                infe.appendUInt(0, bytes: 2) // not protected
                infe.append(contentsOf: item.type.utf8)
                infe.append(0) // no name
                iinf.append(makeBox("infe", infe))
            }
            body.append(makeBox("iinf", iinf))

            if !references.isEmpty {
                var iref = fullBoxHeader(version: idSize == 4 ? 1 : 0)
                for reference in references {
                    var entry = Data()
                    entry.appendUInt(reference.from, bytes: idSize)
                    entry.appendUInt(reference.to.count, bytes: 2)
                    for id in reference.to { entry.appendUInt(id, bytes: idSize) }
                    iref.append(makeBox(reference.type, entry))
                }
                body.append(makeBox("iref", iref))
            }

            var ipco = Data()
            for index in usedProperties {
                let box = meta.properties[index - 1]
                ipco.append(makeBox(box.type, Data(bytes[box.body])))
            }
            let wideIndex = usedProperties.count > 0x7F
            var ipma = fullBoxHeader(version: idSize == 4 ? 1 : 0, flags: wideIndex ? 1 : 0)
            let described = associations.filter { !$0.list.isEmpty }
            ipma.appendUInt(described.count, bytes: 4)
            for (id, list) in described {
                ipma.appendUInt(id, bytes: idSize)
                ipma.appendUInt(list.count, bytes: 1)
                for association in list {
                    let essential = association.isEssential ? (wideIndex ? 0x8000 : 0x80) : 0
                    ipma.appendUInt((newIndex[association.property] ?? 0) | essential, bytes: wideIndex ? 2 : 1)
                }
            }
            body.append(makeBox("iprp", makeBox("ipco", ipco) + makeBox("ipma", ipma)))

            if !itemData.isEmpty { body.append(makeBox("idat", itemData)) }

            var groups = Data()
            for group in meta.alternates {
                let members = group.items.filter(keptSet.contains)
                guard members.count > 1 else { continue }
                var altr = fullBoxHeader()
                altr.appendUInt(group.id, bytes: 4)
                altr.appendUInt(members.count, bytes: 4)
                for id in members { altr.appendUInt(id, bytes: 4) }
                groups.append(makeBox("altr", altr))
            }
            if !groups.isEmpty { body.append(makeBox("grpl", groups)) }

            return makeBox("meta", body)
        }

        // Every field has a fixed width, so the size doesn't depend on offsets.
        var out = Data(capacity: bytes.count)
        out.append(contentsOf: bytes[fileType.start..<fileType.end])
        let mediaStart = out.count + makeMeta(mediaStart: 0).count + 8
        guard mediaStart + media.count <= Int(UInt32.max) else { throw Failure.unsupported }
        out.append(makeMeta(mediaStart: mediaStart))
        out.appendUInt(media.count + 8, bytes: 4)
        out.append(contentsOf: "mdat".utf8)
        out.append(media)

        let dropped = meta.items.filter { !keptSet.contains($0.key) }
        let droppedExtras = hasForeignBoxes || droppedProperties
        return MetadataStripper.Output(
            data: out,
            container: container,
            removedAnything: droppedExtras || !dropped.isEmpty,
            removedMoreThanEXIF: droppedExtras || dropped.contains { $0.value.type != "Exif" }
        )
    }

    // MARK: - Choosing items

    private static func itemsToKeep(
        primary: Int,
        meta: Meta,
        bytes: UnsafeRawBufferPointer
    ) throws -> Set<Int> {
        var sources: [Int: [Int]] = [:]
        for reference in meta.references where reference.type == "dimg" {
            sources[reference.from, default: []].append(contentsOf: reference.to)
        }

        var kept: Set<Int> = []
        func keep(_ id: Int) {
            guard kept.insert(id).inserted else { return }
            sources[id]?.forEach(keep)
        }
        keep(primary)

        // The HDR rendition: a tone map made from this picture and a gain map.
        for (id, item) in meta.items.sorted(by: { $0.key < $1.key })
        where item.type == "tmap" && sources[id]?.first == primary {
            keep(id)
        }

        for reference in meta.references where reference.type == "auxl" {
            guard reference.to.contains(where: kept.contains), !kept.contains(reference.from) else { continue }
            let isAlpha = try (meta.associations[reference.from] ?? []).contains { association in
                guard meta.properties.indices.contains(association.property - 1) else { return false }
                let box = meta.properties[association.property - 1]
                guard box.type == "auxC", box.body.count > 4 else { return false }
                return alphaTypes.contains(try string(in: (box.body.lowerBound + 4)..<box.body.upperBound, of: bytes))
            }
            if isAlpha { keep(reference.from) }
        }
        return kept
    }

    private static func string(in range: Range<Int>, of bytes: UnsafeRawBufferPointer) throws -> String {
        String(decoding: bytes[range].prefix { $0 != 0 }, as: UTF8.self)
    }

    // MARK: - Parsing

    private static func boxes(in range: Range<Int>, of bytes: UnsafeRawBufferPointer) throws -> [Box] {
        var result: [Box] = []
        var start = range.lowerBound
        while range.upperBound - start >= 8 {
            var reader = ByteReader(bytes, from: start, to: range.upperBound)
            var size = Int(try reader.uint32())
            let type = try reader.fourCC()
            if size == 1 {
                size = Int(clamping: try reader.uint(8))
            } else if size == 0 {
                size = range.upperBound - start
            }
            guard size >= reader.position - start, size <= range.upperBound - start else { throw Failure.malformed }
            result.append(Box(type: type, start: start, body: reader.position..<(start + size), end: start + size))
            start += size
        }
        return result
    }

    private static func parse(_ box: Box, of bytes: UnsafeRawBufferPointer) throws -> Meta {
        var meta = Meta()
        guard box.body.count >= 4 else { throw Failure.malformed }
        let children = try boxes(in: (box.body.lowerBound + 4)..<box.body.upperBound, of: bytes)
        meta.itemData = children.first { $0.type == "idat" }?.body

        for child in children {
            var reader = ByteReader(bytes, from: child.body.lowerBound, to: child.body.upperBound)
            switch child.type {
            case "pitm":
                let version = try reader.uint32() >> 24
                meta.primary = Int(try reader.uint(version == 0 ? 2 : 4))

            case "iinf":
                let version = try reader.uint32() >> 24
                _ = try reader.uint(version == 0 ? 2 : 4)
                for entry in try boxes(in: reader.position..<child.body.upperBound, of: bytes) where entry.type == "infe" {
                    var entryReader = ByteReader(bytes, from: entry.body.lowerBound, to: entry.body.upperBound)
                    let versionAndFlags = try entryReader.uint32()
                    let entryVersion = versionAndFlags >> 24
                    guard entryVersion == 2 || entryVersion == 3 else { throw Failure.unsupported }
                    let id = Int(try entryReader.uint(entryVersion == 2 ? 2 : 4))
                    let protection = try entryReader.uint16()
                    let type = try entryReader.fourCC()
                    meta.items[id] = Item(type: type, isHidden: versionAndFlags & 1 == 1, isProtected: protection != 0)
                }

            case "iloc":
                try parseLocations(&reader, into: &meta, fileSize: bytes.count)

            case "iref":
                let version = try reader.uint32() >> 24
                let idSize = version == 0 ? 2 : 4
                for entry in try boxes(in: reader.position..<child.body.upperBound, of: bytes) {
                    var entryReader = ByteReader(bytes, from: entry.body.lowerBound, to: entry.body.upperBound)
                    let from = Int(try entryReader.uint(idSize))
                    let count = Int(try entryReader.uint16())
                    let to = try (0..<count).map { _ in Int(try entryReader.uint(idSize)) }
                    meta.references.append(Reference(type: entry.type, from: from, to: to))
                }

            case "iprp":
                for entry in try boxes(in: child.body, of: bytes) {
                    if entry.type == "ipco" {
                        meta.properties = try boxes(in: entry.body, of: bytes)
                    } else if entry.type == "ipma" {
                        var entryReader = ByteReader(bytes, from: entry.body.lowerBound, to: entry.body.upperBound)
                        try parseAssociations(&entryReader, into: &meta)
                    }
                }

            case "grpl":
                for entry in try boxes(in: child.body, of: bytes) where entry.type == "altr" {
                    var entryReader = ByteReader(bytes, from: entry.body.lowerBound, to: entry.body.upperBound)
                    try entryReader.skip(4)
                    let id = Int(try entryReader.uint32())
                    let count = Int(try entryReader.uint32())
                    guard count <= entry.body.count / 4 else { throw Failure.malformed }
                    meta.alternates.append((id, try (0..<count).map { _ in Int(try entryReader.uint32()) }))
                }

            default:
                break
            }
        }
        return meta
    }

    private static func parseLocations(_ reader: inout ByteReader, into meta: inout Meta, fileSize: Int) throws {
        let version = try reader.uint32() >> 24
        guard version <= 2 else { throw Failure.unsupported }
        let sizes = try reader.uint16()
        let offsetSize = Int(sizes >> 12)
        let lengthSize = Int(sizes >> 8 & 0xF)
        let baseSize = Int(sizes >> 4 & 0xF)
        let indexSize = version == 0 ? 0 : Int(sizes & 0xF)
        guard [offsetSize, lengthSize, baseSize, indexSize].allSatisfy({ [0, 4, 8].contains($0) }) else {
            throw Failure.malformed
        }

        let count = Int(try reader.uint(version < 2 ? 2 : 4))
        for _ in 0..<count {
            let id = Int(try reader.uint(version < 2 ? 2 : 4))
            var location = Location()
            if version > 0 { location.construction = Int(try reader.uint16() & 0xF) }
            let isExternal = try reader.uint16() != 0
            let base = try reader.uint(baseSize)
            let extentCount = Int(try reader.uint16())

            let area = location.construction == 1 ? meta.itemData : 0..<fileSize
            for _ in 0..<extentCount {
                try reader.skip(indexSize)
                let offset = try reader.uint(offsetSize)
                let length = Int(clamping: try reader.uint(lengthSize))
                // Data in another file, built from other items, or "the rest
                // of the file": legal, but not something cameras write.
                guard !isExternal, location.construction <= 1, length > 0 else { throw Failure.unsupported }
                let (relative, overflow) = base.addingReportingOverflow(offset)
                guard !overflow, let area, relative <= UInt64(area.count), length <= area.count - Int(relative) else {
                    throw Failure.malformed
                }
                let start = area.lowerBound + Int(relative)
                location.extents.append(start..<(start + length))
            }
            meta.locations[id] = location
        }
    }

    private static func parseAssociations(_ reader: inout ByteReader, into meta: inout Meta) throws {
        let versionAndFlags = try reader.uint32()
        let idSize = versionAndFlags >> 24 == 0 ? 2 : 4
        let isWide = versionAndFlags & 1 == 1
        let count = Int(try reader.uint32())
        for _ in 0..<count {
            let id = Int(try reader.uint(idSize))
            for _ in 0..<Int(try reader.uint8()) {
                let value = Int(try reader.uint(isWide ? 2 : 1))
                let essentialBit = isWide ? 0x8000 : 0x80
                meta.associations[id, default: []].append(
                    Association(property: value & (essentialBit - 1), isEssential: value & essentialBit != 0)
                )
            }
        }
    }

    // MARK: - Writing

    private static func makeBox(_ type: String, _ body: Data) -> Data {
        var box = Data(capacity: body.count + 8)
        box.appendUInt(body.count + 8, bytes: 4)
        box.append(contentsOf: type.unicodeScalars.map { UInt8($0.value) })
        box.append(body)
        return box
    }

    private static func fullBoxHeader(version: Int = 0, flags: Int = 0) -> Data {
        var header = Data()
        header.appendUInt(version << 24 | flags, bytes: 4)
        return header
    }
}
