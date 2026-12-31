import SwiftUI
import AppKit

@main
struct ClaudeCheckApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup(AppIdentity.displayName) {
            ContentView()
                .frame(minWidth: 340, minHeight: 240)
        }
        .defaultSize(width: 380, height: 280)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .saveItem) {
                Button("Export Report…") {
                    NotificationCenter.default.post(name: .exportClaudeCheckReport, object: nil)
                }
                .keyboardShortcut("e", modifiers: [.command])
            }
            CommandMenu("Scan") {
                Button("Choose Data Folder…") {
                    NotificationCenter.default.post(name: .chooseClaudeCheckDataFolder, object: nil)
                }
                Button("Choose Claude.app…") {
                    NotificationCenter.default.post(name: .chooseClaudeCheckApp, object: nil)
                }
            }
        }
    }
}

extension Notification.Name {
    static let exportClaudeCheckReport = Notification.Name("exportClaudeCheckReport")
    static let chooseClaudeCheckDataFolder = Notification.Name("chooseClaudeCheckDataFolder")
    static let chooseClaudeCheckApp = Notification.Name("chooseClaudeCheckApp")
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async {
            guard let window = NSApp.windows.first else { return }
            window.setContentSize(NSSize(width: 380, height: 280))
            window.center()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
