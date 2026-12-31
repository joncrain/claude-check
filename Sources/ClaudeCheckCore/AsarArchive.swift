import Foundation

struct AsarEntry: Equatable {
    var path: String
    var size: Int
    var offset: Int?
    var unpacked: Bool
}

enum AsarArchive {
    static let maxHeaderBytes = 32 * 1024 * 1024

    static func member(in archive: URL, path: String) -> AsarEntry? {
        entries(in: archive)?[path]
    }

    static func entries(in archive: URL) -> [String: AsarEntry]? {
        guard let handle = try? FileHandle(forReadingFrom: archive) else { return nil }
        defer { try? handle.close() }
        guard let prefix = try? handle.read(upToCount: 16), prefix.count == 16 else { return nil }

        let size1 = prefix.readUInt32LE(at: 0)
        let headerSize = prefix.readUInt32LE(at: 4)
        let size2 = prefix.readUInt32LE(at: 8)
        let stringLen = prefix.readUInt32LE(at: 12)
        guard size1 == 4, headerSize >= 8, stringLen > 0, Int(stringLen) <= maxHeaderBytes else { return nil }
        guard size2 == headerSize - 4 else { return nil }

        guard let jsonData = try? handle.read(upToCount: Int(stringLen)), jsonData.count == Int(stringLen) else {
            return nil
        }
        guard let object = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else {
            return nil
        }

        var result: [String: AsarEntry] = [:]
        walk(object, prefix: "", into: &result)
        return result
    }

    private static func walk(_ node: [String: Any], prefix: String, into result: inout [String: AsarEntry]) {
        guard let files = node["files"] as? [String: Any] else { return }
        for (name, raw) in files {
            guard let meta = raw as? [String: Any] else { continue }
            let path = prefix.isEmpty ? name : "\(prefix)/\(name)"
            if meta["files"] != nil {
                walk(meta, prefix: path, into: &result)
                continue
            }
            let size = intValue(meta["size"]) ?? 0
            let unpacked = (meta["unpacked"] as? Bool) ?? false
            let offset = unpacked ? nil : intValue(meta["offset"])
            result[path] = AsarEntry(path: path, size: size, offset: offset, unpacked: unpacked)
        }
    }

    private static func intValue(_ raw: Any?) -> Int? {
        if let value = raw as? Int { return value }
        if let value = raw as? NSNumber { return value.intValue }
        if let value = raw as? String { return Int(value) }
        return nil
    }
}

private extension Data {
    func readUInt32LE(at offset: Int) -> UInt32 {
        guard offset + 4 <= count else { return 0 }
        return UInt32(self[offset])
            | (UInt32(self[offset + 1]) << 8)
            | (UInt32(self[offset + 2]) << 16)
            | (UInt32(self[offset + 3]) << 24)
    }
}
