import Foundation

enum FileSearch {
    static let chunkSize = 1024 * 1024

    static func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    static func isDirectory(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
    }

    static func listDirectory(_ url: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey, .isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        )
    }

    static func readPrefix(_ url: URL, maxBytes: Int) throws -> Data {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        return try handle.read(upToCount: maxBytes) ?? Data()
    }

    static func readAll(_ url: URL, maxBytes: Int = 32 * 1024 * 1024) throws -> Data {
        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        if let size = values.fileSize, size > maxBytes {
            throw ScanIOError.fileTooLarge(url.path)
        }
        return try Data(contentsOf: url, options: [.mappedIfSafe])
    }

    static func contains(_ url: URL, needle: Data) -> Bool {
        countOccurrences(url, needle: needle, limit: 1) > 0
    }

    static func countOccurrences(_ url: URL, needle: Data, limit: Int = .max) -> Int {
        guard !needle.isEmpty else { return 0 }
        guard let handle = try? FileHandle(forReadingFrom: url) else { return 0 }
        defer { try? handle.close() }

        var count = 0
        var carry = Data()
        let overlap = max(needle.count - 1, 0)

        while true {
            let chunk: Data
            do {
                chunk = try handle.read(upToCount: chunkSize) ?? Data()
            } catch {
                break
            }
            if chunk.isEmpty { break }
            var haystack = carry
            haystack.append(chunk)
            count += occurrences(in: haystack, of: needle, limit: limit - count)
            if count >= limit { return count }
            if haystack.count > overlap {
                carry = haystack.suffix(overlap)
            } else {
                carry = haystack
            }
        }
        return count
    }

    static func occurrences(in haystack: Data, of needle: Data, limit: Int) -> Int {
        guard needle.count <= haystack.count, limit > 0 else { return 0 }
        var count = 0
        var searchStart = haystack.startIndex
        while searchStart <= haystack.endIndex - needle.count {
            if let range = haystack[searchStart...].range(of: needle) {
                count += 1
                if count >= limit { return count }
                searchStart = range.upperBound
            } else {
                break
            }
        }
        return count
    }

    static func inodeKey(for url: URL) -> String? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let device = attrs[.systemNumber] as? NSNumber,
              let inode = attrs[.systemFileNumber] as? NSNumber
        else { return nil }
        return "\(device):\(inode)"
    }

    static func isPermissionError(_ error: Error) -> Bool {
        let ns = error as NSError
        if ns.domain == NSPOSIXErrorDomain && (ns.code == Int(EACCES) || ns.code == Int(EPERM)) {
            return true
        }
        if ns.domain == NSCocoaErrorDomain && (ns.code == NSFileReadNoPermissionError || ns.code == NSFileWriteNoPermissionError) {
            return true
        }
        return false
    }

    static func shortened(_ path: String, home: URL) -> String {
        let resolved = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
        let homePath = home.resolvingSymlinksInPath().path
        if resolved == homePath { return "~" }
        if resolved.hasPrefix(homePath + "/") {
            return "~" + resolved.dropFirst(homePath.count)
        }
        if path == home.path { return "~" }
        if path.hasPrefix(home.path + "/") {
            return "~" + path.dropFirst(home.path.count)
        }
        return path
    }
}

enum ScanIOError: Error {
    case fileTooLarge(String)
}
