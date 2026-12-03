//
//  ArchiveScanner.swift
//  PreviewCore
//

import Darwin
import Foundation

public enum ArchiveScanError: LocalizedError, Equatable, Sendable {
    case libraryUnavailable
    case encryptedHeaders
    case unreadableArchive(String)

    public var errorDescription: String? {
        switch self {
        case .libraryUnavailable:
            return PreviewPreferencesStore.localizedCore(
                "Archive preview is unavailable on this system.",
                comment: "Archive preview libarchive load failure"
            )
        case .encryptedHeaders:
            return PreviewPreferencesStore.localizedCore(
                "This archive is password-protected and its file list is encrypted.",
                comment: "Encrypted archive header message"
            )
        case .unreadableArchive(let detail):
            if detail.isEmpty {
                return PreviewPreferencesStore.localizedCore(
                    "Unable to read archive contents.",
                    comment: "Generic unreadable archive error"
                )
            }
            return detail
        }
    }
}

public struct ArchiveScanResult: Sendable {
    public let archiveFileSize: Int64
    public let rawEntries: [ArchiveRawEntry]
    public let isTruncated: Bool

    public init(
        archiveFileSize: Int64,
        rawEntries: [ArchiveRawEntry],
        isTruncated: Bool
    ) {
        self.archiveFileSize = archiveFileSize
        self.rawEntries = rawEntries
        self.isTruncated = isTruncated
    }
}

public enum ArchiveScanner {
    private static let archiveEOF: CInt = 1
    private static let archiveOK: CInt = 0
    private static let archiveWarn: CInt = -20
    private static let fileTypeMask: mode_t = 0o170000
    private static let directoryFileType: mode_t = 0o040000
    private static let readBlockSize = 65_536
    private static let maxRawStreamMeasureBytes = 4 * 1024 * 1024
    public static let defaultMaxContainerSkipBytes: Int64 = 256 * 1024 * 1024
    private static let maxEntryPathBytes = 4_096

    private struct LibArchiveSymbols: @unchecked Sendable {
        let readNew: @convention(c) () -> OpaquePointer?
        let supportFilterAll: @convention(c) (OpaquePointer?) -> CInt
        let supportFormatAll: @convention(c) (OpaquePointer?) -> CInt
        let supportFormatRaw: @convention(c) (OpaquePointer?) -> CInt
        let openFilename: @convention(c) (OpaquePointer?, UnsafePointer<CChar>?, Int) -> CInt
        let nextHeader: @convention(c) (OpaquePointer?, UnsafeMutablePointer<OpaquePointer?>?) -> CInt
        let dataSkip: @convention(c) (OpaquePointer?) -> CInt
        let readData: @convention(c) (OpaquePointer?, UnsafeMutableRawPointer?, Int) -> Int
        let readFree: @convention(c) (OpaquePointer?) -> CInt
        let errorString: @convention(c) (OpaquePointer?) -> UnsafePointer<CChar>?
        let hasEncryptedEntries: (@convention(c) (OpaquePointer?) -> CInt)?
        let filterCode: (@convention(c) (OpaquePointer?, CInt) -> CInt)?

        let entryPathnameUTF8: @convention(c) (OpaquePointer?) -> UnsafePointer<CChar>?
        let entryPathnameWide: (@convention(c) (OpaquePointer?) -> UnsafePointer<Int32>?)?
        let entryPathname: @convention(c) (OpaquePointer?) -> UnsafePointer<CChar>?
        let entryFiletype: @convention(c) (OpaquePointer?) -> mode_t
        let entrySize: @convention(c) (OpaquePointer?) -> Int64
        let entrySizeIsSet: @convention(c) (OpaquePointer?) -> CInt
        let entryMtime: @convention(c) (OpaquePointer?) -> time_t
        let entryMtimeIsSet: @convention(c) (OpaquePointer?) -> CInt
        let entryIsEncrypted: (@convention(c) (OpaquePointer?) -> CInt)?

        static func load() -> Self? {
            guard let handle = dlopen("/usr/lib/libarchive.2.dylib", RTLD_LAZY) else {
                return nil
            }

            func symbol<T>(_ name: String, as _: T.Type) -> T? {
                guard let ptr = dlsym(handle, name) else { return nil }
                return unsafeBitCast(ptr, to: T.self)
            }

            guard
                let readNew = symbol("archive_read_new", as: (@convention(c) () -> OpaquePointer?).self),
                let supportFilterAll = symbol("archive_read_support_filter_all", as: (@convention(c) (OpaquePointer?) -> CInt).self),
                let supportFormatAll = symbol("archive_read_support_format_all", as: (@convention(c) (OpaquePointer?) -> CInt).self),
                let supportFormatRaw = symbol("archive_read_support_format_raw", as: (@convention(c) (OpaquePointer?) -> CInt).self),
                let openFilename = symbol("archive_read_open_filename", as: (@convention(c) (OpaquePointer?, UnsafePointer<CChar>?, Int) -> CInt).self),
                let nextHeader = symbol("archive_read_next_header", as: (@convention(c) (OpaquePointer?, UnsafeMutablePointer<OpaquePointer?>?) -> CInt).self),
                let dataSkip = symbol("archive_read_data_skip", as: (@convention(c) (OpaquePointer?) -> CInt).self),
                let readData = symbol("archive_read_data", as: (@convention(c) (OpaquePointer?, UnsafeMutableRawPointer?, Int) -> Int).self),
                let readFree = symbol("archive_read_free", as: (@convention(c) (OpaquePointer?) -> CInt).self),
                let errorString = symbol("archive_error_string", as: (@convention(c) (OpaquePointer?) -> UnsafePointer<CChar>?).self),
                let entryPathnameUTF8 = symbol("archive_entry_pathname_utf8", as: (@convention(c) (OpaquePointer?) -> UnsafePointer<CChar>?).self),
                let entryPathname = symbol("archive_entry_pathname", as: (@convention(c) (OpaquePointer?) -> UnsafePointer<CChar>?).self),
                let entryFiletype = symbol("archive_entry_filetype", as: (@convention(c) (OpaquePointer?) -> mode_t).self),
                let entrySize = symbol("archive_entry_size", as: (@convention(c) (OpaquePointer?) -> Int64).self),
                let entrySizeIsSet = symbol("archive_entry_size_is_set", as: (@convention(c) (OpaquePointer?) -> CInt).self),
                let entryMtime = symbol("archive_entry_mtime", as: (@convention(c) (OpaquePointer?) -> time_t).self),
                let entryMtimeIsSet = symbol("archive_entry_mtime_is_set", as: (@convention(c) (OpaquePointer?) -> CInt).self)
            else {
                dlclose(handle)
                return nil
            }

            let hasEncryptedEntries = symbol(
                "archive_read_has_encrypted_entries",
                as: (@convention(c) (OpaquePointer?) -> CInt).self
            )
            let filterCode = symbol(
                "archive_filter_code",
                as: (@convention(c) (OpaquePointer?, CInt) -> CInt).self
            )
            let entryPathnameWide = symbol(
                "archive_entry_pathname_w",
                as: (@convention(c) (OpaquePointer?) -> UnsafePointer<Int32>?).self
            )
            let entryIsEncrypted = symbol(
                "archive_entry_is_encrypted",
                as: (@convention(c) (OpaquePointer?) -> CInt).self
            )

            return Self(
                readNew: readNew,
                supportFilterAll: supportFilterAll,
                supportFormatAll: supportFormatAll,
                supportFormatRaw: supportFormatRaw,
                openFilename: openFilename,
                nextHeader: nextHeader,
                dataSkip: dataSkip,
                readData: readData,
                readFree: readFree,
                errorString: errorString,
                hasEncryptedEntries: hasEncryptedEntries,
                filterCode: filterCode,
                entryPathnameUTF8: entryPathnameUTF8,
                entryPathnameWide: entryPathnameWide,
                entryPathname: entryPathname,
                entryFiletype: entryFiletype,
                entrySize: entrySize,
                entrySizeIsSet: entrySizeIsSet,
                entryMtime: entryMtime,
                entryMtimeIsSet: entryMtimeIsSet,
                entryIsEncrypted: entryIsEncrypted
            )
        }
    }

    private static let lib = LibArchiveSymbols.load()

    public static func scan(
        url: URL,
        format: PreviewArchiveFormat,
        maxContainerSkipBytes: Int64 = defaultMaxContainerSkipBytes
    ) throws -> ArchiveScanResult {
        guard let lib else {
            throw ArchiveScanError.libraryUnavailable
        }

        let resourceValues = try? url.resourceValues(forKeys: [
            .fileSizeKey,
            .contentModificationDateKey
        ])
        let archiveFileSize = Int64(resourceValues?.fileSize ?? 0)
        let archiveModifiedDate = resourceValues?.contentModificationDate

        if format.isSingleFileCompression {
            do {
                let containerResult = try scanContainer(
                    url: url,
                    format: format,
                    archiveFileSize: archiveFileSize,
                    maxContainerSkipBytes: maxContainerSkipBytes,
                    lib: lib
                )
                if !containerResult.rawEntries.isEmpty {
                    return containerResult
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                // Fall back to raw single-stream inspection when container parsing fails.
            }
            return try scanRawCompressedStream(
                url: url,
                format: format,
                archiveFileSize: archiveFileSize,
                fallbackDate: archiveModifiedDate,
                lib: lib
            )
        }

        return try scanContainer(
            url: url,
            format: format,
            archiveFileSize: archiveFileSize,
            maxContainerSkipBytes: maxContainerSkipBytes,
            lib: lib
        )
    }

    private static func scanContainer(
        url: URL,
        format: PreviewArchiveFormat,
        archiveFileSize: Int64,
        maxContainerSkipBytes: Int64,
        lib: LibArchiveSymbols
    ) throws -> ArchiveScanResult {
        guard let archive = lib.readNew() else {
            throw ArchiveScanError.libraryUnavailable
        }
        defer { _ = lib.readFree(archive) }

        _ = lib.supportFilterAll(archive)
        _ = lib.supportFormatAll(archive)

        let openStatus = url.path.withCString { cPath in
            lib.openFilename(archive, cPath, readBlockSize)
        }
        guard openStatus == archiveOK || openStatus == archiveWarn else {
            throw classifiedError(from: archive, lib: lib)
        }

        var entries: [ArchiveRawEntry] = []
        var isTruncated = false
        var cumulativeSkippedBytes: Int64 = 0
        let formatUsesStreamingSkip: Bool
        switch format {
        case .tarGzip, .tarBzip2, .tarXZ, .tarLZMA, .tarLzip, .tarCompress,
             .gzip, .bzip2, .xz, .lzma, .lzip, .compress, .rpm:
            formatUsesStreamingSkip = true
        case .zip, .ipa, .apk, .aab, .jar, .war, .ear, .whl, .vsix, .xpi, .crx, .nupkg,
             .rar, .sevenZip, .tar, .pkg, .xar, .iso, .deb, .cab, .cpio, .lha:
            formatUsesStreamingSkip = false
        }

        var usesStreamingDecompressionSkip = formatUsesStreamingSkip || ((lib.filterCode?(archive, 0) ?? 0) != 0)
        var skipBuffer = usesStreamingDecompressionSkip ? [UInt8](repeating: 0, count: readBlockSize) : []

        while true {
            try BackgroundWork.checkCancellation()

            var entryPtr: OpaquePointer?
            let status = lib.nextHeader(archive, &entryPtr)
            if status == archiveEOF {
                break
            }
            if status != archiveOK && status != archiveWarn {
                if entries.isEmpty {
                    throw classifiedError(from: archive, lib: lib)
                }
                isTruncated = true
                break
            }

            if !usesStreamingDecompressionSkip, (lib.filterCode?(archive, 0) ?? 0) != 0 {
                usesStreamingDecompressionSkip = true
            }

            guard let entry = entryPtr else { continue }

            if entries.count >= ArchiveTreeBuilder.maximumEntries {
                isTruncated = true
                break
            }

            let entrySizeIsSet = lib.entrySizeIsSet(entry) != 0
            let rawEntrySize = entrySizeIsSet ? max(0, lib.entrySize(entry)) : 0
            let fileType = lib.entryFiletype(entry) & fileTypeMask
            let isExplicitDirectory = fileType == directoryFileType

            if let path = decodeEntryPath(entry, lib: lib), !path.isEmpty {
                let isDir = isExplicitDirectory || path.hasSuffix("/") || path.hasSuffix("\\")
                let uncompressedSize: Int64? = entrySizeIsSet
                    ? rawEntrySize
                    : (isDir ? nil : 0)
                let modifiedDate: Date? = lib.entryMtimeIsSet(entry) != 0
                    ? Date(timeIntervalSince1970: TimeInterval(lib.entryMtime(entry)))
                    : nil
                let isEncrypted = (lib.entryIsEncrypted?(entry) ?? 0) != 0

                entries.append(ArchiveRawEntry(
                    path: path,
                    isDirectory: isDir,
                    uncompressedSize: uncompressedSize,
                    modifiedDate: modifiedDate,
                    isEncrypted: isEncrypted
                ))
            }

            if usesStreamingDecompressionSkip {
                if entrySizeIsSet && rawEntrySize == 0 {
                    continue
                }
                if entrySizeIsSet, rawEntrySize > maxContainerSkipBytes - cumulativeSkippedBytes {
                    isTruncated = true
                    break
                }
                if skipBuffer.isEmpty {
                    skipBuffer = [UInt8](repeating: 0, count: readBlockSize)
                }
                let budgetRemaining = maxContainerSkipBytes - cumulativeSkippedBytes
                let skipResult = try skipEntryData(
                    archive: archive,
                    lib: lib,
                    buffer: &skipBuffer,
                    budgetRemaining: budgetRemaining
                )
                cumulativeSkippedBytes += skipResult.skippedBytes
                if skipResult.shouldStop {
                    isTruncated = true
                    break
                }
            } else {
                let skipStatus = lib.dataSkip(archive)
                if skipStatus != archiveOK && skipStatus != archiveWarn {
                    isTruncated = true
                    break
                }
            }
        }

        return ArchiveScanResult(
            archiveFileSize: archiveFileSize,
            rawEntries: entries,
            isTruncated: isTruncated
        )
    }

    private static func skipEntryData(
        archive: OpaquePointer,
        lib: LibArchiveSymbols,
        buffer: inout [UInt8],
        budgetRemaining: Int64
    ) throws -> (skippedBytes: Int64, shouldStop: Bool) {
        var skipped: Int64 = 0
        while true {
            try BackgroundWork.checkCancellation()
            let bytesRead = buffer.withUnsafeMutableBytes { rawBuffer in
                lib.readData(archive, rawBuffer.baseAddress, rawBuffer.count)
            }
            if bytesRead == 0 {
                return (skipped, false)
            }
            if bytesRead < 0 {
                return (skipped, true)
            }
            skipped += Int64(bytesRead)
            if skipped > budgetRemaining {
                return (skipped, true)
            }
        }
    }

    private static func scanRawCompressedStream(
        url: URL,
        format: PreviewArchiveFormat,
        archiveFileSize: Int64,
        fallbackDate: Date?,
        lib: LibArchiveSymbols
    ) throws -> ArchiveScanResult {
        guard let archive = lib.readNew() else {
            throw ArchiveScanError.libraryUnavailable
        }
        defer { _ = lib.readFree(archive) }

        _ = lib.supportFilterAll(archive)
        _ = lib.supportFormatRaw(archive)

        let openStatus = url.path.withCString { cPath in
            lib.openFilename(archive, cPath, readBlockSize)
        }
        guard openStatus == archiveOK || openStatus == archiveWarn else {
            throw classifiedError(from: archive, lib: lib)
        }

        var entryPtr: OpaquePointer?
        let status = lib.nextHeader(archive, &entryPtr)
        guard (status == archiveOK || status == archiveWarn), let entry = entryPtr else {
            throw classifiedError(from: archive, lib: lib)
        }

        // ARCHIVE_FILTER_NONE (0) means the input was not compressed (e.g., plain text or corrupt header).
        if let filterCode = lib.filterCode, filterCode(archive, 0) == 0 {
            throw ArchiveScanError.unreadableArchive("")
        }

        let inferredName = PreviewTargetClassifier.inferredInnerFilename(
            for: url.lastPathComponent,
            format: format
        )
        let headerName = decodeEntryPath(entry, lib: lib)
        let resolvedName: String
        if let headerName, !headerName.isEmpty, headerName != "data" {
            resolvedName = headerName
        } else {
            resolvedName = inferredName
        }

        let modifiedDate: Date? = lib.entryMtimeIsSet(entry) != 0
            ? Date(timeIntervalSince1970: TimeInterval(lib.entryMtime(entry)))
            : fallbackDate

        let measuredSize: Int64?
        if lib.entrySizeIsSet(entry) != 0 {
            measuredSize = max(0, lib.entrySize(entry))
        } else {
            measuredSize = try measureStreamSizeIfBounded(archive: archive, lib: lib)
        }

        let rawEntry = ArchiveRawEntry(
            path: resolvedName,
            isDirectory: false,
            uncompressedSize: measuredSize,
            modifiedDate: modifiedDate,
            isEncrypted: (lib.entryIsEncrypted?(entry) ?? 0) != 0
        )

        return ArchiveScanResult(
            archiveFileSize: archiveFileSize,
            rawEntries: [rawEntry],
            isTruncated: false
        )
    }

    private static func measureStreamSizeIfBounded(
        archive: OpaquePointer,
        lib: LibArchiveSymbols
    ) throws -> Int64? {
        var total: Int64 = 0
        var buffer = [UInt8](repeating: 0, count: readBlockSize)
        while true {
            try BackgroundWork.checkCancellation()
            let bytesRead = buffer.withUnsafeMutableBytes { rawBuffer in
                lib.readData(archive, rawBuffer.baseAddress, rawBuffer.count)
            }
            if bytesRead == 0 {
                return total
            }
            if bytesRead < 0 {
                throw classifiedError(from: archive, lib: lib)
            }
            total += Int64(bytesRead)
            if total > Int64(maxRawStreamMeasureBytes) {
                return nil
            }
        }
    }

    private static func decodeEntryPath(
        _ entry: OpaquePointer,
        lib: LibArchiveSymbols
    ) -> String? {
        if let utf8Ptr = lib.entryPathnameUTF8(entry) {
            let length = strnlen(utf8Ptr, maxEntryPathBytes)
            if length > 0 {
                let data = Data(bytes: utf8Ptr, count: length)
                let decoded = BoundedFileReader.decodeUTF8Prefix(from: data, isTruncated: length == maxEntryPathBytes)
                if !decoded.isEmpty {
                    return decoded.precomposedStringWithCanonicalMapping
                }
            }
        }

        if let rawPtr = lib.entryPathname(entry) {
            let length = strnlen(rawPtr, maxEntryPathBytes)
            if length > 0 {
                let data = Data(bytes: rawPtr, count: length)
                if let utf8 = String(data: data, encoding: .utf8), !utf8.isEmpty {
                    return utf8.precomposedStringWithCanonicalMapping
                }
                let cp949 = String.Encoding(
                    rawValue: CFStringConvertEncodingToNSStringEncoding(
                        CFStringEncoding(CFStringEncodings.dosKorean.rawValue)
                    )
                )
                for encoding in [cp949, .shiftJIS] {
                    if let decoded = String(data: data, encoding: encoding), !decoded.isEmpty {
                        return decoded.precomposedStringWithCanonicalMapping
                    }
                }
            }
        }

        if let wideFn = lib.entryPathnameWide,
           let widePtr = wideFn(entry) {
            var scalars = String.UnicodeScalarView()
            var index = 0
            while index < maxEntryPathBytes {
                let raw = widePtr[index]
                if raw == 0 { break }
                if let scalar = UnicodeScalar(UInt32(bitPattern: raw)) {
                    scalars.append(scalar)
                }
                index += 1
            }
            let decoded = String(scalars)
            if !decoded.isEmpty {
                return decoded.precomposedStringWithCanonicalMapping
            }
        }

        if let rawPtr = lib.entryPathname(entry) {
            let length = strnlen(rawPtr, maxEntryPathBytes)
            if length > 0 {
                let data = Data(bytes: rawPtr, count: length)
                if let latin1 = String(data: data, encoding: .isoLatin1), !latin1.isEmpty {
                    return latin1.precomposedStringWithCanonicalMapping
                }
            }
        }

        return nil
    }

    private static func classifiedError(
        from archive: OpaquePointer,
        lib: LibArchiveSymbols
    ) -> ArchiveScanError {
        let message: String
        if let errPtr = lib.errorString(archive) {
            message = String(cString: errPtr)
        } else {
            message = ""
        }

        if (lib.hasEncryptedEntries?(archive) ?? 0) > 0
            || message.localizedCaseInsensitiveContains("encrypt")
            || message.localizedCaseInsensitiveContains("passphrase") {
            return .encryptedHeaders
        }

        return .unreadableArchive(message)
    }
}
