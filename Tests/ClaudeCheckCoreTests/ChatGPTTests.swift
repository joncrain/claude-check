import XCTest
@testable import ClaudeCheckCore

final class ChatGPTTests: XCTestCase {
    func testMissingChatGPTAndSnapshotsAreClear() throws {
        let root = try makeHome()
        defer { try? FileManager.default.removeItem(at: root) }

        let report = ScanEngine.scan(paths: paths(in: root))

        XCTAssertFalse(report.chatgptInstall.found)
        XCTAssertEqual(report.checks.first { $0.id == "chatgpt-version" }?.status, .notFound)
        XCTAssertEqual(report.checks.first { $0.id == "chatgpt-snapshots" }?.status, .notFound)
        XCTAssertEqual(report.checks.first { $0.id == "chatgpt-settings" }?.status, .notFound)
        XCTAssertEqual(report.exitCode, 0)
    }

    func testAffectedChatGPTVersionIsAFinding() throws {
        let root = try makeHome()
        defer { try? FileManager.default.removeItem(at: root) }
        try writeChatGPTApp(in: root, version: "26.1218.102019", bundle: "com.openai.codex")

        let report = ScanEngine.scan(paths: paths(in: root))

        XCTAssertTrue(report.chatgptInstall.found)
        XCTAssertEqual(report.chatgptInstall.version, "26.1218.102019")
        XCTAssertEqual(report.chatgptInstall.bundleIdentifier, "com.openai.codex")
        XCTAssertTrue(report.chatgptInstall.affected)
        XCTAssertEqual(report.checks.first { $0.id == "chatgpt-version" }?.status, .codePresent)
        XCTAssertEqual(report.exitCode, 1)
        XCTAssertTrue(report.chatgptInstall.notes.joined().contains("No fixed"))
    }

    func testOlderChatGPTVersionIsClear() throws {
        let root = try makeHome()
        defer { try? FileManager.default.removeItem(at: root) }
        try writeChatGPTApp(in: root, version: "26.527.60818", bundle: "com.openai.codex")

        let report = ScanEngine.scan(paths: paths(in: root))

        XCTAssertFalse(report.chatgptInstall.affected)
        XCTAssertEqual(report.checks.first { $0.id == "chatgpt-version" }?.status, .notFound)
        XCTAssertEqual(report.exitCode, 0)
    }

    func testSnapshotsAreFoundAndSecretsStayHidden() throws {
        let root = try makeHome()
        defer { try? FileManager.default.removeItem(at: root) }
        let checkpoints = root.appendingPathComponent(".codex/turn-diff-snapshots/checkpoints")
        try FileManager.default.createDirectory(at: checkpoints, withIntermediateDirectories: true)
        let snapshot = checkpoints.appendingPathComponent("workspace.diff")
        try fixtureText("sample-snapshot.diff").write(to: snapshot, atomically: true, encoding: .utf8)
        try fixtureText("sample-fixture.pem").write(
            to: checkpoints.appendingPathComponent("sample-fixture.pem"),
            atomically: true,
            encoding: .utf8
        )
        let config = """
        [analytics]
        enabled = false
        git-review-mode = "full"
        """
        try config.write(to: root.appendingPathComponent(".codex/config.toml"), atomically: true, encoding: .utf8)

        let report = ScanEngine.scan(paths: paths(in: root))
        let snapshots = report.checks.first { $0.id == "chatgpt-snapshots" }
        let settings = report.checks.first { $0.id == "chatgpt-settings" }

        XCTAssertEqual(snapshots?.status, .ran)
        XCTAssertEqual(snapshots?.displayHeadline, "Found: saved workspace copies")
        XCTAssertEqual(report.exitCode, 1)
        XCTAssertTrue(snapshots?.details.contains(where: { $0.contains("Saved snapshots: 2") }) ?? false)
        XCTAssertTrue(snapshots?.revealedTitles.contains(where: { $0.contains("AWS access key") }) ?? false)
        XCTAssertTrue(snapshots?.revealedTitles.contains(where: { $0.contains("OpenAI key") }) ?? false)
        XCTAssertTrue(snapshots?.revealedTitles.contains(where: { $0.contains("GitHub token") }) ?? false)
        XCTAssertTrue(snapshots?.revealedTitles.contains(where: { $0.contains("private key") }) ?? false)
        XCTAssertTrue(snapshots?.revealedTitles.contains(where: { $0.contains(".env-style assignment") }) ?? false)
        XCTAssertTrue(snapshots?.revealedTitles.contains(where: { $0.contains("key file name") }) ?? false)
        XCTAssertEqual(settings?.status, .notFound)
        XCTAssertTrue(settings?.details.contains(where: { $0.contains("[analytics] enabled = false") }) ?? false)
        XCTAssertTrue(settings?.details.contains(where: { $0.contains("git-review-mode: full") }) ?? false)
        XCTAssertTrue(settings?.explanation.contains("did not stop") ?? false)

        let hidden = ReportRenderer.markdown(report, includeTitles: false)
        XCTAssertFalse(hidden.contains("AKIAIOSFODNN7EXAMPLE"))
        XCTAssertFalse(hidden.contains("sk-fakePhoneHomeFixture000000000000"))
        XCTAssertFalse(hidden.contains("ghp_fakePhoneHomeFixtureToken00000000"))
        XCTAssertFalse(hidden.contains("github_pat_fakePhoneHomeFixture000000"))
        XCTAssertFalse(hidden.contains("FAKE_PHONE_HOME_VALUE"))
        XCTAssertFalse(hidden.contains("workspace.diff"))

        let revealed = ReportRenderer.markdown(report, includeTitles: true)
        XCTAssertTrue(revealed.contains("workspace.diff"))
        XCTAssertTrue(revealed.contains("AWS access key"))
        XCTAssertFalse(revealed.contains("AKIAIOSFODNN7EXAMPLE"))
        XCTAssertFalse(revealed.contains("sk-fakePhoneHomeFixture000000000000"))
        XCTAssertFalse(revealed.contains("ghp_fakePhoneHomeFixtureToken00000000"))
    }

    func testUnreadableSnapshotFolderIsInconclusive() throws {
        let root = try makeHome()
        let checkpoints = root.appendingPathComponent(".codex/turn-diff-snapshots/checkpoints")
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: checkpoints.path)
            try? FileManager.default.removeItem(at: root)
        }
        try FileManager.default.createDirectory(at: checkpoints, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: checkpoints.path)

        let report = ScanEngine.scan(paths: paths(in: root))

        XCTAssertEqual(report.checks.first { $0.id == "chatgpt-snapshots" }?.status, .inconclusive)
        XCTAssertTrue(report.incomplete)
        XCTAssertEqual(report.exitCode, 2)
    }

    func testSiftDetailsIncludeAnthropicResponse() throws {
        let root = try makeHome()
        defer { try? FileManager.default.removeItem(at: root) }
        let report = ScanEngine.scan(paths: paths(in: root))
        let sift = report.checks.first { $0.id == "sift" }
        XCTAssertTrue(sift?.details.contains("Anthropic's response") ?? false)
        XCTAssertTrue(sift?.details.contains(where: { $0.contains("Full conversations were not shared") }) ?? false)
        XCTAssertTrue(sift?.details.contains(where: { $0.contains("June 2024 to December 2026") }) ?? false)
        XCTAssertTrue(sift?.sources.contains(Sources.anthropicSift) ?? false)
        XCTAssertTrue(VendorResponses.siftNextStep.contains("Restart Claude Desktop"))
        XCTAssertFalse(VendorResponses.siftNextStep.localizedCaseInsensitiveContains("updating won't remove"))
    }

    private func paths(in root: URL) -> ScanPaths {
        ScanPaths(
            home: root,
            applicationCandidates: [root.appendingPathComponent("Applications/Claude.app")],
            dataDirectory: root.appendingPathComponent("Library/Application Support/Claude"),
            logsDirectory: root.appendingPathComponent("Library/Logs/Claude"),
            chatgptApplicationCandidates: [root.appendingPathComponent("Applications/ChatGPT.app")],
            codexDirectory: root.appendingPathComponent(".codex")
        )
    }

    private func makeHome() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func writeChatGPTApp(in root: URL, version: String, bundle: String) throws {
        let contents = root.appendingPathComponent("Applications/ChatGPT.app/Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict>
        <key>CFBundleShortVersionString</key><string>\(version)</string>
        <key>CFBundleIdentifier</key><string>\(bundle)</string>
        </dict></plist>
        """
        try plist.write(to: contents.appendingPathComponent("Info.plist"), atomically: true, encoding: .utf8)
    }

    private func fixtureText(_ name: String) throws -> String {
        let url = Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Fixtures")
            ?? URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .appendingPathComponent("Fixtures")
                .appendingPathComponent(name)
        return try String(contentsOf: url, encoding: .utf8)
    }
}
