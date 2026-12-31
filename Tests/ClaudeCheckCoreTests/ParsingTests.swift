import XCTest
@testable import ClaudeCheckCore

final class ParsingTests: XCTestCase {
    func testSimpleCacheBeaconParsing() throws {
        let data = try fixture("sample-beacon_0")
        let beacon = SimpleCache.parseBeacon(data: data, fileName: "sample-beacon_0")
        XCTAssertNotNil(beacon)
        XCTAssertEqual(beacon?.title, "Quarterly planning notes - Claude")
        XCTAssertEqual(beacon?.pageKind, "chat")
        XCTAssertEqual(beacon?.hasAccountID, true)
        XCTAssertEqual(beacon?.hasChatAddress, true)
        XCTAssertEqual(beacon?.dateHeader, "Fri, 11 Sep 2026 20:46:34 GMT")
        XCTAssertEqual(beacon?.isGIF, true)
        XCTAssertEqual(beacon?.hasSiftCertificate, true)
        XCTAssertEqual(beacon?.hasHexagonHost, true)
    }

    func testPublishedBellamyBeaconIfPresent() throws {
        let url = fixtureURL("published-cache-fixture_0")
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw XCTSkip("Published Bellamy cache file is not in fixtures")
        }
        let data = try Data(contentsOf: url)
        let beacon = SimpleCache.parseBeacon(data: data, fileName: "published-cache-fixture_0")
        XCTAssertNotNil(beacon)
        XCTAssertEqual(beacon?.title, "REDACTED_CHAT_TITLE")
        XCTAssertEqual(beacon?.dateHeader, "Fri, 11 Sep 2026 20:46:34 GMT")
        XCTAssertEqual(beacon?.hasChatAddress, true)
    }

    func testScriptCacheIsNotCountedAsBeacon() throws {
        let data = try fixture("sample-script_0")
        XCTAssertNil(SimpleCache.parseBeacon(data: data, fileName: "sample-script_0"))
        XCTAssertTrue(SimpleCache.scriptNeedles.contains(where: { data.range(of: $0) != nil }))
    }

    func testRecordParsingKeepsOnlyTimestamps() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let json = """
        {"__internal__":{"ignored":true},"accountHash":"abc","started":1735123456789}
        """
        try json.write(to: dir.appendingPathComponent("umber-finch.json"), atomically: true, encoding: .utf8)
        try "{}".write(to: dir.appendingPathComponent("umber-finch-3.json"), atomically: true, encoding: .utf8)

        let found = Records.findUmberRecords(in: dir)
        let started = found.records.first { $0.name == "umber-finch" }
        let ran = found.records.first { $0.name == "umber-finch-3" }
        XCTAssertEqual(started?.hasData, true)
        XCTAssertEqual(started?.timestamps.count, 1)
        XCTAssertEqual(ran?.hasData, false)
        XCTAssertFalse(started?.timestamps.joined().contains("abc") ?? true)
    }

    func testLogScanFindsWorkerFork() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let log = """
        2026-12-24 10:00:00 [info] Starting app
        appVersion: 20.3155.1
        2026-12-24 10:00:31 [info] [helper] worker forked
        2026-12-24 10:00:32 [info] [umber-finch] worker forked
        """
        try log.write(to: dir.appendingPathComponent("main.log"), atomically: true, encoding: .utf8)
        let scan = Logs.scan(directory: dir)
        XCTAssertTrue(scan.workerForked)
        XCTAssertEqual(scan.otherHelperForks, 1)
        XCTAssertTrue(scan.versions.contains("20.3155.1"))
    }

    func testAsarHeaderFindsPackedPayload() throws {
        let url = fixtureURL("sample-app.asar")
        let member = AsarArchive.member(in: url, path: "resources/umber-finch.bin")
        XCTAssertNotNil(member)
        XCTAssertEqual(member?.size, 17)
    }

    func testDefaultReportHidesTitlesAndIdentifiers() throws {
        let root = try makeScanTree()
        defer { try? FileManager.default.removeItem(at: root) }
        let paths = ScanPaths(
            home: root,
            applicationCandidates: [root.appendingPathComponent("Applications/Claude.app")],
            dataDirectory: root.appendingPathComponent("Library/Application Support/Claude"),
            logsDirectory: root.appendingPathComponent("Library/Logs/Claude")
        )
        let report = ScanEngine.scan(paths: paths, claudeRunning: false)
        let markdown = ReportRenderer.markdown(report, includeTitles: false)
        XCTAssertFalse(markdown.contains("Quarterly planning notes"))
        XCTAssertFalse(markdown.contains("aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"))
        XCTAssertFalse(markdown.contains("11111111-2222-3333-4444-555555555555"))
        let sift = report.checks.first { $0.id == "sift" }
        XCTAssertEqual(sift?.status, .ran)
        XCTAssertTrue(sift?.details.contains(where: { $0.contains("Cached Sift image beacons: 1") }) ?? false)
        XCTAssertTrue(sift?.revealedTitles.contains(where: { $0.contains("Quarterly planning notes") }) ?? false)

        let revealed = ReportRenderer.markdown(report, includeTitles: true)
        XCTAssertTrue(revealed.contains("Quarterly planning notes"))
        XCTAssertFalse(revealed.contains("aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"))
    }

    func testUmberFinchRanWhenThirdRecordHasData() throws {
        let root = try makeScanTree()
        defer { try? FileManager.default.removeItem(at: root) }
        let data = root.appendingPathComponent("Library/Application Support/Claude")
        try #"{"accepted":1735123999999}"#.write(
            to: data.appendingPathComponent("umber-finch-3.json"),
            atomically: true,
            encoding: .utf8
        )
        let paths = ScanPaths(
            home: root,
            applicationCandidates: [root.appendingPathComponent("Applications/Claude.app")],
            dataDirectory: data,
            logsDirectory: root.appendingPathComponent("Library/Logs/Claude")
        )
        let report = ScanEngine.scan(paths: paths)
        let umber = report.checks.first { $0.id == "umber-finch" }
        XCTAssertEqual(umber?.status, .ran)
    }

    private func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: fixtureURL(name))
    }

    private func fixtureURL(_ name: String) -> URL {
        Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Fixtures")
            ?? URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .appendingPathComponent("Fixtures")
                .appendingPathComponent(name)
    }

    private func makeScanTree() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let app = root.appendingPathComponent("Applications/Claude.app/Contents")
        let resources = app.appendingPathComponent("Resources")
        let data = root.appendingPathComponent("Library/Application Support/Claude")
        let cache = data.appendingPathComponent("Cache/Cache_Data")
        let logs = root.appendingPathComponent("Library/Logs/Claude")
        let storage = data.appendingPathComponent("Local Storage/leveldb")
        for dir in [resources, cache, logs, storage] {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict>
        <key>CFBundleShortVersionString</key><string>20.3155.1</string>
        </dict></plist>
        """
        try plist.write(to: app.appendingPathComponent("Info.plist"), atomically: true, encoding: .utf8)
        try FileManager.default.copyItem(at: fixtureURL("sample-app.asar"), to: resources.appendingPathComponent("app.asar"))
        try "siftBeaconKey siftCdnHost sift_browser_script_kill_switch s-cdn.anthropic.com cai_glistening_summit SendBrowserReport"
            .write(to: resources.appendingPathComponent("ion-dist.asar"), atomically: true, encoding: .utf8)
        try FileManager.default.copyItem(at: fixtureURL("sample-beacon_0"), to: cache.appendingPathComponent("abcd_0"))
        try #"{"started":1735123456789}"#.write(to: data.appendingPathComponent("umber-finch.json"), atomically: true, encoding: .utf8)
        try "prefix cai_glistening_summit.next suffix".write(to: storage.appendingPathComponent("000003.log"), atomically: true, encoding: .utf8)
        try "2026-12-24 10:00:00 [info] [helper] worker forked\n".write(to: logs.appendingPathComponent("main.log"), atomically: true, encoding: .utf8)
        return root
    }
}
