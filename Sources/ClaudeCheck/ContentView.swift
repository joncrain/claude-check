import SwiftUI
import ClaudeCheckCore

struct ContentView: View {
    @StateObject private var model = ScanViewModel()

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    warningCard
                    if let report = model.report {
                        installCard(report)
                        if !report.accessIssues.isEmpty {
                            accessCard(report)
                        }
                        ForEach(report.checks) { check in
                            checkCard(check)
                        }
                        coverageCard(report)
                    } else {
                        introCard
                    }
                }
                .padding(20)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            model.applyLaunchArguments()
            if CommandLine.arguments.contains("--autoscan") {
                model.scan()
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Claude Check")
                    .font(.title2.weight(.semibold))
                Text("See whether this Mac still has the December 2026 Claude Desktop tracking traces.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if model.report != nil {
                Button("Export Report") { model.exportReport() }
                    .disabled(model.isScanning)
            }
            Button(model.isScanning ? "Checking…" : "Check this Mac") {
                model.scan()
            }
            .keyboardShortcut(.defaultAction)
            .disabled(model.isScanning)
            .buttonStyle(.borderedProminent)
        }
        .padding(20)
    }

    private var warningCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Quit Claude before scanning", systemImage: "exclamationmark.triangle")
                .font(.headline)
            Text("Claude can lock its cache and storage while it is open. This app only reads files. It never deletes, changes, or uploads anything, and it works offline.")
                .foregroundStyle(.secondary)
            if model.claudeRunning {
                Text("Claude Desktop is open right now.")
                    .foregroundStyle(.orange)
            }
            HStack {
                Button("Choose data folder…") { model.chooseDataFolder() }
                Button("Choose Claude.app…") { model.chooseApp() }
            }
            .buttonStyle(.link)
            if let folder = model.customDataDirectory {
                Text("Using data folder: \(folder.path)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var introCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("One click checks three named components")
                .font(.headline)
            Text("Umber Finch was the encrypted device check. Glistening Summit was a browser-side report in Claude's web code. Sift is the fraud-vendor fingerprint script that can leave chat titles in the local cache.")
                .foregroundStyle(.secondary)
            Text("Account IDs, cookie values, and fingerprint hashes stay hidden. Chat titles appear only after you reveal them.")
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func installCard(_ report: ScanReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Installed app")
                .font(.headline)
            if report.install.found {
                Text(report.install.path ?? "")
                Text("Version \(report.install.version ?? "unknown")")
                    .font(.title3.weight(.medium))
            } else {
                Text("Claude.app was not found in /Applications or ~/Applications.")
            }
            Text(report.install.updateAdvice)
                .foregroundStyle(.secondary)
            ForEach(report.install.notes, id: \.self) { note in
                Text(note)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if let export = model.exportMessage {
                Text(export)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func accessCard(_ report: ScanReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Access")
                .font(.headline)
            ForEach(report.accessIssues) { issue in
                Text("\(issue.path): \(issue.message)")
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func checkCard(_ check: CheckResult) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(check.name)
                    .font(.headline)
                Spacer()
                Text(check.status.headline)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(color(for: check.status))
            }
            Text(check.summary)
            Text(check.explanation)
                .font(.callout)
                .foregroundStyle(.secondary)
            ForEach(check.details, id: \.self) { detail in
                Text("• \(detail)")
                    .font(.callout)
            }
            if check.id == "sift" && !check.revealedTitles.isEmpty {
                Toggle("Reveal page titles stored in Sift beacons", isOn: $model.revealTitles)
                    .accessibilityLabel("Reveal page titles stored in Sift beacons")
                if model.revealTitles {
                    ForEach(check.revealedTitles, id: \.self) { title in
                        Text(title)
                            .font(.callout.monospaced())
                    }
                    Text("These titles stay on this Mac unless you export a report with titles included.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            HStack {
                ForEach(check.sources) { source in
                    if let url = URL(string: source.url) {
                        Link(source.title, destination: url)
                            .font(.caption)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func coverageCard(_ report: ScanReport) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("What was inspected")
                .font(.headline)
            ForEach(report.coverageNotes, id: \.self) { note in
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text("Finding nothing is not proof that nothing ran. Logs rotate and Claude clears its cache.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func color(for status: FindingStatus) -> Color {
        switch status {
        case .notFound:
            return .secondary
        case .codePresent, .started:
            return .orange
        case .activated, .ran:
            return .red
        case .inconclusive:
            return .orange
        }
    }
}
