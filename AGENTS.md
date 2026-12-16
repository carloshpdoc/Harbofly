# AGENTS.md — contributing to Harbofly with an AI agent

Read this before an agent (Claude Code, Codex, Cursor, Copilot or any other) writes code for
this repository. It is the contract for how changes are made here. People follow the same
rules; [CONTRIBUTING.md](CONTRIBUTING.md) adds the license grant every pull request needs.

Harbofly deletes files on people's Macs. Most of the rules below exist because a "small
improvement" in a cleaner can destroy someone's work.

## Before writing code

- **Start from an issue.** Do not open pull requests from prompts like "find something to
  improve". Pick an issue (the ones labeled `help wanted` are open to contributors) or open
  one first and wait for the maintainer to agree on the approach.
- **One change per pull request.** No drive-by refactors, renames, moved files or
  formatting changes to code you did not need to touch.
- **No new dependencies.** The only one is Sparkle (updates). Use the system frameworks.
- **Say that an agent helped** in the pull request, and which parts you checked yourself.

## Where things live

Swift Package, one target. The same binary is the menu-bar app and the `harbofly` CLI
(`CLI.commands` decides which).

| Area | Files |
|---|---|
| App entry, scanner (`DiskScanner`), cleanup, main UI (`ContentView`), Sparkle | `App.swift` |
| CLI commands and help | `CLI.swift` |
| Scanners with their own rules | `TempFiles.swift`, `DevRoots.swift`, `DevVersions.swift`, `Docker.swift`, `Hibernation.swift` |
| Map tab (pie chart of the home folder) | `DiskMap.swift` (measure), `DiskMapView.swift` (draw) |
| Duplicates, APFS clones | `Duplicates*.swift`, `APFSClone.swift` |
| Disks window, comparison between volumes | `Volumes*.swift`, `VolumeIndex.swift`, `CrossVolume.swift` |
| Apps uninstaller, login items, running dev processes | `Uninstall*.swift`, `Startup*.swift`, `DevProcesses*.swift` |
| History, forecast, year recap | `Stats*.swift`, `DiskForecast.swift`, `YearRecap.swift` |
| Strings in 7 languages | `Localization.swift` |
| Anonymous analytics (allow-listed) | `Analytics*.swift` |
| In-app feedback, crash and hang reports | `Feedback.swift`, `Health.swift` |
| Tests | `Tests/HarboflyTests/` |
| Agent skill for using the CLI (not for contributing) | `skills/harbofly-cleanup/` |

`Sources/Harbofly/GA4Config.swift` is a local secret and is not in the repository: copy
`GA4Config.swift.example` to build. Never commit it.

## Safety rules (anything that deletes, moves or stops something)

1. **Fail closed.** When unsure, leave the item alone. Missing data, a failed check or a
   timeout means "not safe", never "safe".
2. **Every cleanup item has a tier:** 🟢 safe (regenerates by itself), 🟡 caution (rebuilds,
   but it costs), 🔵 info (shown, never deleted). Explain in a comment why the tier is right.
   Auto-clean only ever touches 🟢.
3. **Trash by default.** Permanent deletion stays opt-in and confirmed. Re-check each item
   right before deleting it (it may have changed since the scan).
4. **Never touch source code or user files.** Build artifacts count only inside a project
   (marker file or `.git`) and only when git does not track them.
5. **No new deletion path** without a test that proves it refuses the unsafe cases. Do not
   bypass the existing guards in `delete()`, `TempFiles.refusal` or the tier checks.
6. **Read-only views stay read-only.** The Map, the Disks window and the CLI `map`, `index`,
   `roots` and `processes` commands never delete.

## Privacy rules

- Analytics never carries paths, file names, project names, user names or free text.
  Parameters are enums and buckets; categories go through the allow-list in
  `AnalyticsCategory.swift`. `AnalyticsTests` fails if a parameter looks like a path.
- Nothing that identifies the user leaves the Mac without an explicit action by the user.

## Code conventions

- **Every user-visible string** goes through `L10n` in `Localization.swift`, in all 7
  languages (pt, en, es, fr, de, zh, ko). Write a real translation, not a copy of English.
- **Comments explain why**, not what. Existing comments are in Portuguese; English is fine
  for new ones. Do not add comments or docstrings to code you did not change.
- **Concurrency:** the build runs with `-strict-concurrency=complete`. Your change must not
  add warnings.
- **Measure, don't assume.** Disk sizes are allocated bytes (`st_blocks × 512`). Long walks
  count every item they visit and report what they skipped and why (see `MapTally`,
  `VolumeInventory.coverageOK`).
- **User-facing change** = update `README.md` and `README.pt-BR.md` (same content). CLI
  change = update the CLI help and `skills/harbofly-cleanup/SKILL.md`.

## Build and test

```bash
xcrun swift build -c release -Xswiftc -strict-concurrency=complete
xcrun swift test
```

- A bug fix comes with a test that fails before the fix and passes after it.
- Tests that need preferences use `TestDefaults.make(_:)`, never `UserDefaults.standard`.
- Tests that touch the disk work in their own temporary folder and clean up after
  themselves.
- Report in the pull request what you ran and the result (tests passed, warnings).

## Pull request checklist

- [ ] Linked issue, one focused change.
- [ ] Builds with the flags above, no new warnings; `swift test` passes.
- [ ] Tests for the new behavior (and for the refusal cases, if it deletes anything).
- [ ] Strings in all 7 languages; both READMEs updated if users will notice the change.
- [ ] Says that an agent helped and what you reviewed yourself.
- [ ] The license line from [CONTRIBUTING.md](CONTRIBUTING.md).
