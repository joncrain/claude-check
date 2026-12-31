# Claude Check

A read-only macOS app and matching `check.sh` script that look for the Claude Desktop tracking and fingerprinting traces reported in December 2026.

![Claude Check before a scan](docs/images/hero.png)

The screenshots below use fixture data only. They do not contain a real chat title, account ID, session ID, or cookie.

| All clear | Findings |
| --- | --- |
| ![All-clear result from fixture data](docs/images/all-clear.png) | ![Findings result from fixture data](docs/images/findings.png) |

| Expanded row | Dark mode |
| --- | --- |
| ![Expanded Sift row with Found by links](docs/images/found-by.png) | ![Findings result in dark mode](docs/images/findings-dark.png) |

The app is a double-click checker for people who do not want to run a command-line tool. It never deletes, modifies, or uploads Claude files, and it works offline.

**Quit Claude Desktop before scanning.** The cache and local storage can be locked or mid-write while the app is open.

Before a scan, the app shows a Scan button and a reminder to quit Claude first. After a scan, a verdict header says whether anything was found. Each check is one row with a symbol, a short description, and the words **Not found**, **Not installed**, **Found**, **Up to date**, **Update needed**, or **Couldn't check**. Red means found. Orange means the check could not run. Open a row for the explanation, evidence, and a **Found by** line with links to the researchers' GitHub reports. Chat titles stay hidden until you reveal them. Export is in the toolbar and the File menu. Credits, also under Help → About the Research, lists the discovery repos and the command-line checkers this app cross-checked against.

The display name and bundle name live in `Config/AppIdentity.sh`. The current name is Claude Check. The build script writes those values into the app and into `Sources/ClaudeCheck/AppIdentity.swift`.

## What it checks

### Installed app and version

Looks for `Claude.app` in `/Applications` and `~/Applications`, reads `CFBundleShortVersionString` from `Info.plist`, and says whether that version is in a documented Umber Finch range.

Umber Finch ranges, from Anthropic, LiteLoaderCC, LayoutXML, and claude-inspector:

- Affected: `19.28495.x`, `19.39161.0`–`19.39161.7`, `19.56994.x`, `20.3155.0`–`20.3155.1`
- Removed: `20.3155.2` (stable), `19.39161.8` (staggered), `20.9373.0+` (latest)
- `20.5529.0` was reported on Windows; the checker treats that exact version as affected until a Mac package is shown clean

A higher version number is not enough by itself. The file checks still run.

### Umber Finch

Encrypted device-check module. Sources: [LiteLoaderCC](https://github.com/LiteLoaderCC/claude-risk-control-report), [Anthropic](https://support.claude.com/en/articles/19289096-removing-a-fraud-prevention-test-from-claude), [LayoutXML](https://github.com/LayoutXML/Umber-Finch-check), [claude-inspector](https://github.com/msuiche/claude-inspector).

Looks for:

- loose `Contents/Resources/umber-finch.bin`
- packed `resources/umber-finch.bin` in `app.asar`, plus wrapper markers `umber-finch`, `umberFinch`, `umberFinchAsk`
- `~/Library/Application Support/Claude/umber-finch.json` — the app asked the server for permission (**started**)
- `umber-finch-2.json` — macOS Apple attestation after the server sent the unlock key (**activated**)
- `[umber-finch] worker forked` in `~/Library/Logs/Claude` (**activated**)
- `umber-finch-3.json` — the server accepted a report (**ran**)

Anthropic says a file named Umber Finch does not by itself mean data was collected. Record contents can hold keys, so only names and timestamps are shown.

### Glistening Summit

Browser-side report in Claude's bundled web code. Sources: LiteLoaderCC follow-up of 30 December 2026, LayoutXML, [ant-scan](https://github.com/curtis-arch/ant-scan).

Looks for:

- `cai_glistening_summit` and `SendBrowserReport` in `ion-dist.asar` (or `app.asar.unpacked/ion-dist.asar`)
- Local Storage keys `cai_glistening_summit.next` and `.last`
- cached web bundles that still contain `cai_glistening_summit`, because Claude can load newer web code than the installed app ships

LiteLoaderCC found the code in `20.3155.2`, switched off in the shipped copy, and gone from `20.10192.0`, `20.10192.1`, and `20.10767.0`. Other flags with `glistening` or `summit` in the name are unrelated.

### Sift

Third-party fraud script. Sources: LiteLoaderCC, [David Bellamy](https://github.com/DavidBellamy/claude-sift-beacon-evidence), LayoutXML, ant-scan.

Looks for:

- `siftBeaconKey`, `siftCdnHost`, `sift_browser_script_kill_switch`, and `s-cdn.anthropic.com` in `ion-dist.asar`
- Chromium cache entries under `Cache/Cache_Data`, `Cache.noindex/Cache_Data`, and `Partitions/*/Cache`
- image beacons matching `s-cdn.anthropic.com/images/`
- cached script URLs `s-cdn.anthropic.com/s.js` and `/js/s-*.js`
- the `__ssid` cookie, reported only as present or absent
- beacon dates, counts, and whether a beacon carried an account-ID field or a chat address

Chat titles from the `t=` parameter stay hidden until you reveal them in the app or pass `--reveal-titles` to `check.sh`. Account IDs, cookie values, and fingerprint hashes are never displayed.

### Related named components

- `console_mellow_thicket` and `verification_portal_dapper_pebble`, sibling flags reported next to Glistening Summit
- `browser_report` / `js.hcaptcha.com`, which claude-inspector reports separately from the Umber Finch verdict

Android, iOS, Claude Code, and ordinary telemetry such as Sentry or Datadog are out of scope.

## Privacy

By default the app and script follow the same stance as LayoutXML, ant-scan, and claude-inspector:

- no raw account IDs
- no cookie values
- no fingerprint hashes
- chat titles only after an explicit reveal

Exported reports omit titles unless you revealed them first.

If macOS blocks `~/Library/Application Support/Claude`, the app explains how to grant Full Disk Access and lets you choose the folder yourself.

## Build and run

Requires macOS 13.0 or later and Xcode or the Swift toolchain. The app, tests, build scripts, and `check.sh` use Swift and built-in macOS tools only.

```bash
swift test
./Scripts/build-app.sh
open ClaudeCheck.app
```

`Scripts/build-app.sh` builds a universal `arm64` and `x86_64` app with an explicit minimum of macOS 13.0, then ad-hoc signs it with `codesign --sign -`. That is enough to launch a local build. It is not a Developer ID signature and it is not notarized.

To share the app, zip the bundle so it stays intact:

```bash
ditto -c -k --keepParent ClaudeCheck.app ClaudeCheck.zip
```

The app name is Claude Check. If that ever changes, edit `Config/AppIdentity.sh` and rebuild.

To distribute outside this Mac you would:

1. Sign with a Developer ID Application certificate: `codesign --force --options runtime --sign "Developer ID Application: …" ClaudeCheck.app`
2. Submit with `xcrun notarytool submit` and staple with `xcrun stapler staple`

This project does not do that.

### Terminal

```bash
./check.sh
./check.sh --verbose
./check.sh --reveal-titles
./check.sh --data-dir "/path/to/Claude" --log-dir "/path/to/Logs/Claude" --app "/path/to/Claude.app"
```

By default `check.sh` prints one line per check, such as `✅ Umber Finch: not found` or `❌ Sift: found`, then a summary line. `--verbose` adds the evidence details and the research links. `check.sh` uses built-in macOS tools only (`zsh`, `plutil`, `grep`, `strings`, `sqlite3`, `pgrep`, `perl`). Exit codes:

- `0` — scan finished, no named traces found. A Mac with no Claude.app and no Claude data folder is also `0`.
- `1` — scan finished, at least one named trace found
- `2` — scan incomplete, usually because macOS blocked the Claude data folder. Grant Full Disk Access and scan again.

If Claude Desktop is not installed and its data folder is absent, every row is clear: the version row says **Not installed**, the other rows say **Not found**, and the summary says Claude Desktop isn't on this Mac. If the app is gone but the data folder remains, the version row is still **Not installed** and the leftover files are scanned. A permission failure is **Couldn't check**, not a finding.

## Tests

```bash
swift test
shellcheck -x -P . check.sh Scripts/build-app.sh Scripts/sync-identity.sh Config/AppIdentity.sh
```

Unit tests cover version-range logic, Chromium cache parsing, Umber Finch record parsing, log parsing, asar header lookup, report redaction, and the not-installed and leftover-data cases. Cache fixtures are synthetic.

## Credits

Found by:

- Umber Finch and Glistening Summit: [LiteLoaderCC/claude-risk-control-report](https://github.com/LiteLoaderCC/claude-risk-control-report)
- Sift: the same [LiteLoaderCC report](https://github.com/LiteLoaderCC/claude-risk-control-report), including its 30 December 2026 Sift follow-up, and David Bellamy's cache evidence at [DavidBellamy/claude-sift-beacon-evidence](https://github.com/DavidBellamy/claude-sift-beacon-evidence)

Detection coverage was cross-checked against these existing tools. Their code was not copied.

- [LayoutXML/Umber-Finch-check](https://github.com/LayoutXML/Umber-Finch-check) — Umber Finch stages, Glistening Summit storage keys, Sift cache counts. No license file was published; this project does not reuse its source.
- [curtis-arch/ant-scan](https://github.com/curtis-arch/ant-scan) — macOS cache locations, asar payload lookup, LevelDB keys, redaction rules. MIT.
- [msuiche/claude-inspector](https://github.com/msuiche/claude-inspector) — Umber Finch install markers, record stages, and log coverage. MIT.

Also: [Anthropic help article](https://support.claude.com/en/articles/19289096-removing-a-fraud-prevention-test-from-claude)

## Limits

Finding nothing is not proof that nothing ran. Logs rotate, records can be deleted, and Claude clears its cache. Absence from the installed package does not prove the live claude.ai site is free of the same web code. This checker cannot say what an Umber Finch or Glistening Summit report contained.

## License

MIT. See `LICENSE`.
