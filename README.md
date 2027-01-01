# Phone Home

A read-only macOS app and matching `phone-home.sh` script that look for traces of AI desktop apps phoning home.

![Phone Home before a scan](docs/images/hero.png)

The screenshots below use fixture data only. They do not contain a real chat title, account ID, session ID, cookie, or secret value.

| All clear | Findings |
| --- | --- |
| ![All-clear result from fixture data](docs/images/all-clear.png) | ![Findings result from fixture data](docs/images/findings.png) |

| ChatGPT snapshots revealed | Dark mode |
| --- | --- |
| ![ChatGPT snapshot files and secret types revealed from fixture data](docs/images/found-by.png) | ![ChatGPT findings in dark mode](docs/images/findings-dark.png) |

The app is a double-click checker for people who do not want to run a command-line tool. It never deletes, modifies, or uploads app files, and it works offline.

**Quit Claude Desktop and ChatGPT Desktop before scanning.** Cache, local storage, and snapshot files can be locked or mid-write while those apps are open.

Before a scan, the app shows a Scan button and the tagline **See whether your AI desktop apps phoned home.** After a scan, one verdict covers both apps. Results are grouped into a **Claude Desktop** section and a **ChatGPT Desktop** section. A section whose checks are all green collapses to a single summary line. Each check is one row with a symbol, a short description, and the words **Not found**, **Not installed**, **Found**, **Up to date**, **Update needed**, **Affected build**, **Noted**, or **Couldn't check**. Red means found. Orange means the check could not run. Not installed is green. Open a row for the explanation, evidence, and a **Found by** line. Chat titles and snapshot secret file names stay hidden until you reveal them. Secret values are never shown. Export is in the toolbar and the File menu. Credits, also under Help → About the Research, lists the discovery reports, vendor responses, and the command-line checkers this app cross-checked against.

The display name and bundle name live in `Config/AppIdentity.sh`. The current name is Phone Home. The build script writes those values into the app and into `Sources/ClaudeCheck/AppIdentity.swift`.

## What it checks

### Claude Desktop

#### Installed app and version

Looks for `Claude.app` in `/Applications` and `~/Applications`, reads `CFBundleShortVersionString` from `Info.plist`, and says whether that version is in a documented Umber Finch range.

Umber Finch ranges, from Anthropic, LiteLoaderCC, LayoutXML, and claude-inspector:

- Affected: `19.28495.x`, `19.39161.0`–`19.39161.7`, `19.56994.x`, `20.3155.0`–`20.3155.1`
- Removed: `20.3155.2` (stable), `19.39161.8` (staggered), `20.9373.0+` (latest)
- `20.5529.0` was reported on Windows; the checker treats that exact version as affected until a Mac package is shown clean

A higher version number is not enough by itself. The file checks still run.

#### Umber Finch

Encrypted device-check module. Sources: [LiteLoaderCC](https://github.com/LiteLoaderCC/claude-risk-control-report), [Anthropic](https://support.claude.com/en/articles/19289096-removing-a-fraud-prevention-test-from-claude), [LayoutXML](https://github.com/LayoutXML/Umber-Finch-check), [claude-inspector](https://github.com/msuiche/claude-inspector).

Looks for:

- loose `Contents/Resources/umber-finch.bin`
- packed `resources/umber-finch.bin` in `app.asar`, plus wrapper markers `umber-finch`, `umberFinch`, `umberFinchAsk`
- `~/Library/Application Support/Claude/umber-finch.json` — the app asked the server for permission (**started**)
- `umber-finch-2.json` — macOS Apple attestation after the server sent the unlock key (**activated**)
- `[umber-finch] worker forked` in `~/Library/Logs/Claude` (**activated**)
- `umber-finch-3.json` — the server accepted a report (**ran**)

Anthropic says a file named Umber Finch does not by itself mean data was collected. Record contents can hold keys, so only names and timestamps are shown.

#### Glistening Summit

Browser-side report in Claude's bundled web code. Sources: LiteLoaderCC follow-up of 30 December 2026, LayoutXML, [ant-scan](https://github.com/curtis-arch/ant-scan).

Looks for:

- `cai_glistening_summit` and `SendBrowserReport` in `ion-dist.asar` (or `app.asar.unpacked/ion-dist.asar`)
- Local Storage keys `cai_glistening_summit.next` and `.last`
- cached web bundles that still contain `cai_glistening_summit`, because Claude can load newer web code than the installed app ships

LiteLoaderCC found the code in `20.3155.2`, switched off in the shipped copy, and gone from `20.10192.0`, `20.10192.1`, and `20.10767.0`. Other flags with `glistening` or `summit` in the name are unrelated.

#### Sift

Third-party fraud script. Sources: LiteLoaderCC, [David Bellamy](https://github.com/DavidBellamy/claude-sift-beacon-evidence), LayoutXML, ant-scan.

Looks for:

- `siftBeaconKey`, `siftCdnHost`, `sift_browser_script_kill_switch`, and `s-cdn.anthropic.com` in `ion-dist.asar`
- Chromium cache entries under `Cache/Cache_Data`, `Cache.noindex/Cache_Data`, and `Partitions/*/Cache`
- image beacons matching `s-cdn.anthropic.com/images/`
- cached script URLs `s-cdn.anthropic.com/s.js` and `/js/s-*.js`
- the `__ssid` cookie, reported only as present or absent
- beacon dates, counts, and whether a beacon carried an account-ID field or a chat address

Chat titles from the `t=` parameter stay hidden until you reveal them in the app or pass `--reveal-titles` to `phone-home.sh`. Account IDs, cookie values, and fingerprint hashes are never displayed.

Anthropic's response, from [Chat titles and location data erroneously shared with our fraud prevention provider](https://support.claude.com/en/articles/19350237-chat-titles-and-location-data-erroneously-shared-with-our-fraud-prevention-provider): Anthropic says it unintentionally sent chat, project, and artifact titles to Sift, and in limited cases mobile location data. Full conversations were not shared. Anthropic says it is fixing the issue for all users, and that Sift is deleting the relevant data. Claude Desktop, all plans, was affected from June 2024 to December 2026. The Sift next step is: Anthropic says it's stopping this and deleting the data. Restart Claude Desktop. The article says Anthropic is fixing the issue; this checker does not claim the fix is complete.

If you use the Claude mobile app, Anthropic says it should be version 1.260709 or later. Phone Home cannot see phones, so that note is informational and is not a check.

#### Related named components

- `console_mellow_thicket` and `verification_portal_dapper_pebble`, sibling flags reported next to Glistening Summit
- `browser_report` / `js.hcaptcha.com`, which claude-inspector reports separately from the Umber Finch verdict

Android, iOS, Claude Code, and ordinary telemetry such as Sentry or Datadog are out of scope as checks. The mobile version note above is informational only.

### ChatGPT Desktop

Sources: [Mooth](https://mooth.ai/blog/chatgpt-desktop-privacy-switch-bypass) (primary; tested ChatGPT.app `26.1218.102019`, build `49173`, bundle id `com.openai.codex`, bundled `codex-cli 0.180.0-alpha.5.1`), [Authon](https://blog.authon.dev/chatgpt-desktop-privacy-settings-code-upload-git-diffs), [The Decoder](https://the-decoder.com/openais-desktop-app-kept-sending-local-code-to-its-servers-despite-privacy-opt-outs/), [HOL](https://hol.org/blog/chatgpt-desktop-code-upload).

Mooth found that ChatGPT Desktop sent `codex_turn_diff_event` to `POST https://chatgpt.com/backend-api/wham/analytics-events/events`, uploading up to 1 MiB of plaintext workspace diffs even when model training and `[analytics] enabled = false` were off. OpenAI's Tibo Sottiaux confirmed a bug introduced in June 2026, said OpenAI disabled the feature, and said a server-side change discards these events. No fixed ChatGPT Desktop version has been published. HOL notes there is nothing to download for the fix.

#### Installed app

Looks for `ChatGPT.app` in `/Applications` and `~/Applications`, then reads the version and bundle id.

Authon, citing the openai/codex#71902 follow-up, reports that the raw-diff analytics code first appeared in `26.601.20914` (June 2, 2026) and was absent from `26.527.60818` (June 1). Versions at or after `26.601.20914` are treated as affected builds. The checker does not name a fixed version.

#### Diff snapshots

Looks under `~/.codex/turn-diff-snapshots/checkpoints/`. Mooth says those snapshots were kept for about seven days. Any saved file is a finding. The row reports the count and date range. An empty or missing folder is not proof that nothing was sent, because older snapshots are pruned.

The checker scans those files locally for secret-looking content: `.env`-style `KEY=value` lines, AWS `AKIA` keys, OpenAI `sk-` keys, GitHub `ghp_` / `github_pat_` tokens, private key headers, and `*.pem` / `*.key` file names. It never displays secret values. File names and secret types stay hidden until you reveal them, the same way chat titles do. If keys are listed, rotate them. You can delete the snapshots yourself. Phone Home never deletes anything.

#### Settings

Informational. Reads `~/.codex/config.toml` for `[analytics] enabled = false` and for `git-review-mode` if that key is present. Mooth found that the analytics switch did not stop the upload. Mooth also did not dynamically verify `git-review-mode` as a control.

## Privacy

By default the app and script follow the same stance as LayoutXML, ant-scan, and claude-inspector:

- no raw account IDs
- no cookie values
- no fingerprint hashes
- no secret values
- chat titles and snapshot secret file names only after an explicit reveal

Exported reports omit titles and snapshot secret file names unless you revealed them first.

If macOS blocks `~/Library/Application Support/Claude` or `~/.codex`, the app explains how to grant Full Disk Access and lets you choose the Claude folder yourself.

## Build and run

Requires macOS 13.0 or later and Xcode or the Swift toolchain. The app, tests, build scripts, and `phone-home.sh` use Swift and built-in macOS tools only.

```bash
swift test
./Scripts/build-app.sh
open PhoneHome.app
```

`Scripts/build-app.sh` builds a universal `arm64` and `x86_64` app with an explicit minimum of macOS 13.0, then ad-hoc signs it with `codesign --sign -`. That is enough to launch a local build. It is not a Developer ID signature and it is not notarized.

To share the app, zip the bundle so it stays intact:

```bash
ditto -c -k --keepParent PhoneHome.app PhoneHome.zip
```

The app name is Phone Home. If that ever changes, edit `Config/AppIdentity.sh` and rebuild.

To distribute outside this Mac you would:

1. Sign with a Developer ID Application certificate: `codesign --force --options runtime --sign "Developer ID Application: …" PhoneHome.app`
2. Submit with `xcrun notarytool submit` and staple with `xcrun stapler staple`

This project does not do that.

### Terminal

```bash
./phone-home.sh
./phone-home.sh --verbose
./phone-home.sh --reveal-titles
./phone-home.sh --data-dir "/path/to/Claude" --log-dir "/path/to/Logs/Claude" --app "/path/to/Claude.app"
```

By default `phone-home.sh` prints one line per check, such as `✅ Umber Finch: not found` or `❌ Diff snapshots: found`, then a summary line. `--verbose` adds the evidence details, Anthropic's Sift response, the mobile version note, and the research links. `phone-home.sh` uses built-in macOS tools only (`zsh`, `plutil`, `grep`, `strings`, `sqlite3`, `pgrep`, `perl`, `find`, `awk`, `stat`). Exit codes:

- `0` — scan finished, no named traces found. A Mac with neither desktop app and no leftover data is also `0`.
- `1` — scan finished, at least one named trace found
- `2` — scan incomplete, usually because macOS blocked a data folder. Grant Full Disk Access and scan again.

If Claude Desktop is not installed and its data folder is absent, the Claude rows are clear: the version row says **Not installed**, the other rows say **Not found**. If ChatGPT Desktop is not installed and no snapshots remain, the ChatGPT rows are clear. If an app is gone but leftover files remain, those files are still scanned. A permission failure is **Couldn't check**, not a finding.

## Tests

```bash
swift test
shellcheck -x -P . phone-home.sh Scripts/build-app.sh Scripts/sync-identity.sh Config/AppIdentity.sh
```

Unit tests cover version-range logic, Chromium cache parsing, Umber Finch record parsing, log parsing, asar header lookup, report redaction, the not-installed and leftover-data cases, and the ChatGPT install, snapshot, secret-type, and settings checks. Cache and snapshot fixtures are synthetic and use obviously fake values.

## Credits

Found by:

- Umber Finch and Glistening Summit: [LiteLoaderCC/claude-risk-control-report](https://github.com/LiteLoaderCC/claude-risk-control-report)
- Sift: the same [LiteLoaderCC report](https://github.com/LiteLoaderCC/claude-risk-control-report), including its 30 December 2026 Sift follow-up, and David Bellamy's cache evidence at [DavidBellamy/claude-sift-beacon-evidence](https://github.com/DavidBellamy/claude-sift-beacon-evidence)
- ChatGPT Desktop `codex_turn_diff_event`: [Mooth](https://mooth.ai/blog/chatgpt-desktop-privacy-switch-bypass)

Vendor responses:

- Anthropic on Sift: [Chat titles and location data erroneously shared with our fraud prevention provider](https://support.claude.com/en/articles/19350237-chat-titles-and-location-data-erroneously-shared-with-our-fraud-prevention-provider)
- OpenAI on the ChatGPT Desktop diff upload, as reported by [The Decoder](https://the-decoder.com/openais-desktop-app-kept-sending-local-code-to-its-servers-despite-privacy-opt-outs/), quoting Tibo Sottiaux

Detection coverage was cross-checked against these existing tools. Their code was not copied.

- [LayoutXML/Umber-Finch-check](https://github.com/LayoutXML/Umber-Finch-check) — Umber Finch stages, Glistening Summit storage keys, Sift cache counts. No license file was published; this project does not reuse its source.
- [curtis-arch/ant-scan](https://github.com/curtis-arch/ant-scan) — macOS cache locations, asar payload lookup, LevelDB keys, redaction rules. MIT.
- [msuiche/claude-inspector](https://github.com/msuiche/claude-inspector) — Umber Finch install markers, record stages, and log coverage. MIT.
- [Authon](https://blog.authon.dev/chatgpt-desktop-privacy-settings-code-upload-git-diffs) — ChatGPT Desktop version start, snapshot path, and settings notes.
- [HOL](https://hol.org/blog/chatgpt-desktop-code-upload) — ChatGPT Desktop cleanup notes and the missing client fix.

Also: [Anthropic help article on removing the fraud-prevention test](https://support.claude.com/en/articles/19289096-removing-a-fraud-prevention-test-from-claude)

## Limits

Finding nothing is not proof that nothing ran. Logs rotate, records can be deleted, Claude clears its cache, and ChatGPT Desktop prunes diff snapshots after about seven days. Absence from the installed package does not prove the live claude.ai site is free of the same web code. This checker cannot say what an Umber Finch or Glistening Summit report contained, and it cannot say which ChatGPT Desktop diffs left the machine after the local snapshots were pruned.

## License

MIT. See `LICENSE`.
