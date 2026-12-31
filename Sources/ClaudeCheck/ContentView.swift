import SwiftUI
import ClaudeCheckCore

struct ContentView: View {
    @StateObject private var model = ScanViewModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if let report = model.report {
                results(report)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            model.applyLaunchArguments()
            if CommandLine.arguments.contains("--autoscan") {
                model.scan()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .exportClaudeCheckReport)) { _ in
            model.exportReport()
        }
        .onReceive(NotificationCenter.default.publisher(for: .chooseClaudeCheckDataFolder)) { _ in
            model.chooseDataFolder()
        }
        .onReceive(NotificationCenter.default.publisher(for: .chooseClaudeCheckApp)) { _ in
            model.chooseApp()
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("Quit Claude, then scan this Mac.")
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 8)
            if model.report != nil {
                Button("Export") { model.exportReport() }
                    .disabled(model.isScanning)
                    .controlSize(.small)
            }
            Button(model.isScanning ? "Scanning…" : "Scan") {
                model.scan()
            }
            .keyboardShortcut(.defaultAction)
            .disabled(model.isScanning)
            .buttonStyle(.borderedProminent)
        }
    }

    private func results(_ report: ScanReport) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            glanceRow(
                name: "Installed version",
                found: versionFound(report),
                details: versionDetails(report)
            )
            glanceRow(
                name: "Umber Finch",
                found: isFound(report, id: "umber-finch"),
                details: checkDetails(report, id: "umber-finch")
            )
            glanceRow(
                name: "Glistening Summit",
                found: isFound(report, id: "glistening-summit"),
                details: checkDetails(report, id: "glistening-summit")
            )
            glanceRow(
                name: "Sift",
                found: isFound(report, id: "sift"),
                details: checkDetails(report, id: "sift"),
                titles: report.checks.first { $0.id == "sift" }?.revealedTitles ?? []
            )
            glanceRow(
                name: "Related markers",
                found: relatedFound(report),
                details: relatedDetails(report)
            )
            if let export = model.exportMessage {
                Text(export)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func glanceRow(name: String, found: Bool, details: [String], titles: [String] = []) -> some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(details.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                if name == "Sift" && !titles.isEmpty {
                    Toggle("Reveal chat titles", isOn: $model.revealTitles)
                    if model.revealTitles {
                        ForEach(Array(titles.enumerated()), id: \.offset) { _, title in
                            Text(title)
                                .font(.caption.monospaced())
                        }
                    }
                }
            }
            .padding(.top, 4)
        } label: {
            HStack(spacing: 10) {
                Circle()
                    .fill(found ? Color.red : Color.green)
                    .frame(width: 18, height: 18)
                    .accessibilityLabel(found ? "Something found" : "Nothing found")
                Text(name)
                Spacer()
            }
        }
    }

    private func versionFound(_ report: ScanReport) -> Bool {
        report.install.umberFinchAffected || report.install.glisteningSummitLikelyBundled
    }

    private func versionDetails(_ report: ScanReport) -> [String] {
        var lines: [String] = []
        if report.install.found {
            lines.append(report.install.path ?? "Claude.app")
            lines.append("Version \(report.install.version ?? "unknown")")
        } else {
            lines.append("Claude.app was not found.")
        }
        lines.append(report.install.updateAdvice)
        lines.append(contentsOf: report.install.notes)
        if report.claudeRunning {
            lines.append("Claude Desktop is open. Quit it and scan again.")
        }
        for issue in report.accessIssues {
            lines.append("\(issue.path): \(issue.message)")
        }
        return lines
    }

    private func isFound(_ report: ScanReport, id: String) -> Bool {
        guard let check = report.checks.first(where: { $0.id == id }) else { return false }
        return check.status != .notFound
    }

    private func checkDetails(_ report: ScanReport, id: String) -> [String] {
        guard let check = report.checks.first(where: { $0.id == id }) else { return [] }
        var lines = [check.status.headline, check.summary, check.explanation]
        lines.append(contentsOf: check.details)
        lines.append(contentsOf: check.sources.map { "\($0.title): \($0.url)" })
        return lines
    }

    private func relatedFound(_ report: ScanReport) -> Bool {
        report.checks.contains { check in
            (check.id == "related-flags" || check.id == "browser-report") && check.status != .notFound
        }
    }

    private func relatedDetails(_ report: ScanReport) -> [String] {
        let lines = report.checks
            .filter { $0.id == "related-flags" || $0.id == "browser-report" }
            .flatMap { checkDetails(report, id: $0.id) }
        return lines.isEmpty ? ["The bundled web archive was not available for related markers."] : lines
    }
}
