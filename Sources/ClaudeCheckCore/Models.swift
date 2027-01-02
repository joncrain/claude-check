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

    public var displayHeadline: String {
        if id == "chatgpt-snapshots", status == .ran {
            return "Found: saved workspace copies"
        }
        return status.headline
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

public struct ChatGPTInstall: Codable, Sendable, Equatable {
    public var found: Bool
    public var path: String?
    public var version: String?
    public var bundleIdentifier: String?
    public var affected: Bool
    public var notes: [String]

    public init(
        found: Bool,
        path: String? = nil,
        version: String? = nil,
        bundleIdentifier: String? = nil,
        affected: Bool = false,
        notes: [String] = []
    ) {
        self.found = found
        self.path = path
        self.version = version
        self.bundleIdentifier = bundleIdentifier
        self.affected = affected
        self.notes = notes
    }
}

public struct ScanReport: Codable, Sendable, Equatable {
    public var scannedAt: Date
    public var claudeRunning: Bool
    public var chatgptRunning: Bool
    public var install: InstallInfo
    public var chatgptInstall: ChatGPTInstall
    public var checks: [CheckResult]
    public var accessIssues: [AccessIssue]
    public var coverageNotes: [String]
    public var incomplete: Bool
    public var dataFolderFound: Bool

    public init(
        scannedAt: Date = Date(),
        claudeRunning: Bool,
        chatgptRunning: Bool = false,
        install: InstallInfo,
        chatgptInstall: ChatGPTInstall = ChatGPTInstall(found: false),
        checks: [CheckResult],
        accessIssues: [AccessIssue],
        coverageNotes: [String],
        incomplete: Bool,
        dataFolderFound: Bool = false
    ) {
        self.scannedAt = scannedAt
        self.claudeRunning = claudeRunning
        self.chatgptRunning = chatgptRunning
        self.install = install
        self.chatgptInstall = chatgptInstall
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
            || chatgptInstall.affected
        return found ? 1 : 0
    }
}

public struct ScanPaths: Sendable, Equatable {
    public var home: URL
    public var applicationCandidates: [URL]
    public var dataDirectory: URL
    public var logsDirectory: URL
    public var chatgptApplicationCandidates: [URL]
    public var codexDirectory: URL

    public init(
        home: URL,
        applicationCandidates: [URL],
        dataDirectory: URL,
        logsDirectory: URL,
        chatgptApplicationCandidates: [URL]? = nil,
        codexDirectory: URL? = nil
    ) {
        self.home = home
        self.applicationCandidates = applicationCandidates
        self.dataDirectory = dataDirectory
        self.logsDirectory = logsDirectory
        self.chatgptApplicationCandidates = chatgptApplicationCandidates ?? [
            home.appendingPathComponent("Applications/ChatGPT.app")
        ]
        self.codexDirectory = codexDirectory ?? home.appendingPathComponent(".codex")
    }

    public static func systemDefault(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> ScanPaths {
        ScanPaths(
            home: home,
            applicationCandidates: [
                URL(fileURLWithPath: "/Applications/Claude.app"),
                home.appendingPathComponent("Applications/Claude.app")
            ],
            dataDirectory: home.appendingPathComponent("Library/Application Support/Claude"),
            logsDirectory: home.appendingPathComponent("Library/Logs/Claude"),
            chatgptApplicationCandidates: [
                URL(fileURLWithPath: "/Applications/ChatGPT.app"),
                home.appendingPathComponent("Applications/ChatGPT.app")
            ],
            codexDirectory: home.appendingPathComponent(".codex")
        )
    }

    public var snapshotDirectory: URL {
        codexDirectory.appendingPathComponent("turn-diff-snapshots/checkpoints")
    }

    public var codexConfig: URL {
        codexDirectory.appendingPathComponent("config.toml")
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
    public static let anthropicSift = SourceLink(
        title: "Anthropic: chat titles and location data shared with Sift",
        url: "https://support.claude.com/en/articles/19350237-chat-titles-and-location-data-erroneously-shared-with-our-fraud-prevention-provider"
    )
    public static let mooth = SourceLink(
        title: "Mooth",
        url: "https://mooth.ai/blog/chatgpt-desktop-privacy-switch-bypass"
    )
    public static let authon = SourceLink(
        title: "Authon",
        url: "https://blog.authon.dev/chatgpt-desktop-privacy-settings-code-upload-git-diffs"
    )
    public static let decoder = SourceLink(
        title: "The Decoder",
        url: "https://the-decoder.com/openais-desktop-app-kept-sending-local-code-to-its-servers-despite-privacy-opt-outs/"
    )
    public static let hol = SourceLink(
        title: "HOL",
        url: "https://hol.org/blog/chatgpt-desktop-code-upload"
    )
}

public enum VendorResponses {
    public static let siftSummary = "Anthropic says it unintentionally sent chat, project, and artifact titles to Sift, and in limited cases mobile location data. Full conversations were not shared. Anthropic says it is fixing the issue for all users, and that Sift is deleting the relevant data."
    public static let siftDesktopRange = "Claude Desktop, all plans: June 2024 to December 2026."
    public static let siftNextStep = "Anthropic says it's stopping this and deleting the data. Restart Claude Desktop."
    public static let mobileNote = "If you use the Claude mobile app, Anthropic says it should be version 1.260709 or later. This app cannot see phones, so that note is informational."
    public static let openaiSummary = "OpenAI's Tibo Sottiaux said a bug introduced in June 2026 let Git diff analytics miss the usual checks. He said OpenAI disabled the feature and deployed a server-side change to discard these events. No fixed ChatGPT Desktop version has been published, and HOL notes there is nothing to download for the fix."
}
