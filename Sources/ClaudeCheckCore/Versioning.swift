import Foundation

public struct ClaudeVersion: Comparable, Equatable, Sendable, CustomStringConvertible {
    public var major: Int
    public var minor: Int
    public var patch: Int
    public var raw: String

    public var description: String { raw }

    public init?(parsing raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 2,
              let major = Int(parts[0]),
              let minor = Int(parts[1])
        else { return nil }
        let patch = parts.count >= 3 ? Int(parts[2]) ?? 0 : 0
        self.major = major
        self.minor = minor
        self.patch = patch
        self.raw = trimmed
    }

    public static func < (lhs: ClaudeVersion, rhs: ClaudeVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        return lhs.patch < rhs.patch
    }
}

public enum Versioning {
    /// Documented Umber Finch series from LayoutXML, claude-inspector, LiteLoaderCC, and Anthropic.
    public static func isUmberFinchAffected(_ raw: String) -> Bool {
        guard let version = ClaudeVersion(parsing: raw) else { return false }
        if version.major == 19 && version.minor == 28495 { return true }
        if version.major == 19 && version.minor == 39161 { return version.patch <= 7 }
        if version.major == 19 && version.minor == 56994 { return true }
        if version.major == 20 && version.minor == 3155 { return version.patch <= 1 }
        // Reported for Windows 20.5529.0; treat as affected until a Mac package is shown clean.
        if version.major == 20 && version.minor == 5529 { return version.patch == 0 }
        return false
    }

    public static func umberFinchRemoved(_ raw: String) -> Bool {
        guard let version = ClaudeVersion(parsing: raw) else { return false }
        if version.major == 19 && version.minor == 39161 { return version.patch >= 8 }
        if version.major == 20 && version.minor == 3155 { return version.patch >= 2 }
        if version.major == 20 && version.minor >= 9373 { return true }
        if version.major == 20 && version.minor > 3155 { return true }
        if version.major > 20 { return true }
        return false
    }

    /// LiteLoaderCC found Glistening Summit in 20.3155.2 bundled web code and gone from 20.10192.0+.
    public static func glisteningSummitLikelyBundled(_ raw: String) -> Bool {
        guard let version = ClaudeVersion(parsing: raw) else { return false }
        if version.major == 20 && version.minor == 3155 { return true }
        if version.major == 20 && version.minor < 3155 { return true }
        if version.major == 19 { return true }
        if version.major == 20 && version.minor >= 10192 { return false }
        if version.major == 20 && version.minor >= 9373 && version.minor < 10192 { return true }
        return version.major < 20
    }

    public static func updateAdvice(for raw: String?) -> String {
        guard let raw, let version = ClaudeVersion(parsing: raw) else {
            return "Claude Desktop was not found, or its version could not be read. If you use the app, install the current release from claude.ai/download."
        }
        if isUmberFinchAffected(raw) {
            return "This version is in the documented Umber Finch range. Update Claude Desktop. Anthropic names 20.3155.2 on the stable channel, 19.39161.8 on the staggered channel, and 20.9373.0 or higher on the latest channel as the builds that remove that code. A later 20.10192.x build also drops Glistening Summit. Sift configuration was still present after those updates."
        }
        if version.major == 20 && version.minor == 3155 && version.patch >= 2 {
            return "Umber Finch was removed in this series, but 20.3155.2 still shipped Glistening Summit in its bundled web code. Updating to 20.10192.0 or later removes that bundled check. Sift configuration remained in the later builds researchers inspected."
        }
        if glisteningSummitLikelyBundled(raw) && !umberFinchRemoved(raw) {
            return "This version may still include older device-check code. Update Claude Desktop to a current release."
        }
        if version.major == 20 && version.minor >= 10192 {
            return "This version is past the Umber Finch and Glistening Summit removals documented on 28–30 December 2026. Researchers still found Sift configuration in 20.10192.1 and 20.10767.0."
        }
        if umberFinchRemoved(raw) {
            return "This version is outside the documented Umber Finch range. Confirm Glistening Summit and Sift from the file checks below, because Claude can also load newer web code from its website."
        }
        return "This version is outside the documented Umber Finch ranges. File checks below still look for leftover records and for Sift."
    }

    /// Authon, citing the openai/codex#71902 follow-up: the raw-diff analytics
    /// implementation first appears in 26.601.20914 (June 2, 2026) and is absent
    /// from 26.527.60818 (June 1). No source publishes a fixed client version.
    public static let chatgptDiffUploadStart = "26.601.20914"
    public static let chatgptDiffUploadAbsent = "26.527.60818"

    public static func chatgptDiffUploadAffected(_ raw: String) -> Bool {
        guard let version = ClaudeVersion(parsing: raw),
              let start = ClaudeVersion(parsing: chatgptDiffUploadStart)
        else { return false }
        return version >= start
    }

    public static func chatgptVersionAdvice(for raw: String?) -> String {
        guard let raw, ClaudeVersion(parsing: raw) != nil else {
            return "ChatGPT.app was found, but its version could not be read. Builds from June 2026 onward had the bug. No fixed client version has been published."
        }
        if chatgptDiffUploadAffected(raw) {
            return "This version is at or after \(chatgptDiffUploadStart) (June 2, 2026), the earliest inspected build that contained the raw-diff analytics code. \(chatgptDiffUploadAbsent) (June 1) did not. OpenAI says it disabled the feature and its servers discard these events. No fixed ChatGPT Desktop version has been published."
        }
        return "This version is before \(chatgptDiffUploadStart). The June 1 build \(chatgptDiffUploadAbsent) did not contain the raw-diff analytics code. Later builds from June 2026 onward had the bug. No fixed client version has been published."
    }
}
