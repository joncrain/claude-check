import SwiftUI
import ClaudeCheckCore

struct ContentView: View {
    @StateObject private var model = ScanViewModel()
    @State private var scanPulse = false
    @State private var expandedRows: Set<String> = []
    @State private var expandedSections: Set<String> = []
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
        .toolbarBackground(Color(nsColor: .windowBackgroundColor), for: .windowToolbar)
        .toolbarBackground(.visible, for: .windowToolbar)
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
            if CommandLine.arguments.contains("--reveal-titles") {
                model.revealTitles = true
            }
            if CommandLine.arguments.contains("--reveal-secrets") {
                model.revealSecrets = true
            }
            if CommandLine.arguments.contains("--credits") {
                showCredits = true
            }
            if CommandLine.arguments.contains("--autoscan") {
                model.scan()
            }
        }
        .onChange(of: model.report) { report in
            guard let report else { return }
            for section in sections(report) where !section.allClear {
                expandedSections.insert(section.id)
            }
            if let row = launchValue("--expand") {
                expandedRows.insert(row)
                if row.hasPrefix("chatgpt") {
                    expandedSections.insert("chatgpt")
                } else {
                    expandedSections.insert("claude")
                }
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
            Text("See whether your AI desktop apps left traces on this Mac.")
                .font(.title.weight(.semibold))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            Button("Scan") {
                model.scan()
            }
            .keyboardShortcut(.defaultAction)
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            Text("Quit Claude and ChatGPT first")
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
            Text("Quit Claude and ChatGPT first")
                .font(.body)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(28)
    }

    private func results(_ report: ScanReport) -> some View {
        let groups = sections(report)
        let rows = groups.flatMap(\.rows)
        let foundCount = rows.filter { $0.tone == .found }.count
        let unchecked = rows.contains { $0.tone == .unchecked }
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                verdict(report: report, foundCount: foundCount, unchecked: unchecked, rows: rows)
                ForEach(groups) { section in
                    sectionView(section)
                }
                mobileNote
                if let export = model.exportMessage {
                    Text(export)
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(20)
        }
        .scrollContentBackground(.hidden)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func verdict(report: ScanReport, foundCount: Int, unchecked: Bool, rows: [GlanceRow]) -> some View {
        let neitherInstalled = !report.install.found && !report.dataFolderFound && !report.chatgptInstall.found
        let symbol = foundCount > 0 ? "exclamationmark.triangle.fill" : (unchecked ? "questionmark.circle.fill" : "checkmark.shield.fill")
        let color: Color = foundCount > 0 ? Color(nsColor: .systemRed) : (unchecked ? Color(nsColor: .systemOrange) : Color(nsColor: .systemGreen))
        let title: String = {
            if foundCount > 0 { return "Found \(foundCount) of \(rows.count)" }
            if unchecked { return "Some checks couldn't run" }
            if neitherInstalled { return "Neither desktop app is on this Mac, so there's nothing to worry about." }
            return "No traces found on this Mac"
        }()
        let subtitle: String = {
            if foundCount > 0 { return nextStep(rows) }
            if unchecked {
                return report.accessIssues.first?.message
                    ?? "Open System Settings → Privacy & Security → Full Disk Access, add this app, then scan again."
            }
            return "The checks below came back clean."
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
                .frame(maxWidth: 460)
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
            lines.append(VendorResponses.siftNextStep)
        }
        if found("chatgpt-snapshots") {
            lines.append("Rotate any keys listed in the snapshot details. You can delete the snapshots yourself.")
        } else if found("chatgpt-version") {
            lines.append("OpenAI says it disabled the ChatGPT Desktop upload and its servers discard these events. No fixed client version has been published.")
        }
        if lines.isEmpty {
            return "Open a row to see what was found."
        }
        return lines.joined(separator: " ")
    }

    private var mobileNote: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "info.circle")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 26)
                .accessibilityHidden(true)
            Text(VendorResponses.mobileNote)
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }

    private func sectionView(_ section: GlanceSection) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if section.allClear {
                DisclosureGroup(isExpanded: sectionExpansion(for: section.id)) {
                    rowList(section.rows)
                } label: {
                    sectionSummary(section)
                }
            } else {
                Text(section.title)
                    .font(.title3.weight(.semibold))
                rowList(section.rows)
            }
        }
    }

    private func sectionSummary(_ section: GlanceSection) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Color(nsColor: .systemGreen))
                .frame(width: 26)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(section.title)
                    .font(.title3.weight(.semibold))
                Text(section.summary)
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text("Not found")
                .font(.body.weight(.semibold))
                .foregroundStyle(Color(nsColor: .systemGreen))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(section.title), \(section.summary)")
    }

    private func rowList(_ rows: [GlanceRow]) -> some View {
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
                .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
        )
    }

    private func glanceRow(_ row: GlanceRow) -> some View {
        DisclosureGroup(isExpanded: expansion(for: row.id)) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(row.details.enumerated()), id: \.offset) { _, line in
                    if line == "Anthropic's response" {
                        Text(line)
                            .font(.body.weight(.semibold))
                    } else if let url = URL(string: line), line.hasPrefix("https://") {
                        Link(line, destination: url)
                            .font(.body)
                    } else {
                        Text(line)
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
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
                if row.id == "chatgpt-snapshots" && !row.titles.isEmpty {
                    Toggle("Reveal snapshot files", isOn: $model.revealSecrets)
                    if model.revealSecrets {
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

    private func sectionExpansion(for id: String) -> Binding<Bool> {
        Binding(
            get: { expandedSections.contains(id) },
            set: { isExpanded in
                if isExpanded {
                    expandedSections.insert(id)
                } else {
                    expandedSections.remove(id)
                }
            }
        )
    }

    private func sections(_ report: ScanReport) -> [GlanceSection] {
        let claude = claudeRows(report)
        let chatgpt = chatgptRows(report)
        return [
            GlanceSection(id: "claude", title: "Claude Desktop", rows: claude, summary: sectionSummaryText(claude, app: "Claude Desktop", installed: report.install.found || report.dataFolderFound)),
            GlanceSection(id: "chatgpt", title: "ChatGPT Desktop", rows: chatgpt, summary: sectionSummaryText(chatgpt, app: "ChatGPT Desktop", installed: report.chatgptInstall.found))
        ]
    }

    private func sectionSummaryText(_ rows: [GlanceRow], app: String, installed: Bool) -> String {
        if rows.contains(where: { $0.tone == .unchecked }) { return "Some checks couldn't run" }
        if rows.contains(where: { $0.tone == .found }) { return "Something was found" }
        return installed ? "Nothing found" : "Not installed"
    }

    private func claudeRows(_ report: ScanReport) -> [GlanceRow] {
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

    private func chatgptRows(_ report: ScanReport) -> [GlanceRow] {
        [
            GlanceRow(
                id: "chatgpt-version",
                name: "Installed app",
                subtitle: chatgptVersionSubtitle(report),
                tone: tone(report, id: "chatgpt-version"),
                statusWord: chatgptVersionWord(report),
                details: checkDetails(report, id: "chatgpt-version"),
                foundBy: [Sources.mooth]
            ),
            GlanceRow(
                id: "chatgpt-snapshots",
                name: "Diff snapshots",
                subtitle: "Saved workspace copies",
                tone: tone(report, id: "chatgpt-snapshots"),
                statusWord: statusWord(report, id: "chatgpt-snapshots"),
                details: checkDetails(report, id: "chatgpt-snapshots"),
                titles: report.checks.first { $0.id == "chatgpt-snapshots" }?.revealedTitles ?? [],
                foundBy: [Sources.mooth]
            ),
            GlanceRow(
                id: "chatgpt-settings",
                name: "Settings",
                subtitle: "Analytics and review mode",
                tone: tone(report, id: "chatgpt-settings"),
                statusWord: tone(report, id: "chatgpt-settings") == .unchecked ? "Couldn't check" : "Noted",
                details: checkDetails(report, id: "chatgpt-settings"),
                foundBy: [Sources.mooth]
            )
        ]
    }

    private func versionSubtitle(_ report: ScanReport) -> String {
        if let version = report.install.version, !version.isEmpty {
            return version
        }
        return report.install.found ? "Version unknown" : "Not installed"
    }

    private func chatgptVersionSubtitle(_ report: ScanReport) -> String {
        if let version = report.chatgptInstall.version, !version.isEmpty {
            if let bundle = report.chatgptInstall.bundleIdentifier, !bundle.isEmpty {
                return "\(version) · \(bundle)"
            }
            return version
        }
        return report.chatgptInstall.found ? "Version unknown" : "Not installed"
    }

    private func chatgptVersionWord(_ report: ScanReport) -> String {
        switch tone(report, id: "chatgpt-version") {
        case .found: return "Affected build"
        case .unchecked: return "Couldn't check"
        case .clear: return report.chatgptInstall.found ? "Not affected" : "Not installed"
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
        if versionFound(report) {
            lines.append("Update Claude to remove the hidden checks.")
        } else if report.install.found {
            lines.append("This version is outside the documented Umber Finch range.")
        }
        if report.claudeRunning {
            lines.append("Claude Desktop is open. Quit it and scan again.")
        }
        for issue in report.accessIssues where !issue.path.contains(".codex") {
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
        var lines = [check.explanation]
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
        case .clear: return Color(nsColor: .systemGreen)
        case .found: return Color(nsColor: .systemRed)
        case .unchecked: return Color(nsColor: .systemOrange)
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

private struct GlanceSection: Identifiable {
    var id: String
    var title: String
    var rows: [GlanceRow]
    var summary: String

    var allClear: Bool {
        rows.allSatisfy { $0.tone == .clear }
    }
}

struct CreditsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("About the research")
                .font(.title.weight(.bold))
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("These reports documented the checks. The command-line tools below were used to cross-check Claude coverage. Their code was not copied.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    creditGroup(
                        title: "Found by",
                        links: [
                            (Sources.liteLoader, "Umber Finch, Glistening Summit, and the 30 December 2026 Sift follow-up"),
                            (Sources.bellamy, "Claude Desktop Sift cache evidence"),
                            (Sources.mooth, "ChatGPT Desktop codex_turn_diff_event upload")
                        ]
                    )
                    creditGroup(
                        title: "Vendor responses",
                        links: [
                            (Sources.anthropicSift, VendorResponses.siftSummary),
                            (Sources.decoder, VendorResponses.openaiSummary)
                        ]
                    )
                    creditGroup(
                        title: "Cross-checked against",
                        links: [
                            (Sources.layoutXML, "Umber Finch stages, Glistening Summit storage keys, Sift cache counts"),
                            (Sources.antScan, "macOS cache locations, local storage keys, redaction rules"),
                            (Sources.inspector, "Umber Finch install markers, records, and logs"),
                            (Sources.authon, "ChatGPT Desktop version start and local snapshot checks"),
                            (Sources.hol, "ChatGPT Desktop cleanup notes and the missing client fix")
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
        .frame(width: 520, height: 680)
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
