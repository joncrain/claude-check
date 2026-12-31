import Foundation

struct RecordFile: Equatable {
    var name: String
    var path: URL
    var readable: Bool
    var hasData: Bool
    var timestamps: [String]
}

enum Records {
    static let umberNames = ["umber-finch", "umber-finch-2", "umber-finch-3"]

    static func findUmberRecords(in directory: URL) -> (records: [RecordFile], unreadable: [String]) {
        var records: [RecordFile] = []
        var unreadable: [String] = []
        for name in umberNames {
            let candidates = [
                directory.appendingPathComponent("\(name).json"),
                directory.appendingPathComponent(name)
            ]
            guard let file = candidates.first(where: { FileSearch.exists($0) && !FileSearch.isDirectory($0) }) else {
                continue
            }
            do {
                let data = try Data(contentsOf: file)
                guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    unreadable.append(file.lastPathComponent)
                    records.append(RecordFile(name: name, path: file, readable: false, hasData: false, timestamps: []))
                    continue
                }
                var payload = object
                payload.removeValue(forKey: "__internal__")
                let times = timestamps(in: payload)
                records.append(
                    RecordFile(
                        name: name,
                        path: file,
                        readable: true,
                        hasData: !payload.isEmpty,
                        timestamps: times
                    )
                )
            } catch {
                unreadable.append(file.lastPathComponent)
                records.append(RecordFile(name: name, path: file, readable: false, hasData: false, timestamps: []))
            }
        }
        return (records, unreadable)
    }

    static func timestamps(in object: [String: Any]) -> [String] {
        var values: [Double] = []
        collectNumbers(object, into: &values)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return values
            .filter { $0 > 1.5e12 && $0 < 2.5e12 }
            .sorted()
            .map { formatter.string(from: Date(timeIntervalSince1970: $0 / 1000.0)) }
    }

    private static func collectNumbers(_ value: Any, into values: inout [Double]) {
        if let number = value as? NSNumber {
            values.append(number.doubleValue)
        } else if let dict = value as? [String: Any] {
            for child in dict.values { collectNumbers(child, into: &values) }
        } else if let array = value as? [Any] {
            for child in array { collectNumbers(child, into: &values) }
        }
    }
}

struct LogScan: Equatable {
    var umberLines: [(time: String, text: String)]
    var workerForked: Bool
    var otherHelperForks: Int
    var versions: [String]
    var filesRead: Int
    var unreadable: Int

    static func == (lhs: LogScan, rhs: LogScan) -> Bool {
        lhs.workerForked == rhs.workerForked
            && lhs.otherHelperForks == rhs.otherHelperForks
            && lhs.versions == rhs.versions
            && lhs.filesRead == rhs.filesRead
            && lhs.unreadable == rhs.unreadable
            && lhs.umberLines.map(\.text) == rhs.umberLines.map(\.text)
    }
}

enum Logs {
    static func scan(directory: URL) -> LogScan {
        var umberLines: [(String, String)] = []
        var workerForked = false
        var otherForks = 0
        var versions = Set<String>()
        var filesRead = 0
        var unreadable = 0

        guard FileSearch.isDirectory(directory) else {
            return LogScan(umberLines: [], workerForked: false, otherHelperForks: 0, versions: [], filesRead: 0, unreadable: 0)
        }

        let files = logFiles(in: directory)
        for file in files {
            guard let text = readLog(file) else {
                unreadable += 1
                continue
            }
            filesRead += 1
            for line in text.split(whereSeparator: \.isNewline) {
                let raw = String(line)
                if raw.contains("[umber-finch]") {
                    let time = String(raw.prefix(19))
                    let clipped = String(raw.drop(while: { $0 != "]" }).dropFirst().trimmingCharacters(in: .whitespaces).prefix(80))
                    umberLines.append((time, clipped.isEmpty ? String(raw.prefix(80)) : clipped))
                    if raw.contains("worker forked") { workerForked = true }
                } else if raw.contains("worker forked") {
                    otherForks += 1
                }
                for version in extractVersions(raw) {
                    versions.insert(version)
                }
            }
        }

        return LogScan(
            umberLines: umberLines,
            workerForked: workerForked,
            otherHelperForks: otherForks,
            versions: versions.sorted(),
            filesRead: filesRead,
            unreadable: unreadable
        )
    }

    static func logFiles(in directory: URL) -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }
        var files: [URL] = []
        for case let url as URL in enumerator {
            let name = url.lastPathComponent
            if name.hasSuffix(".log") || name.contains(".log.") || name.hasSuffix(".txt") || name.hasSuffix(".gz") {
                files.append(url)
            }
        }
        return files
    }

    static func readLog(_ url: URL) -> String? {
        if url.pathExtension == "gz" || url.lastPathComponent.hasSuffix(".log.gz") {
            return gunzip(url)
        }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    static func gunzip(_ url: URL) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/gzip")
        process.arguments = ["-dc", url.path]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return nil }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8)
        } catch {
            return nil
        }
    }

    static func extractVersions(_ line: String) -> [String] {
        let pattern = #"(?<![\d.])((?:19\.(?:28495|39161|56994)|20\.(?:3155|5529|9373|10192|10767))\.\d+)(?!\.?\d)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(line.startIndex..<line.endIndex, in: line)
        return regex.matches(in: line, range: range).compactMap { match in
            guard let swiftRange = Range(match.range(at: 1), in: line) else { return nil }
            return String(line[swiftRange])
        }
    }
}

enum LocalStorage {
    static let nextKey = Data("cai_glistening_summit.next".utf8)
    static let lastKey = Data("cai_glistening_summit.last".utf8)

    static func scan(dataDirectory: URL) -> (next: Bool, last: Bool, filesRead: Int, unreadable: Int, denied: Bool) {
        let folders = [
            dataDirectory.appendingPathComponent("Local Storage/leveldb"),
            dataDirectory.appendingPathComponent("Session Storage")
        ]
        var next = false
        var last = false
        var filesRead = 0
        var unreadable = 0
        var denied = false

        for folder in folders {
            guard FileSearch.exists(folder) else { continue }
            let files: [URL]
            do {
                files = try FileSearch.listDirectory(folder)
            } catch {
                if FileSearch.isPermissionError(error) { denied = true }
                unreadable += 1
                continue
            }
            for file in files {
                let ext = file.pathExtension.lowercased()
                guard ["ldb", "sst", "log"].contains(ext) || file.lastPathComponent == "CURRENT" else { continue }
                do {
                    let data = try Data(contentsOf: file, options: [.mappedIfSafe])
                    filesRead += 1
                    if data.range(of: nextKey) != nil { next = true }
                    if data.range(of: lastKey) != nil { last = true }
                } catch {
                    if FileSearch.isPermissionError(error) { denied = true }
                    unreadable += 1
                }
            }
        }
        return (next, last, filesRead, unreadable, denied)
    }
}

enum Cookies {
    static func hasSSID(dataDirectory: URL) -> (present: Bool, checked: Bool, denied: Bool) {
        let candidates = [
            dataDirectory.appendingPathComponent("Cookies"),
            dataDirectory.appendingPathComponent("Network/Cookies")
        ]
        var checked = false
        var denied = false
        for db in candidates where FileSearch.exists(db) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")
            process.arguments = ["file:\(db.path)?mode=ro&immutable=1", "SELECT count(*) FROM cookies WHERE name='__ssid';"]
            let out = Pipe()
            let err = Pipe()
            process.standardOutput = out
            process.standardError = err
            do {
                try process.run()
                process.waitUntilExit()
                let data = out.fileHandleForReading.readDataToEndOfFile()
                let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if process.terminationStatus == 0 {
                    checked = true
                    if let count = Int(text), count > 0 {
                        return (true, true, false)
                    }
                } else {
                    let message = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                    if message.localizedCaseInsensitiveContains("permission") || message.localizedCaseInsensitiveContains("authorization") {
                        denied = true
                    }
                }
            } catch {
                denied = true
            }
        }
        return (false, checked, denied)
    }
}
