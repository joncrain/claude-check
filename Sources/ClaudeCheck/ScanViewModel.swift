import Foundation
import AppKit
import ClaudeCheckCore

@MainActor
final class ScanViewModel: ObservableObject {
    @Published var report: ScanReport?
    @Published var isScanning = false
    @Published var revealTitles = false
    @Published var exportMessage: String?
    @Published var customDataDirectory: URL?
    @Published var customApp: URL?
    @Published var customLogsDirectory: URL?

    var claudeRunning: Bool {
        NSWorkspace.shared.runningApplications.contains { app in
            app.bundleIdentifier == "com.anthropic.claudefordesktop"
                || app.localizedName == "Claude"
        }
    }

    func applyLaunchArguments(_ arguments: [String] = CommandLine.arguments) {
        var index = 1
        while index < arguments.count {
            let arg = arguments[index]
            if arg == "--data-dir", index + 1 < arguments.count {
                customDataDirectory = URL(fileURLWithPath: arguments[index + 1])
                index += 2
            } else if arg == "--app", index + 1 < arguments.count {
                customApp = URL(fileURLWithPath: arguments[index + 1])
                index += 2
            } else if arg == "--log-dir", index + 1 < arguments.count {
                customLogsDirectory = URL(fileURLWithPath: arguments[index + 1])
                index += 2
            } else {
                index += 1
            }
        }
    }

    func scan() {
        isScanning = true
        exportMessage = nil
        let running = claudeRunning
        var paths = ScanPaths.systemDefault()
        if let customDataDirectory {
            paths.dataDirectory = customDataDirectory
        }
        if let customLogsDirectory {
            paths.logsDirectory = customLogsDirectory
        }
        if let customApp {
            paths.applicationCandidates = [customApp]
        }
        let snapshot = paths
        Task.detached(priority: .userInitiated) {
            let result = ScanEngine.scan(paths: snapshot, claudeRunning: running)
            await MainActor.run {
                self.report = result
                self.isScanning = false
            }
        }
    }

    func chooseDataFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "Choose Claude Desktop's data folder, usually ~/Library/Application Support/Claude."
        panel.prompt = "Use Folder"
        if panel.runModal() == .OK, let url = panel.url {
            customDataDirectory = url
        }
    }

    func chooseApp() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = []
        panel.message = "Choose Claude.app if it is not in Applications."
        panel.prompt = "Use App"
        if panel.runModal() == .OK, let url = panel.url {
            customApp = url
        }
    }

    func exportReport() {
        guard let report else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = []
        panel.nameFieldStringValue = "\(AppIdentity.bundleName)-report.md"
        panel.canCreateDirectories = true
        panel.title = "Export report"
        if panel.runModal() == .OK, let url = panel.url {
            let text = ReportRenderer.markdown(report, includeTitles: revealTitles)
            do {
                try text.write(to: url, atomically: true, encoding: .utf8)
                exportMessage = "Saved a local report to \(url.lastPathComponent)."
            } catch {
                exportMessage = "The report could not be saved."
            }
        }
    }
}
