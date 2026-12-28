//
//  CompressionService.swift
//  Veilix
//

import Foundation
import Compression

nonisolated enum CompressionService {
    /// Upper bound for an unpacked payload. A few hundred KB hidden in an image
    /// can otherwise expand to gigabytes and get the app killed for memory use.
    static let maxDecompressedSize = 256 * 1024 * 1024

    static func compress(_ data: Data, using algo: CompressionAlgorithm) throws -> Data {
        guard let raw = algo.rawAlgorithm else { return data }
        return try perform(data: data, operation: COMPRESSION_STREAM_ENCODE, algorithm: raw)
    }

    static func decompress(_ data: Data, using algo: CompressionAlgorithm) throws -> Data {
        guard let raw = algo.rawAlgorithm else { return data }
        return try perform(
            data: data,
            operation: COMPRESSION_STREAM_DECODE,
            algorithm: raw,
            maxOutputSize: maxDecompressedSize
        )
    }

    private static let bufferSize = 64 * 1024

    private static func perform(
        data: Data,
        operation: compression_stream_operation,
        algorithm: compression_algorithm,
        maxOutputSize: Int? = nil
    ) throws -> Data {
        guard !data.isEmpty else { return Data() }

        let streamPtr = UnsafeMutablePointer<compression_stream>.allocate(capacity: 1)
        defer { streamPtr.deallocate() }

        var status = compression_stream_init(streamPtr, operation, algorithm)
        guard status != COMPRESSION_STATUS_ERROR else {
            throw operation == COMPRESSION_STREAM_ENCODE
                ? StegoError.compressionFailed
                : StegoError.decompressionFailed
        }
        defer { compression_stream_destroy(streamPtr) }

        let destBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        defer { destBuffer.deallocate() }

        var output = Data()

        let result: Data = try data.withUnsafeBytes { (rawPtr: UnsafeRawBufferPointer) -> Data in
            guard let srcBase = rawPtr.bindMemory(to: UInt8.self).baseAddress else {
                throw StegoError.compressionFailed
            }
            streamPtr.pointee.src_ptr = srcBase
            streamPtr.pointee.src_size = data.count
            streamPtr.pointee.dst_ptr = destBuffer
            streamPtr.pointee.dst_size = bufferSize

            let flags = Int32(COMPRESSION_STREAM_FINALIZE.rawValue)

            while true {
                status = compression_stream_process(streamPtr, flags)
                switch status {
                case COMPRESSION_STATUS_OK, COMPRESSION_STATUS_END:
                    let written = bufferSize - streamPtr.pointee.dst_size
                    if let maxOutputSize, output.count + written > maxOutputSize {
                        throw StegoError.decompressionFailed
                    }
                    if written > 0 {
                        output.append(destBuffer, count: written)
                    }
                    streamPtr.pointee.dst_ptr = destBuffer
                    streamPtr.pointee.dst_size = bufferSize
                    if status == COMPRESSION_STATUS_END {
                        return output
                    }
                case COMPRESSION_STATUS_ERROR:
                    throw operation == COMPRESSION_STREAM_ENCODE
                        ? StegoError.compressionFailed
                        : StegoError.decompressionFailed
                default:
                    throw operation == COMPRESSION_STREAM_ENCODE
                        ? StegoError.compressionFailed
                        : StegoError.decompressionFailed
                }
            }
        }

        return result
    }
}

private nonisolated extension CompressionAlgorithm {
    var rawAlgorithm: compression_algorithm? {
        switch self {
        case .none: return nil
        case .zlib: return COMPRESSION_ZLIB
        case .lzfse: return COMPRESSION_LZFSE
        case .lzma: return COMPRESSION_LZMA
        }
    }
}
