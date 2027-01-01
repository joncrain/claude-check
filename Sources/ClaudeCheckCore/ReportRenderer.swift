import Foundation

public enum ReportRenderer {
    public static func markdown(_ report: ScanReport, includeTitles: Bool) -> String {
        var lines: [String] = []
        lines.append("# Phone Home local check")
        lines.append("")
        lines.append("This report was produced offline. It does not include account IDs, cookie values, fingerprint hashes, or secret values.")
        if includeTitles {
            lines.append("Chat titles and snapshot secret file names were included because they were explicitly revealed.")
        } else {
            lines.append("Chat titles and snapshot secret file names were left out. Reveal them in the app if you want to see them.")
        }
        lines.append("")
        lines.append("Scanned: \(iso(report.scannedAt))")
        lines.append("")
        lines.append("## Claude Desktop")
        lines.append("")
        if report.install.found {
            lines.append("- App: \(report.install.path ?? "unknown")")
            lines.append("- Version: \(report.install.version ?? "unknown")")
        } else {
            lines.append("- App: not found")
        }
        lines.append("- Update advice: \(report.install.updateAdvice)")
        for note in report.install.notes {
            lines.append("- \(note)")
        }
        if report.claudeRunning {
            lines.append("- Claude Desktop was running during this scan. Quit it and scan again for a complete cache read.")
        }
        lines.append("- \(VendorResponses.mobileNote)")
        lines.append("")
        lines.append("## ChatGPT Desktop")
        lines.append("")
        if report.chatgptInstall.found {
            lines.append("- App: \(report.chatgptInstall.path ?? "unknown")")
            lines.append("- Version: \(report.chatgptInstall.version ?? "unknown")")
            lines.append("- Bundle id: \(report.chatgptInstall.bundleIdentifier ?? "unknown")")
        } else {
            lines.append("- App: not found")
        }
        for note in report.chatgptInstall.notes {
            lines.append("- \(note)")
        }
        if report.chatgptRunning {
            lines.append("- ChatGPT Desktop was running during this scan. Quit it and scan again.")
        }
        lines.append("")

        if !report.accessIssues.isEmpty {
            lines.append("## Access")
            lines.append("")
            for issue in report.accessIssues {
                lines.append("- \(issue.path): \(issue.message)")
            }
            lines.append("")
        }

        for check in report.checks {
            lines.append("## \(check.name)")
            lines.append("")
            lines.append("**\(check.displayHeadline).** \(check.summary)")
            lines.append("")
            lines.append(check.explanation)
            lines.append("")
            for detail in check.details {
                lines.append("- \(detail)")
            }
            if includeTitles && !check.revealedTitles.isEmpty {
                lines.append(check.id == "chatgpt-snapshots" ? "- Revealed snapshot files and secret types:" : "- Revealed page titles:")
                for title in check.revealedTitles {
                    lines.append("  - \(title)")
                }
            }
            if !check.sources.isEmpty {
                lines.append("- Sources:")
                for source in check.sources {
                    lines.append("  - [\(source.title)](\(source.url))")
                }
            }
            lines.append("")
        }

        if !report.coverageNotes.isEmpty {
            lines.append("## Coverage")
            lines.append("")
            for note in report.coverageNotes {
                lines.append("- \(note)")
            }
            lines.append("")
        }

        lines.append("Finding nothing is not proof that nothing ran. Logs rotate, records can be deleted, Claude clears its cache, and ChatGPT Desktop prunes diff snapshots after about seven days.")
        lines.append("")
        return lines.joined(separator: "\n")
    }

    public static func plainText(_ report: ScanReport, includeTitles: Bool) -> String {
        markdown(report, includeTitles: includeTitles)
            .replacingOccurrences(of: "# ", with: "")
            .replacingOccurrences(of: "## ", with: "")
            .replacingOccurrences(of: "**", with: "")
    }

    private static func iso(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }
}
