import SwiftUI
import ClaudeCheckCore

struct ContentView: View {
    @StateObject private var model = ScanViewModel()
    @State private var scanPulse = false

    var body: some View {
        Group {
            if model.isScanning {
                scanningState
            } else if let report = model.report {
                results(report)
            } else {
                hero
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button {
                    model.scan()
                } label: {
                    Label("Scan", systemImage: "arrow.clockwise")
                }
                .disabled(model.isScanning || model.report == nil)
                .help("Scan again")
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    model.exportReport()
                } label: {
                    Label("Export", systemImage: "square.and.arrow.up")
                }
                .disabled(model.report == nil || model.isScanning)
                .help("Export a Markdown report")
            }
        }
        .onAppear {
            model.applyLaunchArguments()
            if CommandLine.arguments.contains("--autoscan") {
                model.scan()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .scanClaudeCheck)) { _ in
            model.scan()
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

    private var hero: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: 64, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("Check whether Claude Desktop tracked this Mac")
                .font(.title2.weight(.semibold))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
            Button("Scan") {
                model.scan()
            }
            .keyboardShortcut(.defaultAction)
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            Text("Quit Claude first")
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(28)
    }

    private var scanningState: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: 56, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.tint)
                .opacity(scanPulse ? 0.45 : 1)
                .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: scanPulse)
                .onAppear { scanPulse = true }
                .onDisappear { scanPulse = false }
            ProgressView()
                .controlSize(.regular)
            Text("Scanning this Mac…")
                .font(.headline)
            Text("Quit Claude first")
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(28)
    }

    private func results(_ report: ScanReport) -> some View {
        let rows = glanceRows(report)
        let foundCount = rows.filter(\.found).count
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                verdict(foundCount: foundCount, rows: rows)
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        glanceRow(row)
                        if index < rows.count - 1 {
                            Divider().padding(.leading, 44)
                        }
                    }
                }
                .background(Color(nsColor: .controlBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
                if let export = model.exportMessage {
                    Text(export)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(20)
        }
    }

    private func verdict(foundCount: Int, rows: [GlanceRow]) -> some View {
        let clear = foundCount == 0
        return VStack(spacing: 8) {
            Image(systemName: clear ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 42, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(clear ? Color.green : Color.red)
                .accessibilityHidden(true)
            Text(clear ? "No Claude tracking found on this Mac" : "Found \(foundCount) of 5")
                .font(.title2.weight(.bold))
                .multilineTextAlignment(.center)
            Text(clear ? "The five checks below came back clean." : nextStep(rows))
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    private func nextStep(_ rows: [GlanceRow]) -> String {
        func found(_ id: String) -> Bool {
            rows.first { $0.id == id }?.found == true
        }
        var lines: [String] = []
        if found("version") || found("umber-finch") || found("glistening-summit") {
            lines.append("Update Claude to remove the hidden checks.")
        }
        if found("sift") {
            lines.append("Sift is still in current versions; updating won't remove it.")
        }
        if lines.isEmpty {
            return "Open a row to see what was found."
        }
        return lines.joined(separator: " ")
    }

    private func glanceRow(_ row: GlanceRow) -> some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(row.details.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                if row.id == "sift" && !row.titles.isEmpty {
                    Toggle("Reveal chat titles", isOn: $model.revealTitles)
                    if model.revealTitles {
                        ForEach(Array(row.titles.enumerated()), id: \.offset) { _, title in
                            Text(title)
                                .font(.caption.monospaced())
                        }
                    }
                }
            }
            .padding(.top, 6)
            .padding(.bottom, 4)
        } label: {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: row.found ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(row.found ? Color.red : Color.green)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.name)
                        .font(.body.weight(.medium))
                    Text(row.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Text(row.statusWord)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(row.found ? Color.red : Color.green)
            }
            .padding(.vertical, 8)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(row.name), \(row.statusWord)")
        }
        .padding(.horizontal, 12)
    }

    private func glanceRows(_ report: ScanReport) -> [GlanceRow] {
        [
            GlanceRow(
                id: "version",
                name: "Installed version",
                subtitle: versionSubtitle(report),
                found: versionFound(report),
                statusWord: versionFound(report) ? "Update needed" : (report.install.found ? "Up to date" : "Not found"),
                details: versionDetails(report)
            ),
            GlanceRow(
                id: "umber-finch",
                name: "Umber Finch",
                subtitle: "Hidden device scanner",
                found: isFound(report, id: "umber-finch"),
                statusWord: isFound(report, id: "umber-finch") ? "Found" : "Not found",
                details: checkDetails(report, id: "umber-finch")
            ),
            GlanceRow(
                id: "glistening-summit",
                name: "Glistening Summit",
                subtitle: "Browser report code",
                found: isFound(report, id: "glistening-summit"),
                statusWord: isFound(report, id: "glistening-summit") ? "Found" : "Not found",
                details: checkDetails(report, id: "glistening-summit")
            ),
            GlanceRow(
                id: "sift",
                name: "Sift",
                subtitle: "Third-party fingerprint tracker",
                found: isFound(report, id: "sift"),
                statusWord: isFound(report, id: "sift") ? "Found" : "Not found",
                details: checkDetails(report, id: "sift"),
                titles: report.checks.first { $0.id == "sift" }?.revealedTitles ?? []
            ),
            GlanceRow(
                id: "related",
                name: "Related markers",
                subtitle: "Other check code",
                found: relatedFound(report),
                statusWord: relatedFound(report) ? "Found" : "Not found",
                details: relatedDetails(report)
            )
        ]
    }

    private func versionSubtitle(_ report: ScanReport) -> String {
        if let version = report.install.version, !version.isEmpty {
            return version
        }
        return report.install.found ? "Version unknown" : "Claude.app not installed"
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

private struct GlanceRow: Identifiable {
    var id: String
    var name: String
    var subtitle: String
    var found: Bool
    var statusWord: String
    var details: [String]
    var titles: [String] = []
}
