//
//  PhotoFindings.swift
//  Veilix
//
//  What a photo file tells besides the picture, in the terms a person cares
//  about: where, when, with what, and the rest. Reads with ImageIO, which
//  brings EXIF, IPTC, XMP and PNG text together. The same reader checks a
//  cleaned file, independently of the code that rebuilt it.
//

import Foundation
import ImageIO

nonisolated struct PhotoFindings: Equatable, Sendable {
    struct Coordinate: Equatable, Sendable {
        let latitude: Double
        let longitude: Double
    }

    enum Other: CaseIterable, Sendable {
        case author, caption, software, technical
    }

    var hasLocation = false
    var coordinate: Coordinate?
    /// Place names typed into IPTC or XMP.
    var placeName: String?
    var hasDate = false
    var date: Date?
    var device: String?
    var other: Set<Other> = []

    var isEmpty: Bool { !hasLocation && !hasDate && device == nil && other.isEmpty }

    init() {}

    /// `hasUnlistedParts`: the container holds something this reader doesn't
    /// show, such as a thumbnail or the video of a motion photo.
    init(source: CGImageSource, hasUnlistedParts: Bool) {
        let index = CGImageSourceGetPrimaryImageIndex(source)
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any] ?? [:]
        let metadata = CGImageSourceCopyMetadataAtIndex(source, index, nil)

        func group(_ key: CFString) -> [CFString: Any] { properties[key] as? [CFString: Any] ?? [:] }
        func text(_ value: Any?) -> String? {
            let string: String?
            switch value {
            case let value as String: string = value
            case let value as [Any]: string = value.compactMap { $0 as? String }.joined(separator: ", ")
            case let value as NSNumber: string = value.stringValue
            default: string = nil
            }
            let trimmed = string?.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
            return trimmed?.isEmpty == false ? trimmed : nil
        }
        func xmp(_ path: String) -> String? {
            metadata.flatMap { CGImageMetadataCopyStringValueWithPath($0, nil, path as CFString) }.flatMap { text($0 as String) }
        }
        func first(_ candidates: String?...) -> String? { candidates.lazy.compactMap { $0 }.first }

        let gps = group(kCGImagePropertyGPSDictionary)
        let exif = group(kCGImagePropertyExifDictionary)
        let exifAux = group(kCGImagePropertyExifAuxDictionary)
        let tiff = group(kCGImagePropertyTIFFDictionary)
        let iptc = group(kCGImagePropertyIPTCDictionary)
        let png = group(kCGImagePropertyPNGDictionary)

        // Where
        if let latitude = gps[kCGImagePropertyGPSLatitude] as? Double,
           let longitude = gps[kCGImagePropertyGPSLongitude] as? Double {
            coordinate = Coordinate(
                latitude: gps[kCGImagePropertyGPSLatitudeRef] as? String == "S" ? -abs(latitude) : latitude,
                longitude: gps[kCGImagePropertyGPSLongitudeRef] as? String == "W" ? -abs(longitude) : longitude
            )
        }
        let places = [
            text(iptc[kCGImagePropertyIPTCSubLocation]) ?? xmp("Iptc4xmpCore:Location"),
            text(iptc[kCGImagePropertyIPTCCity]) ?? xmp("photoshop:City"),
            text(iptc[kCGImagePropertyIPTCProvinceState]) ?? xmp("photoshop:State"),
            text(iptc[kCGImagePropertyIPTCCountryPrimaryLocationName]) ?? xmp("photoshop:Country"),
        ].compactMap { $0 }
        placeName = places.isEmpty ? nil : places.joined(separator: ", ")
        hasLocation = coordinate != nil || placeName != nil || xmp("exif:GPSLatitude") != nil

        // When
        let dateText = first(
            text(exif[kCGImagePropertyExifDateTimeOriginal]),
            text(exif[kCGImagePropertyExifDateTimeDigitized]),
            text(tiff[kCGImagePropertyTIFFDateTime]),
            text(iptc[kCGImagePropertyIPTCDateCreated]),
            text(png[kCGImagePropertyPNGCreationTime]),
            text(png[kCGImagePropertyPNGModificationTime]),
            xmp("photoshop:DateCreated"),
            xmp("xmp:CreateDate"),
            xmp("xmp:ModifyDate"),
            text(gps[kCGImagePropertyGPSDateStamp])
        )
        hasDate = dateText != nil
        date = dateText.flatMap(Self.parseDate)

        // With what
        let make = text(tiff[kCGImagePropertyTIFFMake])
        let model = text(tiff[kCGImagePropertyTIFFModel])
        if let make, let model {
            // Some makers repeat their name: "NIKON CORPORATION" + "NIKON D90".
            let brand = make.lowercased().prefix { $0 != " " }
            device = model.lowercased().hasPrefix(brand) ? model : "\(make) \(model)"
        } else {
            device = first(
                model, make,
                text(tiff[kCGImagePropertyTIFFHostComputer]),
                text(exif[kCGImagePropertyExifLensModel]),
                text(exif[kCGImagePropertyExifBodySerialNumber]),
                text(exifAux[kCGImagePropertyExifAuxLensModel])
            )
        }

        // The rest
        let author = first(
            text(tiff[kCGImagePropertyTIFFArtist]), text(tiff[kCGImagePropertyTIFFCopyright]),
            text(exif[kCGImagePropertyExifCameraOwnerName]), text(exifAux[kCGImagePropertyExifAuxOwnerName]),
            text(iptc[kCGImagePropertyIPTCByline]), text(iptc[kCGImagePropertyIPTCCopyrightNotice]),
            text(png[kCGImagePropertyPNGAuthor]), text(png[kCGImagePropertyPNGCopyright]),
            xmp("dc:creator[1]"), xmp("dc:rights")
        )
        let caption = first(
            text(tiff[kCGImagePropertyTIFFImageDescription]), text(exif[kCGImagePropertyExifUserComment]),
            text(iptc[kCGImagePropertyIPTCCaptionAbstract]), text(iptc[kCGImagePropertyIPTCObjectName]),
            text(iptc[kCGImagePropertyIPTCHeadline]), text(iptc[kCGImagePropertyIPTCKeywords]),
            text(png[kCGImagePropertyPNGDescription]), text(png[kCGImagePropertyPNGTitle]),
            text(png[kCGImagePropertyPNGComment]),
            xmp("dc:description"), xmp("dc:title"), xmp("dc:subject[1]")
        )
        let software = first(
            text(tiff[kCGImagePropertyTIFFSoftware]), text(png[kCGImagePropertyPNGSoftware]), xmp("xmp:CreatorTool")
        )
        if author != nil { other.insert(.author) }
        if caption != nil { other.insert(.caption) }
        if software != nil { other.insert(.software) }
        // Whatever the rows above don't explain.
        let hasUnnamedFields = !Self.leftovers(properties: properties, metadata: metadata).isEmpty
        if !Self.technicalKeys(in: properties).isEmpty || (isEmpty && (hasUnlistedParts || hasUnnamedFields)) {
            other.insert(.technical)
        }
    }

    // MARK: - Checking a cleaned file

    /// Names of metadata fields a cleaned file must not have. Empty means the
    /// file holds nothing but what describes the picture itself.
    static func leftovers(in source: CGImageSource) -> [String] {
        let fields = (0..<max(1, CGImageSourceGetCount(source))).flatMap { index in
            leftovers(
                properties: CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any] ?? [:],
                metadata: CGImageSourceCopyMetadataAtIndex(source, index, nil)
            )
        }
        let thumbnails = contents(of: source).contains { ($0[kCGImagePropertyThumbnailImages] as? [Any])?.isEmpty == false }
        // Transparency isn't listed as auxiliary data; a gain map is part of
        // an HDR picture. Depth maps and portrait mattes are neither.
        let auxiliary = auxiliaryTypes(in: source).filter { !$0.contains("GainMap") }
        return fields + (thumbnails ? ["thumbnail"] : []) + auxiliary
    }

    /// Names of extra image data stored next to the picture.
    static func auxiliaryTypes(in source: CGImageSource) -> [String] {
        contents(of: source)
            .compactMap { $0[kCGImagePropertyAuxiliaryData] as? [[CFString: Any]] }
            .joined()
            .compactMap { $0[kCGImagePropertyAuxiliaryDataType] as? String }
    }

    private static func contents(of source: CGImageSource) -> [[CFString: Any]] {
        let file = CGImageSourceCopyProperties(source, nil) as? [CFString: Any]
        let contents = file?[kCGImagePropertyFileContentsDictionary] as? [CFString: Any]
        return contents?[kCGImagePropertyImages] as? [[CFString: Any]] ?? []
    }

    /// Fields ImageIO derives from the picture data, or that only affect how
    /// it's drawn.
    private static let pictureFields: Set<String> = [
        // EXIF
        "ColorSpace", "PixelXDimension", "PixelYDimension", "ComponentsConfiguration",
        "ExifVersion", "FlashPixVersion",
        // TIFF
        "Orientation", "XResolution", "YResolution", "ResolutionUnit", "ResolutionUnits",
        "TileWidth", "TileLength", "PhotometricInterpretation", "Compression",
        // PNG
        "InterlaceType", "Gamma", "sRGBIntent", "Chromaticities", "XPixelsPerMeter", "YPixelsPerMeter",
        "PixelsAspectRatio", "Transparency", "BackgroundColor",
        "LoopCount", "DelayTime", "UnclampedDelayTime", "FrameInfo", "CanvasPixelWidth", "CanvasPixelHeight",
        "HasGlobalColorMap",
    ]

    /// Top-level groups that hold metadata. Others describe the picture.
    private static let metadataGroups: [CFString] = [
        kCGImagePropertyExifDictionary, kCGImagePropertyExifAuxDictionary, kCGImagePropertyTIFFDictionary,
        kCGImagePropertyGPSDictionary, kCGImagePropertyIPTCDictionary, kCGImagePropertyPNGDictionary,
        kCGImageProperty8BIMDictionary, kCGImagePropertyDNGDictionary, kCGImagePropertyCIFFDictionary,
        kCGImagePropertyRawDictionary,
    ]

    private static func leftovers(properties: [CFString: Any], metadata: CGImageMetadata?) -> [String] {
        var found: [String] = []
        for (key, value) in properties {
            let name = key as String
            if name.hasPrefix("{Maker") || name.hasPrefix("{Picture") {
                found.append(name)
            } else if metadataGroups.contains(key), let group = value as? [CFString: Any] {
                found += group.keys.map { $0 as String }.filter { !pictureFields.contains($0) }.map { "\(name).\($0)" }
            }
        }
        if let metadata {
            CGImageMetadataEnumerateTagsUsingBlock(metadata, nil, nil) { path, tag in
                let name = CGImageMetadataTagCopyName(tag).map { $0 as String } ?? ""
                if !pictureFields.contains(name) { found.append(path as String) }
                return true
            }
        }
        return found.sorted()
    }

    /// Camera settings, maker notes and other fields with no row of their own.
    private static func technicalKeys(in properties: [CFString: Any]) -> [String] {
        let explained: Set<String> = Set([
            kCGImagePropertyExifDateTimeOriginal, kCGImagePropertyExifDateTimeDigitized,
            kCGImagePropertyExifUserComment, kCGImagePropertyExifCameraOwnerName,
            kCGImagePropertyExifSubsecTime, kCGImagePropertyExifSubsecTimeOriginal,
            kCGImagePropertyExifSubsecTimeDigitized, kCGImagePropertyExifOffsetTime,
            kCGImagePropertyExifOffsetTimeOriginal, kCGImagePropertyExifOffsetTimeDigitized,
        ].map { $0 as String })
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        return exif.keys.map { $0 as String }.filter { !pictureFields.contains($0) && !explained.contains($0) }
            + properties.keys.map { $0 as String }.filter { $0.hasPrefix("{Maker") }
    }

    // MARK: - Dates

    private static func parseDate(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        // EXIF gives local time with no zone; it's shown the way it was written.
        formatter.timeZone = .current
        for format in ["yyyy:MM:dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm:ss", "yyyy:MM:dd", "yyyy-MM-dd", "yyyyMMdd"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: text) { return date }
        }
        // ISO 8601 with fractions or a zone: the first 19 characters are enough.
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return formatter.date(from: String(text.prefix(19)))
    }
}
