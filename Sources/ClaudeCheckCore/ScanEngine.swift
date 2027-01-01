import Foundation

public enum ScanEngine {
    public static func scan(paths: ScanPaths = .systemDefault(), claudeRunning: Bool = false, chatgptRunning: Bool = false) -> ScanReport {
        var accessIssues: [AccessIssue] = []
        var coverage: [String] = []
        var incomplete = false

        let install = inspectInstall(paths: paths, coverage: &coverage)
        let dataAccess = inspectDataAccess(paths: paths, issues: &accessIssues)
        if dataAccess.denied { incomplete = true }

        let umber = checkUmberFinch(paths: paths, install: install, dataReadable: dataAccess.readable, dataDenied: dataAccess.denied, issues: &accessIssues, coverage: &coverage)
        let summit = checkGlisteningSummit(paths: paths, install: install, dataReadable: dataAccess.readable, dataDenied: dataAccess.denied, issues: &accessIssues, coverage: &coverage)
        let sift = checkSift(paths: paths, install: install, dataReadable: dataAccess.readable, dataDenied: dataAccess.denied, issues: &accessIssues, coverage: &coverage)
        let related = checkRelated(paths: paths, install: install, coverage: &coverage)

        let chatgptInstall = ChatGPTScan.inspectInstall(paths: paths, coverage: &coverage)
        let chatgptVersion = ChatGPTScan.versionCheck(install: chatgptInstall, chatgptRunning: chatgptRunning)
        let snapshots = ChatGPTScan.snapshotCheck(paths: paths, issues: &accessIssues, coverage: &coverage)
        let settings = ChatGPTScan.settingsCheck(paths: paths, issues: &accessIssues, coverage: &coverage)

        if umber.status == .inconclusive || summit.status == .inconclusive || sift.status == .inconclusive
            || chatgptVersion.status == .inconclusive || snapshots.status == .inconclusive || settings.status == .inconclusive {
            incomplete = true
        }
        if !accessIssues.isEmpty {
            incomplete = true
        }

        if claudeRunning {
            coverage.append("Claude Desktop looks open. Quit it completely and scan again so cache and storage files are not mid-write.")
        }
        if chatgptRunning {
            coverage.append("ChatGPT Desktop looks open. Quit it completely and scan again so snapshot files are not mid-write.")
        }

        return ScanReport(
            claudeRunning: claudeRunning,
            chatgptRunning: chatgptRunning,
            install: install,
            chatgptInstall: chatgptInstall,
            checks: [umber, summit, sift] + related + [chatgptVersion, snapshots, settings],
            accessIssues: accessIssues,
            coverageNotes: coverage,
            incomplete: incomplete,
            dataFolderFound: dataAccess.present
        )
    }

    static func inspectInstall(paths: ScanPaths, coverage: inout [String]) -> InstallInfo {
        for app in paths.applicationCandidates {
            let plist = app.appendingPathComponent("Contents/Info.plist")
            guard FileSearch.exists(plist) else { continue }
            let version = readVersion(plist)
            coverage.append("Found Claude Desktop at \(FileSearch.shortened(app.path, home: paths.home)).")
            return InstallInfo(
                found: true,
                path: FileSearch.shortened(app.path, home: paths.home),
                version: version,
                umberFinchAffected: version.map(Versioning.isUmberFinchAffected) ?? false,
                glisteningSummitLikelyBundled: version.map(Versioning.glisteningSummitLikelyBundled) ?? false,
                siftLikelyConfigured: true,
                updateAdvice: Versioning.updateAdvice(for: version),
                notes: versionNotes(version)
            )
        }
        coverage.append("Claude.app was not found in /Applications or ~/Applications.")
        return InstallInfo(
            found: false,
            updateAdvice: Versioning.updateAdvice(for: nil),
            notes: ["Leftover records in the Claude data folder are still checked, because an uninstall does not always remove them."]
        )
    }

    static func versionNotes(_ version: String?) -> [String] {
        guard let version else { return ["The app Info.plist did not contain a readable version."] }
        var notes: [String] = []
        if Versioning.isUmberFinchAffected(version) {
            notes.append("Version \(version) is in a documented Umber Finch range.")
        } else if Versioning.umberFinchRemoved(version) {
            notes.append("Version \(version) is at or after a documented Umber Finch removal build.")
        }
        if Versioning.glisteningSummitLikelyBundled(version) {
            notes.append("This version series may still bundle Glistening Summit web code. The file check below looks in ion-dist.asar.")
        }
        notes.append("Sift configuration was still present in the latest desktop builds researchers inspected on 30 December 2026.")
        return notes
    }

    static func readVersion(_ plist: URL) -> String? {
        guard let data = try? Data(contentsOf: plist) else { return nil }
        guard let object = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else {
            return nil
        }
        if let short = object["CFBundleShortVersionString"] as? String, !short.isEmpty { return short }
        if let version = object["CFBundleVersion"] as? String, !version.isEmpty { return version }
        return nil
    }

    static func inspectDataAccess(paths: ScanPaths, issues: inout [AccessIssue]) -> (readable: Bool, denied: Bool, present: Bool) {
        let dir = paths.dataDirectory
        if !FileSearch.exists(dir) {
            return (false, false, false)
        }
        do {
            _ = try FileSearch.listDirectory(dir)
            return (true, false, true)
        } catch {
            let denied = FileSearch.isPermissionError(error)
            issues.append(AccessIssue(
                path: FileSearch.shortened(dir.path, home: paths.home),
                message: denied
                    ? "macOS blocked access to Claude's data folder. Open System Settings → Privacy & Security → Full Disk Access, add this app, then scan again. You can also choose the folder yourself."
                    : "Claude's data folder could not be read. Check the folder permissions, then scan again."
            ))
            return (false, true, true)
        }
    }

    static let permissionFix = "Open System Settings → Privacy & Security → Full Disk Access, add this app, then scan again. You can also choose the Claude data folder yourself."

    static func resources(for install: InstallInfo, paths: ScanPaths) -> URL? {
        guard let path = install.path else { return nil }
        let app: URL
        if path.hasPrefix("~/") {
            app = paths.home.appendingPathComponent(String(path.dropFirst(2)))
        } else {
            app = URL(fileURLWithPath: path)
        }
        return app.appendingPathComponent("Contents/Resources")
    }

    static func ionDist(resources: URL) -> URL? {
        let candidates = [
            resources.appendingPathComponent("ion-dist.asar"),
            resources.appendingPathComponent("app.asar.unpacked/ion-dist.asar")
        ]
        return candidates.first(where: FileSearch.exists)
    }

    static func checkUmberFinch(
        paths: ScanPaths,
        install: InstallInfo,
        dataReadable: Bool,
        dataDenied: Bool,
        issues: inout [AccessIssue],
        coverage: inout [String]
    ) -> CheckResult {
        var details: [String] = []
        var codePresent = false

        if let resources = resources(for: install, paths: paths) {
            let loose = resources.appendingPathComponent("umber-finch.bin")
            if FileSearch.exists(loose) {
                codePresent = true
                details.append("Found a loose umber-finch.bin in the app Resources folder.")
            }
            let asar = resources.appendingPathComponent("app.asar")
            if FileSearch.exists(asar) {
                if AsarArchive.member(in: asar, path: "resources/umber-finch.bin") != nil
                    || AsarArchive.member(in: asar, path: "umber-finch.bin") != nil {
                    codePresent = true
                    details.append("app.asar lists a packed umber-finch.bin payload.")
                }
                let markers = ["umber-finch", "umberFinch", "umberFinchAsk", "sendUmberFinch"]
                for marker in markers where FileSearch.contains(asar, needle: Data(marker.utf8)) {
                    codePresent = true
                    details.append("app.asar contains the marker \(marker).")
                    break
                }
                coverage.append("Searched app.asar for the Umber Finch payload name and wrapper markers.")
            }
        }

        var started = false
        var activated = false
        var ran = false
        var broken = false

        if dataReadable {
            let found = Records.findUmberRecords(in: paths.dataDirectory)
            if !found.unreadable.isEmpty {
                broken = true
                details.append("A Umber Finch record exists but could not be read.")
            }
            for record in found.records where record.hasData {
                switch record.name {
                case "umber-finch":
                    started = true
                    details.append("umber-finch.json is present.")
                case "umber-finch-2":
                    activated = true
                    details.append("umber-finch-2.json is present.")
                case "umber-finch-3":
                    ran = true
                    details.append("umber-finch-3.json is present.")
                default:
                    break
                }
                if !record.timestamps.isEmpty {
                    details.append("\(record.name) recorded time: \(record.timestamps.joined(separator: ", ")).")
                }
            }
            if found.records.isEmpty {
                details.append("No umber-finch JSON records were found in the data folder.")
            }
        }

        let logs = Logs.scan(directory: paths.logsDirectory)
        coverage.append("Read \(logs.filesRead) Claude log file(s).")
        if logs.workerForked {
            activated = true
            details.append("Logs show [umber-finch] worker forked.")
        } else if !logs.umberLines.isEmpty {
            started = true
            details.append("Logs mention umber-finch.")
        }
        if !logs.versions.isEmpty {
            details.append("Versions mentioned in logs: \(logs.versions.joined(separator: ", ")).")
        }

        let status: FindingStatus
        let summary: String
        if ran {
            status = .ran
            summary = "The server accepted a Umber Finch report from this Mac."
        } else if activated {
            status = .activated
            summary = "The module appears to have been unlocked. That does not prove a finished report was accepted."
        } else if started {
            status = .started
            summary = "Claude asked the server about the check. Anthropic says that file alone does not mean data was collected."
        } else if codePresent {
            status = .codePresent
            summary = "The encrypted module or its wrapper is in this install. No local record shows that it ran."
        } else if broken || dataDenied {
            status = .inconclusive
            summary = broken
                ? "A Umber Finch record could not be read. \(permissionFix)"
                : "Umber Finch records could not be read. \(permissionFix)"
        } else {
            status = .notFound
            summary = "No Umber Finch code or local run records were found. Missing traces are not proof it never ran."
        }

        return CheckResult(
            id: "umber-finch",
            name: "Umber Finch",
            status: status,
            summary: summary,
            explanation: "Encrypted device-check module. Local records show whether it started, unlocked, or sent a report. This app shows only record names and times.",
            details: details,
            sources: [Sources.liteLoader, Sources.anthropic, Sources.layoutXML, Sources.inspector, Sources.ghostrev]
        )
    }

    static func checkGlisteningSummit(
        paths: ScanPaths,
        install: InstallInfo,
        dataReadable: Bool,
        dataDenied: Bool,
        issues: inout [AccessIssue],
        coverage: inout [String]
    ) -> CheckResult {
        var details: [String] = []
        var codePresent = false
        var started = false
        var prepared = false
        var storageDenied = false

        if let resources = resources(for: install, paths: paths), let ion = ionDist(resources: resources) {
            coverage.append("Searched \(ion.lastPathComponent) for cai_glistening_summit and SendBrowserReport.")
            if FileSearch.contains(ion, needle: Data("cai_glistening_summit".utf8)) {
                codePresent = true
                details.append("ion-dist.asar contains cai_glistening_summit.")
            }
            if FileSearch.contains(ion, needle: Data("SendBrowserReport".utf8)) {
                codePresent = true
                details.append("ion-dist.asar contains SendBrowserReport.")
            }
            if !codePresent {
                details.append("The bundled web archive does not contain the Glistening Summit identifiers researchers used.")
            }
        } else if install.found {
            details.append("ion-dist.asar was not found next to the app resources.")
        }

        if dataReadable {
            let storage = LocalStorage.scan(dataDirectory: paths.dataDirectory)
            coverage.append("Read \(storage.filesRead) local-storage file(s) for Glistening Summit keys.")
            if storage.denied {
                storageDenied = true
                issues.append(AccessIssue(
                    path: FileSearch.shortened(paths.dataDirectory.appendingPathComponent("Local Storage/leveldb").path, home: paths.home),
                    message: "Local Storage could not be read. \(permissionFix)"
                ))
            }
            if storage.next {
                started = true
                details.append("Local Storage contains cai_glistening_summit.next.")
            }
            if storage.last {
                prepared = true
                details.append("Local Storage contains cai_glistening_summit.last.")
            }
            if storage.filesRead > 0 && !storage.next && !storage.last {
                details.append("No cai_glistening_summit.next or .last key was found in local storage.")
            }

            let cacheDirs = cacheDirectories(dataDirectory: paths.dataDirectory)
            for dir in cacheDirs {
                if directoryContains(dir, needle: Data("cai_glistening_summit".utf8)) {
                    started = true
                    details.append("A cached web bundle still contains cai_glistening_summit.")
                    break
                }
            }
        }

        let status: FindingStatus
        let summary: String
        if prepared {
            status = .ran
            summary = "Local storage shows Glistening Summit prepared a report. That does not prove the server accepted it."
        } else if started {
            status = .started
            summary = "Local traces show Glistening Summit started. Nobody has published proof that a report was uploaded from a real Mac."
        } else if codePresent {
            status = .codePresent
            summary = "The bundled web code still contains Glistening Summit. LiteLoaderCC found it switched off in the shipped copy of 20.3155.2."
        } else if dataDenied || storageDenied {
            status = .inconclusive
            summary = "Glistening Summit traces could not be read. \(permissionFix)"
        } else {
            status = .notFound
            summary = "No Glistening Summit code or local start records were found."
        }

        return CheckResult(
            id: "glistening-summit",
            name: "Glistening Summit",
            status: status,
            summary: summary,
            explanation: "Browser report code in Claude's bundled web archive. Local Storage keys show whether it started or prepared a report.",
            details: details,
            sources: [Sources.liteLoader, Sources.layoutXML, Sources.antScan]
        )
    }

    static func checkSift(
        paths: ScanPaths,
        install: InstallInfo,
        dataReadable: Bool,
        dataDenied: Bool,
        issues: inout [AccessIssue],
        coverage: inout [String]
    ) -> CheckResult {
        var details: [String] = []
        var codePresent = false
        var titles: [String] = []

        if let resources = resources(for: install, paths: paths), let ion = ionDist(resources: resources) {
            let markers = ["siftBeaconKey", "siftCdnHost", "sift_browser_script_kill_switch", "s-cdn.anthropic.com"]
            var hits: [String] = []
            for marker in markers where FileSearch.contains(ion, needle: Data(marker.utf8)) {
                hits.append(marker)
            }
            if !hits.isEmpty {
                codePresent = true
                details.append("ion-dist.asar contains Sift configuration: \(hits.joined(separator: ", ")).")
            }
            coverage.append("Searched ion-dist.asar for Sift configuration strings.")
        }

        var cache = SiftCacheScan(beacons: [], scriptCached: false, filesRead: 0, unreadable: 0, directories: [])
        var cookiePresent = false
        if dataReadable {
            let dirs = cacheDirectories(dataDirectory: paths.dataDirectory)
            cache = SimpleCache.scan(directories: dirs)
            coverage.append("Read \(cache.filesRead) cache file(s) in \(cache.directories.count) cache folder(s).")
            if cache.unreadable > 0 {
                details.append("\(cache.unreadable) cache file(s) could not be read. Quit Claude and scan again.")
            }
            if cache.scriptCached {
                details.append("The cache still holds Sift's script from s-cdn.anthropic.com.")
            }
            if !cache.beacons.isEmpty {
                details.append("Cached Sift image beacons: \(cache.beacons.count).")
                let dates = cache.beacons.compactMap(\.dateHeader)
                if let first = dates.first, let last = dates.last {
                    details.append(first == last ? "Beacon date: \(first)." : "Beacon dates run from \(first) to \(last).")
                }
                let withAccount = cache.beacons.filter(\.hasAccountID).count
                let withChat = cache.beacons.filter(\.hasChatAddress).count
                let withTitle = cache.beacons.filter { beacon in
                    guard let title = beacon.title else { return false }
                    return !SimpleCache.isGenericTitle(title)
                }.count
                details.append("Beacons that include an account ID field: \(withAccount).")
                details.append("Beacons whose page address looks like a chat: \(withChat).")
                details.append("Beacons with a non-generic page title: \(withTitle). Titles stay hidden until you reveal them.")
                if cache.beacons.contains(where: \.hasSiftCertificate) {
                    details.append("At least one cached response includes a Sift Science certificate name.")
                }
                if cache.beacons.contains(where: \.hasHexagonHost) {
                    details.append("At least one cached response names b-0.hexagon-cdn.com, the documented CNAME target.")
                }
                titles = cache.beacons.compactMap { beacon in
                    guard let title = beacon.title, !title.isEmpty else { return nil }
                    let date = beacon.dateHeader ?? "undated"
                    return "\(date): \(title)"
                }
            } else if cache.filesRead > 0 {
                details.append("No s-cdn.anthropic.com/images/ beacon was found in the retained cache. Claude clears older entries.")
            }

            let cookies = Cookies.hasSSID(dataDirectory: paths.dataDirectory)
            if cookies.present {
                cookiePresent = true
                details.append("A __ssid cookie is present. The value is not shown.")
            } else if cookies.checked {
                details.append("No __ssid cookie was found.")
            }
        }

        let status: FindingStatus
        let summary: String
        if !cache.beacons.isEmpty {
            status = .ran
            summary = "Cached Sift beacons show the fingerprint script sent image requests from this Mac."
        } else if cache.scriptCached || cookiePresent {
            status = .activated
            summary = "Sift's script or its __ssid cookie is still on disk. Older beacons may already have been cleared."
        } else if codePresent {
            status = .codePresent
            summary = "This install still contains Sift configuration. That does not by itself prove a beacon was sent."
        } else if dataDenied {
            status = .inconclusive
            summary = "Sift cache and cookies could not be read. \(permissionFix)"
        } else {
            status = .notFound
            summary = "No Sift configuration or retained cache evidence was found."
        }

        details.append("Anthropic's response")
        details.append(VendorResponses.siftSummary)
        details.append(VendorResponses.siftDesktopRange)
        details.append(Sources.anthropicSift.url)
        details.append(VendorResponses.mobileNote)

        return CheckResult(
            id: "sift",
            name: "Sift",
            status: status,
            summary: summary,
            explanation: "Fraud script that can send page titles in image requests. Titles stay hidden until you reveal them. Account IDs, cookies, and fingerprints are never shown.",
            details: details,
            sources: [Sources.liteLoader, Sources.bellamy, Sources.layoutXML, Sources.antScan, Sources.anthropicSift],
            revealedTitles: titles
        )
    }

    static func checkRelated(paths: ScanPaths, install: InstallInfo, coverage: inout [String]) -> [CheckResult] {
        var results: [CheckResult] = []
        guard let resources = resources(for: install, paths: paths), let ion = ionDist(resources: resources) else {
            return results
        }

        let siblings: [(String, String)] = [
            ("console_mellow_thicket", "Console sibling flag"),
            ("verification_portal_dapper_pebble", "Trust-portal sibling flag")
        ]
        var siblingHits: [String] = []
        for (marker, label) in siblings where FileSearch.contains(ion, needle: Data(marker.utf8)) {
            siblingHits.append("\(label) (\(marker))")
        }
        results.append(CheckResult(
            id: "related-flags",
            name: "Related browser-report flags",
            status: siblingHits.isEmpty ? .notFound : .codePresent,
            summary: siblingHits.isEmpty
                ? "The Console and trust-portal sibling flags were not found in the bundled web code."
                : "Sibling flags from the same browser-report machinery are still in the bundled web code.",
            explanation: "Sibling flags reported next to Glistening Summit. They are not the Umber Finch module.",
            details: siblingHits,
            sources: [SourceLink(title: "sysnote Glistening Summit comparison", url: "https://sysnote.net/news/claude-desktop-20-10192-1-drops-glistening-summit-a-browser-device-signal-check")]
        ))

        let hcaptcha = FileSearch.contains(ion, needle: Data("js.hcaptcha.com".utf8))
            || FileSearch.contains(ion, needle: Data("browser_report".utf8))
        coverage.append("Checked ion-dist.asar for the browser_report / hCaptcha markers claude-inspector reports separately.")
        results.append(CheckResult(
            id: "browser-report",
            name: "Browser report / hCaptcha markers",
            status: hcaptcha ? .codePresent : .notFound,
            summary: hcaptcha
                ? "The bundled web code still contains browser_report or hCaptcha markers."
                : "Those browser-report markers were not found.",
            explanation: "Browser-report markers checked separately from Umber Finch. They are not proof a report was sent.",
            details: [],
            sources: [Sources.inspector]
        ))
        return results
    }

    static func cacheDirectories(dataDirectory: URL) -> [URL] {
        var candidates: [URL] = [
            dataDirectory.appendingPathComponent("Cache.noindex/Cache_Data"),
            dataDirectory.appendingPathComponent("Cache/Cache_Data")
        ]
        if !candidates.contains(where: FileSearch.isDirectory) {
            candidates.append(contentsOf: [
                dataDirectory.appendingPathComponent("Cache.noindex"),
                dataDirectory.appendingPathComponent("Cache")
            ])
        }
        candidates.append(dataDirectory.appendingPathComponent("Shared Dictionary/cache"))
        let partitions = dataDirectory.appendingPathComponent("Partitions")
        if let children = try? FileSearch.listDirectory(partitions) {
            for child in children where FileSearch.isDirectory(child) {
                candidates.append(child.appendingPathComponent("Cache.noindex/Cache_Data"))
                candidates.append(child.appendingPathComponent("Cache/Cache_Data"))
            }
        }

        var seen = Set<String>()
        var result: [URL] = []
        for url in candidates where FileSearch.isDirectory(url) {
            let key = FileSearch.inodeKey(for: url) ?? url.path
            if seen.insert(key).inserted {
                result.append(url)
            }
        }
        return result
    }

    static func directoryContains(_ directory: URL, needle: Data) -> Bool {
        guard let files = try? FileSearch.listDirectory(directory) else { return false }
        for file in files {
            if FileSearch.contains(file, needle: needle) { return true }
        }
        return false
    }
}
