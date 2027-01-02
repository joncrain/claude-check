import SwiftUI
import AppKit

@main
struct ClaudeCheckApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup(AppIdentity.displayName) {
            ContentView()
                .frame(minWidth: 460, minHeight: 480)
        }
        .defaultSize(width: 560, height: 780)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .saveItem) {
                Button("Export Report…") {
                    NotificationCenter.default.post(name: .exportClaudeCheckReport, object: nil)
                }
                .keyboardShortcut("e", modifiers: [.command])
            }
            CommandMenu("Scan") {
                Button("Scan This Mac") {
                    NotificationCenter.default.post(name: .scanClaudeCheck, object: nil)
                }
                .keyboardShortcut("r", modifiers: [.command])
                Button("Choose Data Folder…") {
                    NotificationCenter.default.post(name: .chooseClaudeCheckDataFolder, object: nil)
                }
                Button("Choose Claude.app…") {
                    NotificationCenter.default.post(name: .chooseClaudeCheckApp, object: nil)
                }
            }
            CommandGroup(replacing: .help) {
                Button("About the Research") {
                    NotificationCenter.default.post(name: .showClaudeCheckCredits, object: nil)
                }
            }
        }
    }
}

extension Notification.Name {
    static let exportClaudeCheckReport = Notification.Name("exportClaudeCheckReport")
    static let chooseClaudeCheckDataFolder = Notification.Name("chooseClaudeCheckDataFolder")
    static let chooseClaudeCheckApp = Notification.Name("chooseClaudeCheckApp")
    static let scanClaudeCheck = Notification.Name("scanClaudeCheck")
    static let showClaudeCheckCredits = Notification.Name("showClaudeCheckCredits")
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async {
            guard let window = NSApp.windows.first else { return }
            window.setContentSize(NSSize(width: 560, height: 780))
            window.titlebarAppearsTransparent = false
            window.titleVisibility = .visible
            window.styleMask.remove(.fullSizeContentView)
            window.center()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
