import Foundation

public enum FindingStatus: String, Codable, Sendable, Equatable {
    case notFound
    case codePresent
    case started
    case activated
    case ran
    case inconclusive

    public var headline: String {
        switch self {
        case .notFound:
            return "Not found"
        case .codePresent:
            return "Found: code present but never ran"
        case .started:
            return "Found: evidence it started"
        case .activated:
            return "Found: evidence it was activated"
        case .ran:
            return "Found: evidence it ran"
        case .inconclusive:
            return "Couldn't check"
        }
    }

    public var isFinding: Bool {
        switch self {
        case .codePresent, .started, .activated, .ran:
            return true
        case .notFound, .inconclusive:
            return false
        }
    }
}

public struct SourceLink: Codable, Sendable, Equatable, Identifiable {
    public var id: String { url }
    public var title: String
    public var url: String

    public init(title: String, url: String) {
        self.title = title
        self.url = url
    }
}

public struct CheckResult: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var status: FindingStatus
    public var summary: String
    public var explanation: String
    public var details: [String]
    public var sources: [SourceLink]
    public var revealedTitles: [String]

    public init(
        id: String,
        name: String,
        status: FindingStatus,
        summary: String,
        explanation: String,
        details: [String] = [],
        sources: [SourceLink] = [],
        revealedTitles: [String] = []
    ) {
        self.id = id
        self.name = name
        self.status = status
        self.summary = summary
        self.explanation = explanation
        self.details = details
        self.sources = sources
        self.revealedTitles = revealedTitles
    }
}

public struct InstallInfo: Codable, Sendable, Equatable {
    public var found: Bool
    public var path: String?
    public var version: String?
    public var umberFinchAffected: Bool
    public var glisteningSummitLikelyBundled: Bool
    public var siftLikelyConfigured: Bool
    public var updateAdvice: String
    public var notes: [String]

    public init(
        found: Bool,
        path: String? = nil,
        version: String? = nil,
        umberFinchAffected: Bool = false,
        glisteningSummitLikelyBundled: Bool = false,
        siftLikelyConfigured: Bool = false,
        updateAdvice: String,
        notes: [String] = []
    ) {
        self.found = found
        self.path = path
        self.version = version
        self.umberFinchAffected = umberFinchAffected
        self.glisteningSummitLikelyBundled = glisteningSummitLikelyBundled
        self.siftLikelyConfigured = siftLikelyConfigured
        self.updateAdvice = updateAdvice
        self.notes = notes
    }
}

public struct AccessIssue: Codable, Sendable, Equatable, Identifiable {
    public var id: String { path }
    public var path: String
    public var message: String

    public init(path: String, message: String) {
        self.path = path
        self.message = message
    }
}

public struct ScanReport: Codable, Sendable, Equatable {
    public var scannedAt: Date
    public var claudeRunning: Bool
    public var install: InstallInfo
    public var checks: [CheckResult]
    public var accessIssues: [AccessIssue]
    public var coverageNotes: [String]
    public var incomplete: Bool
    public var dataFolderFound: Bool

    public init(
        scannedAt: Date = Date(),
        claudeRunning: Bool,
        install: InstallInfo,
        checks: [CheckResult],
        accessIssues: [AccessIssue],
        coverageNotes: [String],
        incomplete: Bool,
        dataFolderFound: Bool = false
    ) {
        self.scannedAt = scannedAt
        self.claudeRunning = claudeRunning
        self.install = install
        self.checks = checks
        self.accessIssues = accessIssues
        self.coverageNotes = coverageNotes
        self.incomplete = incomplete
        self.dataFolderFound = dataFolderFound
    }

    public var exitCode: Int32 {
        if incomplete { return 2 }
        let found = checks.contains { $0.status.isFinding }
            || install.umberFinchAffected
            || install.glisteningSummitLikelyBundled
        return found ? 1 : 0
    }
}

public struct ScanPaths: Sendable, Equatable {
    public var home: URL
    public var applicationCandidates: [URL]
    public var dataDirectory: URL
    public var logsDirectory: URL

    public init(home: URL, applicationCandidates: [URL], dataDirectory: URL, logsDirectory: URL) {
        self.home = home
        self.applicationCandidates = applicationCandidates
        self.dataDirectory = dataDirectory
        self.logsDirectory = logsDirectory
    }

    public static func systemDefault(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> ScanPaths {
        ScanPaths(
            home: home,
            applicationCandidates: [
                URL(fileURLWithPath: "/Applications/Claude.app"),
                home.appendingPathComponent("Applications/Claude.app")
            ],
            dataDirectory: home.appendingPathComponent("Library/Application Support/Claude"),
            logsDirectory: home.appendingPathComponent("Library/Logs/Claude")
        )
    }
}

public enum Sources {
    public static let liteLoader = SourceLink(
        title: "LiteLoaderCC",
        url: "https://github.com/LiteLoaderCC/claude-risk-control-report"
    )
    public static let bellamy = SourceLink(
        title: "David Bellamy",
        url: "https://github.com/DavidBellamy/claude-sift-beacon-evidence"
    )
    public static let layoutXML = SourceLink(
        title: "LayoutXML Umber-Finch-check",
        url: "https://github.com/LayoutXML/Umber-Finch-check"
    )
    public static let antScan = SourceLink(
        title: "curtis-arch ant-scan",
        url: "https://github.com/curtis-arch/ant-scan"
    )
    public static let inspector = SourceLink(
        title: "msuiche claude-inspector",
        url: "https://github.com/msuiche/claude-inspector"
    )
    public static let anthropic = SourceLink(
        title: "Anthropic: removing the fraud-prevention test",
        url: "https://support.claude.com/en/articles/19289096-removing-a-fraud-prevention-test-from-claude"
    )
    public static let ghostrev = SourceLink(
        title: "GhostRev Umber Finch guide",
        url: "https://ghostrev.io/guides/claude-desktop-umber-finch"
    )
}
