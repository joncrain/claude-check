import Foundation

enum ChatGPTScan {
    static let permissionFix = "Open System Settings → Privacy & Security → Full Disk Access, add this app, then scan again."

    static func inspectInstall(paths: ScanPaths, coverage: inout [String]) -> ChatGPTInstall {
        for app in paths.chatgptApplicationCandidates {
            let plist = app.appendingPathComponent("Contents/Info.plist")
            guard FileSearch.exists(plist) else { continue }
            let info = readPlist(plist)
            let version = info.version
            coverage.append("Found ChatGPT Desktop at \(FileSearch.shortened(app.path, home: paths.home)).")
            var notes = [Versioning.chatgptVersionAdvice(for: version)]
            if let bundle = info.bundleIdentifier {
                notes.append("Bundle id: \(bundle).")
            }
            return ChatGPTInstall(
                found: true,
                path: FileSearch.shortened(app.path, home: paths.home),
                version: version,
                bundleIdentifier: info.bundleIdentifier,
                affected: version.map(Versioning.chatgptDiffUploadAffected) ?? false,
                notes: notes
            )
        }
        coverage.append("ChatGPT.app was not found in /Applications or ~/Applications.")
        return ChatGPTInstall(
            found: false,
            notes: ["ChatGPT.app was not found."]
        )
    }

    static func versionCheck(install: ChatGPTInstall, chatgptRunning: Bool) -> CheckResult {
        var details: [String] = []
        if let path = install.path { details.append(path) }
        if let version = install.version { details.append("Version \(version)") }
        if let bundle = install.bundleIdentifier { details.append("Bundle id: \(bundle)") }
        if chatgptRunning {
            details.append("ChatGPT Desktop is open. Quit it and scan again.")
        }

        let status: FindingStatus
        let summary: String
        if !install.found {
            status = .notFound
            summary = "ChatGPT Desktop is not installed."
        } else if install.version == nil || ClaudeVersion(parsing: install.version ?? "") == nil {
            status = .inconclusive
            summary = "ChatGPT Desktop is installed, but its version could not be read."
        } else if install.affected {
            status = .codePresent
            summary = "This ChatGPT Desktop version is in the range that contained the diff-upload bug."
        } else {
            status = .notFound
            summary = "This ChatGPT Desktop version is before the documented June 2026 start of the bug."
        }

        return CheckResult(
            id: "chatgpt-version",
            name: "Installed app",
            status: status,
            summary: summary,
            explanation: install.found
                ? Versioning.chatgptVersionAdvice(for: install.version)
                : "Not installed. Builds from June 2026 onward had the bug. No fixed version has been published.",
            details: details,
            sources: [Sources.mooth, Sources.authon, Sources.decoder, Sources.hol]
        )
    }

    static func snapshotCheck(
        paths: ScanPaths,
        issues: inout [AccessIssue],
        coverage: inout [String]
    ) -> CheckResult {
        let directory = paths.snapshotDirectory
        let short = FileSearch.shortened(directory.path, home: paths.home)
        var details: [String] = ["Folder: \(short)"]
        var revealed: [String] = []

        if !FileSearch.exists(directory) {
            coverage.append("No ChatGPT turn-diff snapshot folder at \(short).")
            details.append("No snapshot files.")
            return CheckResult(
                id: "chatgpt-snapshots",
                name: "Diff snapshots",
                status: .notFound,
                summary: "No saved diff snapshots were found.",
                explanation: snapshotExplanation,
                details: details,
                sources: [Sources.mooth, Sources.authon, Sources.hol]
            )
        }

        let listed: [URL]
        do {
            listed = try listFiles(directory)
        } catch {
            issues.append(AccessIssue(path: short, message: "Could not read the ChatGPT snapshot folder. \(permissionFix)"))
            details.append("The snapshot folder could not be read.")
            return CheckResult(
                id: "chatgpt-snapshots",
                name: "Diff snapshots",
                status: .inconclusive,
                summary: "Saved diff snapshots could not be read.",
                explanation: snapshotExplanation,
                details: details,
                sources: [Sources.mooth, Sources.authon, Sources.hol]
            )
        }

        coverage.append("Read \(listed.count) file(s) under \(short).")
        if listed.isEmpty {
            details.append("No snapshot files.")
            return CheckResult(
                id: "chatgpt-snapshots",
                name: "Diff snapshots",
                status: .notFound,
                summary: "No saved diff snapshots were found.",
                explanation: snapshotExplanation,
                details: details,
                sources: [Sources.mooth, Sources.authon, Sources.hol]
            )
        }

        let dates = listed.compactMap { modificationDate($0) }.sorted()
        details.append("Saved snapshots: \(listed.count).")
        if let first = dates.first, let last = dates.last {
            let formatter = dateFormatter
            let firstDay = formatter.string(from: first)
            let lastDay = formatter.string(from: last)
            details.append(
                firstDay == lastDay
                    ? "Date: \(firstDay)."
                    : "Dates: \(firstDay) to \(lastDay)."
            )
        }

        var secretFiles = 0
        for file in listed {
            let types = SecretScan.types(in: file)
            guard !types.isEmpty else { continue }
            secretFiles += 1
            let name = FileSearch.shortened(file.path, home: paths.home)
            revealed.append("\(name): \(types.joined(separator: ", "))")
        }
        if secretFiles > 0 {
            details.append("Secret-looking content in \(secretFiles) file(s). Reveal for names and types.")
            details.append("Rotate listed keys. You can delete the snapshots yourself.")
        } else {
            details.append("No secret-looking content found. You can delete the snapshots yourself.")
        }

        return CheckResult(
            id: "chatgpt-snapshots",
            name: "Diff snapshots",
            status: .ran,
            summary: "Saved workspace snapshots are still on this Mac.",
            explanation: snapshotExplanation,
            details: details,
            sources: [Sources.mooth, Sources.authon, Sources.hol],
            revealedTitles: revealed
        )
    }

    static func settingsCheck(
        paths: ScanPaths,
        issues: inout [AccessIssue],
        coverage: inout [String]
    ) -> CheckResult {
        let config = paths.codexConfig
        let short = FileSearch.shortened(config.path, home: paths.home)
        var details: [String] = []

        if !FileSearch.exists(config) {
            coverage.append("No Codex config at \(short).")
            details.append("No config.toml.")
            return CheckResult(
                id: "chatgpt-settings",
                name: "Settings",
                status: .notFound,
                summary: "No Codex analytics setting was found.",
                explanation: settingsExplanation,
                details: details,
                sources: [Sources.mooth, Sources.authon]
            )
        }

        let text: String
        do {
            text = try String(contentsOf: config, encoding: .utf8)
        } catch {
            issues.append(AccessIssue(path: short, message: "Could not read \(short). \(permissionFix)"))
            details.append("config.toml could not be read.")
            return CheckResult(
                id: "chatgpt-settings",
                name: "Settings",
                status: .inconclusive,
                summary: "Codex settings could not be read.",
                explanation: settingsExplanation,
                details: details,
                sources: [Sources.mooth, Sources.authon]
            )
        }

        coverage.append("Read \(short).")
        let parsed = CodexConfig.parse(text)
        if parsed.analyticsEnabled == false {
            details.append("[analytics] enabled = false is set.")
        } else if parsed.analyticsEnabled == true {
            details.append("[analytics] enabled = true is set.")
        } else if parsed.analyticsSectionPresent {
            details.append("[analytics] is present, but enabled is not set to false.")
        } else {
            details.append("[analytics] enabled = false is not set.")
        }
        if let mode = parsed.gitReviewMode {
            details.append("git-review-mode: \(mode).")
        }

        return CheckResult(
            id: "chatgpt-settings",
            name: "Settings",
            status: .notFound,
            summary: "Codex settings were read. They are informational.",
            explanation: settingsExplanation,
            details: details,
            sources: [Sources.mooth, Sources.authon]
        )
    }

    private static let snapshotExplanation = "Workspace copies kept about seven days. They can include uncommitted and unignored files. An empty folder is not proof nothing was sent."

    private static let settingsExplanation = "Informational only. Turning analytics off did not stop the upload. git-review-mode was not verified as a control."

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static func readPlist(_ plist: URL) -> (version: String?, bundleIdentifier: String?) {
        guard let data = try? Data(contentsOf: plist),
              let object = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any]
        else { return (nil, nil) }
        let version: String?
        if let short = object["CFBundleShortVersionString"] as? String, !short.isEmpty {
            version = short
        } else if let build = object["CFBundleVersion"] as? String, !build.isEmpty {
            version = build
        } else {
            version = nil
        }
        return (version, object["CFBundleIdentifier"] as? String)
    }

    private static func listFiles(_ directory: URL) throws -> [URL] {
        _ = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            throw CocoaError(.fileReadNoPermission)
        }
        var files: [URL] = []
        for case let url as URL in enumerator {
            let values = try url.resourceValues(forKeys: [.isRegularFileKey])
            if values.isRegularFile == true {
                files.append(url)
            }
        }
        return files.sorted { $0.path < $1.path }
    }

    private static func modificationDate(_ url: URL) -> Date? {
        try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }
}

enum SecretScan {
    static func types(in url: URL) -> [String] {
        var found: [String] = []
        let name = url.lastPathComponent.lowercased()
        if name.hasSuffix(".pem") || name.hasSuffix(".key") {
            found.append("key file name")
        }
        let text = readableText(url)
        if text.range(of: #"(?m)^[+-]?[A-Z][A-Z0-9_]+=\S+"#, options: .regularExpression) != nil {
            found.append(".env-style assignment")
        }
        if text.range(of: #"AKIA[0-9A-Z]{16}"#, options: .regularExpression) != nil {
            found.append("AWS access key")
        }
        if text.range(of: #"sk-[A-Za-z0-9_-]{8,}"#, options: .regularExpression) != nil {
            found.append("OpenAI key")
        }
        if text.range(of: #"ghp_[A-Za-z0-9]{8,}"#, options: .regularExpression) != nil
            || text.range(of: #"github_pat_[A-Za-z0-9_]{8,}"#, options: .regularExpression) != nil {
            found.append("GitHub token")
        }
        if text.range(of: #"-----BEGIN [A-Z ]*PRIVATE KEY-----"#, options: .regularExpression) != nil {
            found.append("private key")
        }
        return found
    }

    private static func readableText(_ url: URL) -> String {
        // ponytail: 2 MiB cap per snapshot file; raise if a retained checkpoint is larger and secrets sit past the cut
        let data = (try? FileSearch.readPrefix(url, maxBytes: 2 * 1024 * 1024)) ?? Data()
        if let utf8 = String(data: data, encoding: .utf8) {
            return utf8
        }
        return String(decoding: data, as: UTF8.self)
    }
}

enum CodexConfig {
    struct Parsed {
        var analyticsSectionPresent = false
        var analyticsEnabled: Bool?
        var gitReviewMode: String?
    }

    static func parse(_ text: String) -> Parsed {
        var parsed = Parsed()
        var section = ""
        for rawLine in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#") || line.isEmpty { continue }
            if line.hasPrefix("[") && line.hasSuffix("]") {
                section = String(line.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
                if section == "analytics" { parsed.analyticsSectionPresent = true }
                continue
            }
            let parts = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2 else { continue }
            let key = parts[0]
            let value = stripQuotes(parts[1])
            if section == "analytics" && key == "enabled" {
                if value == "false" { parsed.analyticsEnabled = false }
                if value == "true" { parsed.analyticsEnabled = true }
            }
            if key == "git-review-mode" || key == "git_review_mode" {
                parsed.gitReviewMode = value
            }
        }
        return parsed
    }

    private static func stripQuotes(_ value: String) -> String {
        var trimmed = value
        if let hash = trimmed.firstIndex(of: "#") {
            trimmed = String(trimmed[..<hash]).trimmingCharacters(in: .whitespaces)
        }
        if (trimmed.hasPrefix("\"") && trimmed.hasSuffix("\"")) || (trimmed.hasPrefix("'") && trimmed.hasSuffix("'")) {
            return String(trimmed.dropFirst().dropLast())
        }
        return trimmed
    }
}
