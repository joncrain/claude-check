import SwiftUI
import ClaudeCheckCore

struct ContentView: View {
    @StateObject private var model = ScanViewModel()
    @State private var scanPulse = false
    @State private var expandedRows: Set<String> = []
    @State private var showCredits = false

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
            ToolbarItem(placement: .automatic) {
                Button {
                    showCredits = true
                } label: {
                    Label("Credits", systemImage: "info.circle")
                }
                .help("About the research")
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
        .sheet(isPresented: $showCredits) {
            CreditsView()
        }
        .onAppear {
            model.applyLaunchArguments()
            if let row = launchValue("--expand") {
                expandedRows.insert(row)
            }
            if CommandLine.arguments.contains("--credits") {
                showCredits = true
            }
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
        .onReceive(NotificationCenter.default.publisher(for: .showClaudeCheckCredits)) { _ in
            showCredits = true
        }
    }

    private var hero: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: 68, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("Check whether Claude Desktop tracked this Mac")
                .font(.title.weight(.semibold))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 400)
            Button("Scan") {
                model.scan()
            }
            .keyboardShortcut(.defaultAction)
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            Text("Quit Claude first")
                .font(.body)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(28)
    }

    private var scanningState: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: 60, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.tint)
                .opacity(scanPulse ? 0.45 : 1)
                .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: scanPulse)
                .onAppear { scanPulse = true }
                .onDisappear { scanPulse = false }
            ProgressView()
                .controlSize(.regular)
            Text("Scanning this Mac…")
                .font(.title3)
            Text("Quit Claude first")
                .font(.body)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(28)
    }

    private func results(_ report: ScanReport) -> some View {
        let rows = glanceRows(report)
        let foundCount = rows.filter { $0.tone == .found }.count
        let unchecked = rows.contains { $0.tone == .unchecked }
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                verdict(report: report, foundCount: foundCount, unchecked: unchecked, rows: rows)
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        glanceRow(row)
                        if index < rows.count - 1 {
                            Divider().padding(.leading, 48)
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
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(20)
        }
    }

    private func verdict(report: ScanReport, foundCount: Int, unchecked: Bool, rows: [GlanceRow]) -> some View {
        let notInstalled = !report.install.found && !report.dataFolderFound && foundCount == 0 && !unchecked
        let symbol = foundCount > 0 ? "exclamationmark.triangle.fill" : (unchecked ? "questionmark.circle.fill" : "checkmark.shield.fill")
        let color: Color = foundCount > 0 ? .red : (unchecked ? .orange : .green)
        let title: String = {
            if foundCount > 0 { return "Found \(foundCount) of 5" }
            if unchecked { return "Some checks couldn't run" }
            if notInstalled { return "Claude Desktop isn't on this Mac, so there's nothing to worry about." }
            return "No Claude tracking found on this Mac"
        }()
        let subtitle: String = {
            if foundCount > 0 { return nextStep(rows) }
            if unchecked {
                return report.accessIssues.first?.message
                    ?? "Open System Settings → Privacy & Security → Full Disk Access, add this app, then scan again."
            }
            if notInstalled { return "The five checks below came back clean." }
            return "The five checks below came back clean."
        }()
        return VStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 48, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(color)
                .accessibilityHidden(true)
            Text(title)
                .font(.title.weight(.bold))
                .multilineTextAlignment(.center)
            Text(subtitle)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    private func nextStep(_ rows: [GlanceRow]) -> String {
        func found(_ id: String) -> Bool {
            rows.first { $0.id == id }?.tone == .found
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
        DisclosureGroup(isExpanded: expansion(for: row.id)) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(row.details.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                if !row.foundBy.isEmpty {
                    foundByLine(row.foundBy)
                }
                if row.id == "sift" && !row.titles.isEmpty {
                    Toggle("Reveal chat titles", isOn: $model.revealTitles)
                    if model.revealTitles {
                        ForEach(Array(row.titles.enumerated()), id: \.offset) { _, title in
                            Text(title)
                                .font(.body.monospaced())
                        }
                    }
                }
            }
            .padding(.top, 6)
            .padding(.bottom, 4)
        } label: {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: row.tone.symbol)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(row.tone.color)
                    .frame(width: 26)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.name)
                        .font(.title3.weight(.semibold))
                    Text(row.subtitle)
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Text(row.statusWord)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(row.tone.color)
                    .lineLimit(1)
            }
            .padding(.vertical, 10)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(row.name), \(row.statusWord)")
        }
        .padding(.horizontal, 12)
    }

    private func foundByLine(_ links: [SourceLink]) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("Found by")
                .font(.body.weight(.semibold))
            ForEach(Array(links.enumerated()), id: \.element.id) { index, link in
                if index > 0 {
                    Text("·")
                        .foregroundStyle(.secondary)
                }
                Link(link.title, destination: URL(string: link.url)!)
                    .font(.body)
            }
        }
    }

    private func expansion(for id: String) -> Binding<Bool> {
        Binding(
            get: { expandedRows.contains(id) },
            set: { isExpanded in
                if isExpanded {
                    expandedRows.insert(id)
                } else {
                    expandedRows.remove(id)
                }
            }
        )
    }

    private func glanceRows(_ report: ScanReport) -> [GlanceRow] {
        [
            GlanceRow(
                id: "version",
                name: "Installed version",
                subtitle: versionSubtitle(report),
                tone: versionFound(report) ? .found : .clear,
                statusWord: versionFound(report) ? "Update needed" : (report.install.found ? "Up to date" : "Not installed"),
                details: versionDetails(report)
            ),
            GlanceRow(
                id: "umber-finch",
                name: "Umber Finch",
                subtitle: "Hidden device scanner",
                tone: tone(report, id: "umber-finch"),
                statusWord: statusWord(report, id: "umber-finch"),
                details: checkDetails(report, id: "umber-finch"),
                foundBy: [Sources.liteLoader]
            ),
            GlanceRow(
                id: "glistening-summit",
                name: "Glistening Summit",
                subtitle: "Browser report code",
                tone: tone(report, id: "glistening-summit"),
                statusWord: statusWord(report, id: "glistening-summit"),
                details: checkDetails(report, id: "glistening-summit"),
                foundBy: [Sources.liteLoader]
            ),
            GlanceRow(
                id: "sift",
                name: "Sift",
                subtitle: "Third-party fingerprint tracker",
                tone: tone(report, id: "sift"),
                statusWord: statusWord(report, id: "sift"),
                details: checkDetails(report, id: "sift"),
                titles: report.checks.first { $0.id == "sift" }?.revealedTitles ?? [],
                foundBy: [Sources.liteLoader, Sources.bellamy]
            ),
            GlanceRow(
                id: "related",
                name: "Related markers",
                subtitle: "Other check code",
                tone: relatedFound(report) ? .found : .clear,
                statusWord: relatedFound(report) ? "Found" : "Not found",
                details: relatedDetails(report)
            )
        ]
    }

    private func versionSubtitle(_ report: ScanReport) -> String {
        if let version = report.install.version, !version.isEmpty {
            return version
        }
        return report.install.found ? "Version unknown" : "Not installed"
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

    private func tone(_ report: ScanReport, id: String) -> GlanceTone {
        guard let check = report.checks.first(where: { $0.id == id }) else { return .clear }
        if check.status.isFinding { return .found }
        if check.status == .inconclusive { return .unchecked }
        return .clear
    }

    private func statusWord(_ report: ScanReport, id: String) -> String {
        switch tone(report, id: id) {
        case .found: return "Found"
        case .unchecked: return "Couldn't check"
        case .clear: return "Not found"
        }
    }

    private func checkDetails(_ report: ScanReport, id: String) -> [String] {
        guard let check = report.checks.first(where: { $0.id == id }) else { return [] }
        var lines = [check.status.headline, check.summary, check.explanation]
        lines.append(contentsOf: check.details)
        return lines
    }

    private func relatedFound(_ report: ScanReport) -> Bool {
        report.checks.contains { check in
            (check.id == "related-flags" || check.id == "browser-report") && check.status.isFinding
        }
    }

    private func relatedDetails(_ report: ScanReport) -> [String] {
        let lines = report.checks
            .filter { $0.id == "related-flags" || $0.id == "browser-report" }
            .flatMap { checkDetails(report, id: $0.id) }
        return lines.isEmpty ? ["The bundled web archive was not available for related markers."] : lines
    }

    private func launchValue(_ flag: String) -> String? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }
}

private enum GlanceTone {
    case clear
    case found
    case unchecked

    var color: Color {
        switch self {
        case .clear: return .green
        case .found: return .red
        case .unchecked: return .orange
        }
    }

    var symbol: String {
        switch self {
        case .clear: return "checkmark.circle.fill"
        case .found: return "exclamationmark.triangle.fill"
        case .unchecked: return "questionmark.circle.fill"
        }
    }
}

private struct GlanceRow: Identifiable {
    var id: String
    var name: String
    var subtitle: String
    var tone: GlanceTone
    var statusWord: String
    var details: [String]
    var titles: [String] = []
    var foundBy: [SourceLink] = []
}

struct CreditsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("About the research")
                .font(.title.weight(.bold))
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("These GitHub reports documented the checks. The command-line tools below were used to cross-check coverage. Their code was not copied.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    creditGroup(
                        title: "Found by",
                        links: [
                            (Sources.liteLoader, "Umber Finch, Glistening Summit, and the 30 December 2026 Sift follow-up"),
                            (Sources.bellamy, "Claude Desktop Sift cache evidence")
                        ]
                    )
                    creditGroup(
                        title: "Cross-checked against",
                        links: [
                            (Sources.layoutXML, "Umber Finch stages, Glistening Summit storage keys, Sift cache counts"),
                            (Sources.antScan, "macOS cache locations, local storage keys, redaction rules"),
                            (Sources.inspector, "Umber Finch install markers, records, and logs")
                        ]
                    )
                }
            }
            HStack {
                Spacer()
                Button("Done") {
                    dismissCredits()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 480, height: 600)
    }

    private func dismissCredits() {
        dismiss()
    }

    private func creditGroup(title: String, links: [(SourceLink, String)]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.title3.weight(.semibold))
            ForEach(links, id: \.0.id) { link, note in
                VStack(alignment: .leading, spacing: 1) {
                    Link(link.title, destination: URL(string: link.url)!)
                        .font(.body.weight(.medium))
                    Text(note)
                        .font(.body)
                        .foregroundStyle(.secondary)
                    Text(link.url)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
        }
    }
}
