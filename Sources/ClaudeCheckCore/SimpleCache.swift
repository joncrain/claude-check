import Foundation

public struct SiftBeacon: Equatable, Sendable {
    public var cacheFile: String
    public var dateHeader: String?
    public var title: String?
    public var pageKind: String
    public var hasAccountID: Bool
    public var hasChatAddress: Bool
    public var hasSiftCertificate: Bool
    public var hasHexagonHost: Bool
    public var isGIF: Bool
    public var httpOK: Bool
}

public struct SiftCacheScan: Equatable, Sendable {
    public var beacons: [SiftBeacon]
    public var scriptCached: Bool
    public var filesRead: Int
    public var unreadable: Int
    public var directories: [String]
}

enum SimpleCache {
    static let initialMagic: UInt64 = 0xfcfb6d1ba7725c30
    static let beaconNeedle = Data("s-cdn.anthropic.com/images/".utf8)
    static let scriptNeedles = [
        Data("s-cdn.anthropic.com/s.js".utf8),
        Data("s-cdn.anthropic.com/js/s-".utf8),
        Data("s-cdn.anthropic.com/js/s.js".utf8)
    ]

    static func scan(directories: [URL]) -> SiftCacheScan {
        var beacons: [SiftBeacon] = []
        var scriptCached = false
        var filesRead = 0
        var unreadable = 0
        var seen = Set<String>()
        var usedDirs: [String] = []

        for directory in directories {
            guard FileSearch.isDirectory(directory) else { continue }
            usedDirs.append(directory.path)
            let files: [URL]
            do {
                files = try FileSearch.listDirectory(directory)
            } catch {
                unreadable += 1
                continue
            }
            for file in files {
                let name = file.lastPathComponent
                if name.hasPrefix("f_") || name == "index" || name.hasPrefix("index-dir") { continue }
                var isDir: ObjCBool = false
                guard FileManager.default.fileExists(atPath: file.path, isDirectory: &isDir), !isDir.boolValue else {
                    continue
                }
                do {
                    let data = try Data(contentsOf: file, options: [.mappedIfSafe])
                    filesRead += 1
                    if scriptNeedles.contains(where: { data.range(of: $0) != nil }) {
                        scriptCached = true
                    }
                    if let beacon = parseBeacon(data: data, fileName: name) {
                        let key = beacon.cacheFile + (beacon.dateHeader ?? "") + (beacon.title ?? "")
                        if seen.insert(key).inserted {
                            beacons.append(beacon)
                        }
                    }
                } catch {
                    unreadable += 1
                }
            }
        }

        beacons.sort { ($0.dateHeader ?? "") < ($1.dateHeader ?? "") }
        return SiftCacheScan(
            beacons: beacons,
            scriptCached: scriptCached,
            filesRead: filesRead,
            unreadable: unreadable,
            directories: usedDirs
        )
    }

    static func parseBeacon(data: Data, fileName: String) -> SiftBeacon? {
        guard data.range(of: beaconNeedle) != nil else { return nil }
        let key = cacheKey(from: data) ?? firstURL(in: data)
        guard let key, key.contains("s-cdn.anthropic.com/images/") else { return nil }

        let query = queryItems(from: key)
        let title = query["t"].flatMap(percentDecode)
        let page = query["u"].flatMap(percentDecode) ?? ""
        let date = httpDate(in: data)
        let text = String(decoding: data, as: UTF8.self)
        return SiftBeacon(
            cacheFile: fileName,
            dateHeader: date,
            title: title,
            pageKind: pageKind(page),
            hasAccountID: query["ui"] != nil,
            hasChatAddress: page.contains("/chat/"),
            hasSiftCertificate: text.contains("Sift Science"),
            hasHexagonHost: text.contains("hexagon-cdn") || text.contains("b-0.hexagon-cdn.com"),
            isGIF: data.range(of: Data("GIF89a".utf8)) != nil || data.range(of: Data("GIF87a".utf8)) != nil,
            httpOK: text.contains("HTTP/1.1 200") || text.contains("HTTP/1.0 200") || text.contains(":status") 
        )
    }

    static func cacheKey(from data: Data) -> String? {
        guard data.count >= 20 else { return nil }
        let magic = data.readUInt64LE(at: 0)
        guard magic == initialMagic else { return firstURL(in: data) }
        let keyLength = Int(data.readUInt32LE(at: 12))
        guard keyLength > 0, 20 + keyLength <= data.count else { return firstURL(in: data) }
        let keyData = data.subdata(in: 20..<(20 + keyLength))
        return String(data: keyData, encoding: .utf8) ?? String(decoding: keyData, as: UTF8.self)
    }

    static func firstURL(in data: Data) -> String? {
        guard let range = data.range(of: Data("https://s-cdn.anthropic.com/images/".utf8))
                ?? data.range(of: Data("http://s-cdn.anthropic.com/images/".utf8))
        else { return nil }
        var end = range.upperBound
        while end < data.endIndex {
            let byte = data[end]
            if byte == 0 || byte == 0x0a || byte == 0x0d || byte == 0x20 { break }
            if byte < 0x20 || byte > 0x7e { break }
            end += 1
        }
        return String(data: data.subdata(in: range.lowerBound..<end), encoding: .utf8)
    }

    static func queryItems(from key: String) -> [String: String] {
        let urlPart: String
        if let range = key.range(of: "https://") ?? key.range(of: "http://") {
            urlPart = String(key[range.lowerBound...])
        } else {
            urlPart = key
        }
        guard let qIndex = urlPart.firstIndex(of: "?") else { return [:] }
        let query = urlPart[urlPart.index(after: qIndex)...]
        var items: [String: String] = [:]
        for pair in query.split(separator: "&") {
            let parts = pair.split(separator: "=", maxSplits: 1)
            guard let name = parts.first else { continue }
            let value = parts.count > 1 ? String(parts[1]) : ""
            items[String(name)] = value
        }
        return items
    }

    static func percentDecode(_ raw: String) -> String {
        raw.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? raw
    }

    static func httpDate(in data: Data) -> String? {
        let markers = [Data("date:".utf8), Data("Date:".utf8)]
        for marker in markers {
            if let range = data.range(of: marker) {
                var end = range.upperBound
                while end < data.endIndex {
                    let byte = data[end]
                    if byte == 0 || byte == 0x0a || byte == 0x0d { break }
                    end += 1
                }
                let slice = data.subdata(in: range.upperBound..<end)
                let value = String(decoding: slice, as: UTF8.self).trimmingCharacters(in: .whitespaces)
                if !value.isEmpty { return value }
            }
        }
        return nil
    }

    static func pageKind(_ page: String) -> String {
        if page.contains("/chat/") { return "chat" }
        if page.contains("/project") { return "project" }
        if page.contains("/new") { return "new" }
        if page.contains("/login") || page.contains("/magic-link") { return "auth" }
        if page.contains("/settings") { return "settings" }
        if page.contains("/recents") { return "recents" }
        if page.isEmpty { return "unknown" }
        return "other"
    }

    static func isGenericTitle(_ title: String) -> Bool {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let generic: Set<String> = [
            "Claude",
            "Claude.ai",
            "New session - Claude",
            "New chat - Claude",
            "Sign in - Claude",
            "Log in - Claude"
        ]
        if generic.contains(trimmed) { return true }
        if trimmed.hasPrefix("New session") { return true }
        return false
    }
}

private extension Data {
    func readUInt32LE(at offset: Int) -> UInt32 {
        UInt32(self[offset])
            | (UInt32(self[offset + 1]) << 8)
            | (UInt32(self[offset + 2]) << 16)
            | (UInt32(self[offset + 3]) << 24)
    }

    func readUInt64LE(at offset: Int) -> UInt64 {
        var value: UInt64 = 0
        for i in 0..<8 {
            value |= UInt64(self[offset + i]) << (8 * i)
        }
        return value
    }
}
