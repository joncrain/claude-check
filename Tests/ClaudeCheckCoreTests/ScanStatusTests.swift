import XCTest
@testable import ClaudeCheckCore

final class ScanStatusTests: XCTestCase {
    func testMissingAppAndDataFolderIsClear() throws {
        let root = try makeEmptyHome()
        defer { try? FileManager.default.removeItem(at: root) }

        let report = ScanEngine.scan(paths: paths(in: root))

        XCTAssertFalse(report.install.found)
        XCTAssertFalse(report.incomplete)
        XCTAssertEqual(report.exitCode, 0)
        XCTAssertEqual(report.checks.first { $0.id == "umber-finch" }?.status, .notFound)
        XCTAssertEqual(report.checks.first { $0.id == "glistening-summit" }?.status, .notFound)
        XCTAssertEqual(report.checks.first { $0.id == "sift" }?.status, .notFound)
        XCTAssertEqual(report.checks.first { $0.id == "chatgpt-version" }?.status, .notFound)
        XCTAssertEqual(report.checks.first { $0.id == "chatgpt-snapshots" }?.status, .notFound)
        XCTAssertEqual(report.checks.first { $0.id == "chatgpt-settings" }?.status, .notFound)
        XCTAssertTrue(report.checks.allSatisfy { $0.status != .inconclusive })
        XCTAssertFalse(report.accessIssues.contains { $0.message.localizedCaseInsensitiveContains("blocked") })
    }

    func testDataFolderOnlyWithoutTracesIsClear() throws {
        let root = try makeEmptyHome()
        defer { try? FileManager.default.removeItem(at: root) }
        let data = root.appendingPathComponent("Library/Application Support/Claude")
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)

        let report = ScanEngine.scan(paths: paths(in: root))

        XCTAssertFalse(report.install.found)
        XCTAssertFalse(report.incomplete)
        XCTAssertEqual(report.exitCode, 0)
        XCTAssertEqual(report.checks.first { $0.id == "umber-finch" }?.status, .notFound)
        XCTAssertEqual(report.checks.first { $0.id == "glistening-summit" }?.status, .notFound)
        XCTAssertEqual(report.checks.first { $0.id == "sift" }?.status, .notFound)
    }

    func testDataFolderOnlyStillReportsTraces() throws {
        let root = try makeEmptyHome()
        defer { try? FileManager.default.removeItem(at: root) }
        let data = root.appendingPathComponent("Library/Application Support/Claude")
        let cache = data.appendingPathComponent("Cache/Cache_Data")
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        try FileManager.default.copyItem(
            at: fixtureURL("sample-beacon_0"),
            to: cache.appendingPathComponent("abcd_0")
        )
        try #"{"started":1735123456789}"#.write(
            to: data.appendingPathComponent("umber-finch.json"),
            atomically: true,
            encoding: .utf8
        )

        let report = ScanEngine.scan(paths: paths(in: root))

        XCTAssertFalse(report.install.found)
        XCTAssertEqual(report.checks.first { $0.id == "umber-finch" }?.status, .started)
        XCTAssertEqual(report.checks.first { $0.id == "sift" }?.status, .ran)
        XCTAssertEqual(report.exitCode, 1)
    }

    func testInstalledAppWithUnreadableDataIsInconclusiveWhenNothingFound() throws {
        let root = try makeEmptyHome()
        let data = root.appendingPathComponent("Library/Application Support/Claude")
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: data.path)
            try? FileManager.default.removeItem(at: root)
        }
        let appContents = root.appendingPathComponent("Applications/Claude.app/Contents")
        try FileManager.default.createDirectory(at: appContents, withIntermediateDirectories: true)
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict>
        <key>CFBundleShortVersionString</key><string>20.10192.1</string>
        </dict></plist>
        """
        try plist.write(to: appContents.appendingPathComponent("Info.plist"), atomically: true, encoding: .utf8)
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: data.path)

        let report = ScanEngine.scan(paths: paths(in: root))

        XCTAssertTrue(report.install.found)
        XCTAssertTrue(report.incomplete)
        XCTAssertEqual(report.exitCode, 2)
        XCTAssertEqual(report.checks.first { $0.id == "sift" }?.status, .inconclusive)
        XCTAssertTrue(report.accessIssues.contains { $0.message.contains("Full Disk Access") })
    }

    func testUnreadableDataFolderIsInconclusiveNotFound() throws {
        let root = try makeEmptyHome()
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: root.appendingPathComponent("Library/Application Support/Claude").path)
            try? FileManager.default.removeItem(at: root)
        }
        let data = root.appendingPathComponent("Library/Application Support/Claude")
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: data.path)

        let report = ScanEngine.scan(paths: paths(in: root))

        XCTAssertTrue(report.incomplete)
        XCTAssertEqual(report.exitCode, 2)
        XCTAssertEqual(report.checks.first { $0.id == "umber-finch" }?.status, .inconclusive)
        XCTAssertEqual(report.checks.first { $0.id == "glistening-summit" }?.status, .inconclusive)
        XCTAssertEqual(report.checks.first { $0.id == "sift" }?.status, .inconclusive)
        XCTAssertEqual(FindingStatus.inconclusive.headline, "Couldn't check")
        XCTAssertTrue(report.accessIssues.contains { $0.message.contains("Full Disk Access") })
    }

    private func paths(in root: URL) -> ScanPaths {
        ScanPaths(
            home: root,
            applicationCandidates: [root.appendingPathComponent("Applications/Claude.app")],
            dataDirectory: root.appendingPathComponent("Library/Application Support/Claude"),
            logsDirectory: root.appendingPathComponent("Library/Logs/Claude")
        )
    }

    private func makeEmptyHome() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func fixtureURL(_ name: String) -> URL {
        Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Fixtures")
            ?? URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .appendingPathComponent("Fixtures")
                .appendingPathComponent(name)
    }
}
