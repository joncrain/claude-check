import XCTest
@testable import ClaudeCheckCore

final class VersioningTests: XCTestCase {
    func testUmberFinchAffectedRanges() {
        XCTAssertTrue(Versioning.isUmberFinchAffected("19.28495.0"))
        XCTAssertTrue(Versioning.isUmberFinchAffected("19.28495.1"))
        XCTAssertTrue(Versioning.isUmberFinchAffected("19.39161.0"))
        XCTAssertTrue(Versioning.isUmberFinchAffected("19.39161.7"))
        XCTAssertFalse(Versioning.isUmberFinchAffected("19.39161.8"))
        XCTAssertTrue(Versioning.isUmberFinchAffected("19.56994.0"))
        XCTAssertTrue(Versioning.isUmberFinchAffected("19.56994.1"))
        XCTAssertTrue(Versioning.isUmberFinchAffected("20.3155.0"))
        XCTAssertTrue(Versioning.isUmberFinchAffected("20.3155.1"))
        XCTAssertFalse(Versioning.isUmberFinchAffected("20.3155.2"))
        XCTAssertTrue(Versioning.isUmberFinchAffected("20.5529.0"))
        XCTAssertFalse(Versioning.isUmberFinchAffected("20.9373.0"))
        XCTAssertFalse(Versioning.isUmberFinchAffected("20.10192.1"))
        XCTAssertFalse(Versioning.isUmberFinchAffected("1.52386.3"))
    }

    func testRemovalAndUpdateAdvice() {
        XCTAssertTrue(Versioning.umberFinchRemoved("20.3155.2"))
        XCTAssertTrue(Versioning.umberFinchRemoved("19.39161.8"))
        XCTAssertTrue(Versioning.umberFinchRemoved("20.9373.0"))
        XCTAssertFalse(Versioning.umberFinchRemoved("20.3155.1"))

        let affected = Versioning.updateAdvice(for: "20.3155.1")
        XCTAssertTrue(affected.contains("20.3155.2"))
        let summit = Versioning.updateAdvice(for: "20.3155.2")
        XCTAssertTrue(summit.contains("Glistening Summit"))
        let later = Versioning.updateAdvice(for: "20.10192.1")
        XCTAssertTrue(later.contains("Sift"))
    }

    func testGlisteningSummitVersionHint() {
        XCTAssertTrue(Versioning.glisteningSummitLikelyBundled("20.3155.2"))
        XCTAssertFalse(Versioning.glisteningSummitLikelyBundled("20.10192.1"))
        XCTAssertFalse(Versioning.glisteningSummitLikelyBundled("20.10767.0"))
    }

    func testVersionParsingAndOrder() {
        let a = ClaudeVersion(parsing: "20.3155.1")
        let b = ClaudeVersion(parsing: "20.3155.2")
        XCTAssertNotNil(a)
        XCTAssertNotNil(b)
        XCTAssertTrue(a! < b!)
        XCTAssertNil(ClaudeVersion(parsing: "not-a-version"))
    }

    func testChatGPTDiffUploadRange() {
        XCTAssertFalse(Versioning.chatgptDiffUploadAffected("26.527.60818"))
        XCTAssertTrue(Versioning.chatgptDiffUploadAffected("26.601.20914"))
        XCTAssertTrue(Versioning.chatgptDiffUploadAffected("26.1218.102019"))
        XCTAssertFalse(Versioning.chatgptDiffUploadAffected("not-a-version"))
        XCTAssertTrue(Versioning.chatgptVersionAdvice(for: "26.1218.102019").contains("No fixed"))
        XCTAssertFalse(Versioning.chatgptVersionAdvice(for: "26.1218.102019").localizedCaseInsensitiveContains("fixed in"))
    }
}
