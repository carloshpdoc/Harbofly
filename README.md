# Harbofly

[![Featured on Awesome Mac](https://awesome.re/mentioned-badge.svg)](https://github.com/jaywcjlove/awesome-mac)

[🇧🇷 Português](README.pt-BR.md) · 🇺🇸 English

> **The disk cleaner built for developers.** Recover 20-100 GB from node_modules, Docker, Gradle, Xcode and build caches, safely. → [harbofly.app](https://harbofly.app)

A macOS menu-bar app that **finds on its own** what's eating your disk and lets you clean it in one click, with zero path configuration.

Since 2.0 it has two faces: a **quick panel in the menu bar** (free space, "free X GB safely" in one click, dev processes still running, auto-clean) and a **wide window** with a sidebar (Cleanup, Map, Duplicates, Apps, Startup, Running, History and Settings), where each item shows its full path and the safe actions sit in a panel next to the list.

It was born from a real pain: an iOS/Android dev Mac piles up tens of GB of build artifacts and caches (`build/`, `.build/`, `node_modules/`, `DerivedData`, SPM/Homebrew/Yarn/pip caches…) that nobody remembers to clean. Harbofly scans those places automatically, shows how much you can recover, and groups everything by risk level, and, by default, **sends it all to the Trash** (so you can restore it).

Free · Open source · Apple-notarized · Privacy-first (anonymous analytics, no account, no personal data).

<p align="center">
  <img src="Assets/screenshot-map-en.png" width="820" alt="Harbofly's Map tab: a ring chart of what each folder takes, colored by what is safe to clean" />
</p>
<p align="center">
  <sub>The <b>Map</b>: what takes your space, and what of it is safe to clean. More at <a href="https://harbofly.app">harbofly.app</a></sub>
</p>

<p align="center">
  <img src="Assets/screenshot-watch-en.png" width="820" alt="Harbofly's Cleanup tab with a watched folder that grew 12.4 GB in 6 days" />
</p>
<p align="center">
  <sub><b>Watched folders</b>: pick a folder and see how much it changed in the week. Cleanup won't delete it.</sub>
</p>

<p align="center">
  <img src="Assets/screenshot-stale.png" width="470" alt="Idle project detection: project idle for 5 months, with a warning about uncommitted or unpushed changes" />
</p>
<p align="center">
  <sub>It knows which projects you abandoned — and warns you if they still hold unpushed work.</sub>
</p>

## Featured

Listed on **[Awesome Mac](https://github.com/jaywcjlove/awesome-mac)**, the curated directory of standout macOS apps, and shared by its maintainer [@jaywcjlove](https://twitter.com/jaywcjlove). It's described there as *"a menu bar app that auto-discovers and frees the disk space dev build artifacts and caches hog."*

## Install

```bash
brew install --cask carloshpdoc/tap/harbofly
```

Or download the notarized `.dmg` at **[harbofly.app](https://harbofly.app)**.

## CLI

The app binary doubles as a CLI — the Homebrew install exposes it as `harbofly`:

```bash
harbofly scan                # list caches/artifacts with size and risk tier
harbofly scan --json         # machine-readable output
harbofly clean --dry-run     # preview what a safe clean would move to the Trash
harbofly clean               # move every 🟢 safe item to the Trash
harbofly clean --stale-only  # only artifacts from projects idle for 90+ days

harbofly volumes             # every disk plugged in, with size, free space and flags
harbofly index /Volumes/T7   # what's on it: coverage, space, by folder/extension/size
harbofly compare /Volumes/T7 # what already exists on another disk, what repeats
                             #   inside it, what only exists there
harbofly compare /Volumes/T7 --subtrees   # folders duplicated in full
harbofly compare /Volumes/T7 --apply      # remove only what was proven to exist elsewhere

harbofly processes           # leftover dev processes still running (read-only)
harbofly roots               # project folders searched for build artifacts
harbofly map                 # what takes space in your home, folder by folder
harbofly map ~/Library --depth 3
harbofly map /               # the whole disk: system, apps, other accounts
```

The CLI only ever touches the 🟢 safe tier and always goes through the Trash.
`compare` refuses read-only, network and Time Machine volumes, and tells you when
a disk has no Trash (deleting there cannot be undone).
Installed from the DMG? Run `/Applications/Harbofly.app/Contents/MacOS/Harbofly scan`.

## Use it with your AI agent

Harbofly ships an **agent skill** so Claude Code, Codex, or any AGENTS-aware tool
can scan and safely clean your disk for you — handy for a nightly cleanup task.
See [`skills/harbofly-cleanup/`](skills/harbofly-cleanup/): it wraps the CLI
above, with `SKILL.md` (Claude Code), `AGENTS.md` (Codex), and a README covering
install per agent.

## Features

- **Auto-discovery**: finds your project folders on its own (`~/Development`, and any folder in your home that holds projects, whatever its name: `~/Projects`, `~/code`, `~/AndroidStudioProjects`…; you can add or remove folders in **Add project folders…**) and scans them for build artifacts across 20+ stacks — `node_modules`, `.build`, `target` (Rust/Maven/SBT), `.gradle`, `.dart_tool`, `vendor` (Go/PHP), `bin`/`obj` (.NET), `_build` (Elixir), `.terraform`, `.godot`, `zig-out` and more (generic names are guarded by the ecosystem's marker file, so your own folders are never touched; Rust's `target` is also recognized by the tag Cargo writes inside it, even deep in a monorepo or without a `Cargo.toml` next to it), plus 25+ known cache locations — package managers (npm, pnpm, Bun, Gradle, Maven, Cargo, Go, Flutter, pip, uv, CocoaPods, Homebrew…), editors (VS Code, Cursor, JetBrains) and **AI tools** (Ollama, Hugging Face, LM Studio model weights). Zero path config.
- **Map of your space (pie chart)**: the **Map** tab measures your home folder (plus your temporary folders: the macOS one, where a Cursor cache reached 45 GB on one Mac, and `/tmp`) and draws it as rings around the center: each slice is a folder or file, sized by the space it really takes on disk. The color says what Harbofly knows about it: 🟢 safe to clean, 🟡 caution, 🔵 info, gray for your own files; a folder holding known items leans to their color in proportion, so from the center you can see where the recoverable space is. Hover a slice for its name, size and share; click to go inside, click the center to go back. **Reveal in Finder** opens the folder with the item selected, and **Show in Cleanup** jumps to the matching items. The map never deletes anything. iCloud and cloud-provider folders are not opened (listing them can download files or hang), and other apps' data is only measured with Full Disk Access (without it macOS asks for permission); both are listed as not measured, with the reason. Every count closes (folders + files + links + unreadable + errors = items visited).
  - **Your folder or the whole disk**: a switch at the top of the Map changes from your home to the **whole disk**. It adds what's outside your home (apps, `/Library`, `/private`, Homebrew in `/opt`, other accounts), the macOS volume (sealed and read-only), virtual memory, the other system volumes, and a **Couldn't read** slice: what the disk says it uses but Harbofly couldn't open (other accounts, protected system areas, iCloud, Time Machine snapshots). The slices add up to what the disk really uses. The whole disk isn't measured from `/`: on macOS the system and data volumes see the same folders twice (firmlinks), so the map walks the data volume folder by folder. Folders and files that live only in iCloud are read without being downloaded, and Desktop, Documents and Downloads wait for macOS's permission prompt instead of being given up after 15 seconds.
  - **APFS clones count once**: a cloned file shares its blocks with the copies, but the block count gives each copy the whole file. The map counts each file's own part plus its share of what's shared, so copies don't inflate the total. On one Mac, 39 Chrome copies left in `/var/folders` looked like 63.5 GB and took at most 7 GB.
- **Every disk you plug in**: a resizable **Disks** window lists each mounted volume — external drive, USB stick, card — with its own free space, and reads it to show where the bulk is, by folder, by extension and by size. Then it compares one disk against the others and splits the result in three: what **already exists on another disk** (proven byte for byte, so freeing it here loses nothing), what **repeats inside that same disk**, and what **only exists there** — the part a migration has to carry, not delete. Folders duplicated in full collapse into a single line, because on a backup disk the duplicate is the tree, not the file. Every count closes: files read + skipped + failed = files visited, with the reason for each, so "nothing found" can never be a silent bug.
- **Per-project DerivedData**: each Xcode project's build folder shows up on its own, resolved to the workspace that owns it.
- **Stale project detection**: projects with no activity for 90+ days get a badge — and a red warning if they hold **uncommitted or unpushed work** (read from your local git, fully offline).
- **Auto-clean (opt-in, free)**: let Harbofly do the chore itself — **at the end of the day**, at the start of the day, when Xcode quits, weekly, or when disk runs low. You pick the scope (tool caches → idle projects → everything 🟢) and the minimum. Only 🟢 safe items, always through the Trash, with a notification and history. After a few manual cleanups it offers to take over in one tap. The automation other cleaners lock behind a paid **Pro** plan — here it's free.
- **Simulators, one or many**: delete unavailable simulators in one click, or expand CoreSimulator into a per-simulator list — each with its size — and remove only the ones you select (`simctl delete`, two-step confirm). It also lists the **simulator runtimes** (the iOS images, which live outside that folder and can hold more than the simulators themselves) with size, how many simulators depend on each and when it was last used, so a never-used runtime is easy to spot and delete. It also clears **XCTestDevices**, the throwaway sim clones that parallel-test / xcodebuildmcp runs pile up.
- **App uninstaller with last-used dates**: lists installed apps with their full footprint (bundle + every leftover it scatters), and **when each app was last opened** — so the ones you haven't touched in months float up. Sort by size, last used, vendor or category, search by name, and uninstall (to the Trash, restorable).
- **Startup items manager**: see what launches on its own at login and in the background (Docker, updaters, agents…) and **disable the excess** — reversible (the agent is moved aside, not deleted; re-enable anytime). System/root daemons are shown read-only.
- **Age on every item**: each cache/artifact shows how long since it was last touched, so you know at a glance what's abandoned.
- **Git worktrees, including the ones AI agents leave behind**: every worktree linked to a repo under `~/Development` (Claude Code's `.claude/worktrees` included), each a full checkout that quietly takes GBs. The clean ones can be removed with `git worktree remove` (never forced; the branch stays in the repo, and you get the commands to bring them back); locked ones and ones with pending files are shown with the reason. Optional weekly reminder for idle worktrees, and opt-in automatic removal inside auto-clean.
- **Search and sort** in the cleaner and apps lists; the cleaner's sections can be collapsed and reordered by dragging.
- **macOS purgeable space, explained**: shows how much space Time Machine snapshots and system caches hold — the classic "I deleted 20 GB and Finder shows nothing" — plus how many local snapshots exist and how old the oldest one is.
- **Free the safe tier in one click**: after a scan, a banner shows how much the 🟢 tier frees and opens the usual confirmation.
- **Old versions of AI coding agents**: Claude Code, Cursor agent (the terminal one and the one the Cursor app installs for itself) and Codex keep a copy of every version they update to. Harbofly offers the old ones, keeping the active version, the newest one and any version a running process still uses.
- **Superseded runtimes**: Node, Python and other runtimes installed through nvm, mise, pyenv or uv that a newer version of the same series replaced (🟡: a project may pin the old one; pyenv versions holding virtualenvs are never offered).
- **App updates left behind**: downloaded installers of Electron/Squirrel apps (`*.ShipIt`, `*-updater` in `~/Library/Caches`).
- **Application Support by app**: the big folder is split per app, and folders no installed app matches are flagged as possible leftovers (read-only).
- **Duplicates without deleting**: besides moving copies to the Trash, the duplicate finder can turn a copy into an **APFS clone** of the original — both files stay, the disk stores the data once. Content is re-verified byte for byte right before the swap, and the copy keeps its permissions, tags and dates. Files that live only in iCloud (Desktop & Documents with "Optimize Mac Storage") are left out: they take no space on this disk, and reading them to compare would download them. A read error never counts as "identical". Right before each copy goes (to the Trash or for good), Harbofly checks again that the original is still there and that both files still match byte for byte; a search can be days old, and a copy that fails the check stays where it is.
- **Leftover dev processes ("Running" tab)**: dev servers and MCP servers whose terminal is already gone, AI agent sessions open for days, idle Gradle/Kotlin daemons and booted simulators, grouped by project with their real memory use (as in Activity Monitor, the process plus its children). The row shows how much is the process itself and expands to list the children by name with their memory, usually the MCP servers the session started. Stopping asks the process to quit normally; only true orphans with no open port stop in one click, everything else asks first and shows the port.
- **Your year on Harbofly**: a recap of the year (GB freed, rhythm, biggest cleanup, top offender, when you use it, what auto-clean did for you, your dev profile) with an image to share. Opens from the History tab in December and January.
- **Hibernate idle projects**: the build folder (e.g. `node_modules`) of a project untouched for 90+ days can be compressed into a .zip the app keeps, and the original goes to the Trash only after the zip is verified (same file count and a CRC check of every entry). Restore from History brings it back exactly, never over a folder that came back in the meantime.
- **Disk-full forecast**: from free-space samples kept only on your Mac, History shows how many days until the disk reaches the alert limit at the current pace; the header and an early notification warn when it gets close.
- **Faster scans**: the scan steps run in parallel (40 s to 11 s on the maintainer's Mac), the header shows how many steps are left, and a slow scan is no longer cut off as "done" while it is still working.
- **Leftovers in temporary folders**: builds, test output and old sessions left in `/tmp` and your `$TMPDIR` idle for a day or more are listed with what they are and how long they have been idle. That includes the cache Cursor Agent creates for each session in `cursor-sandbox-cache` and then abandons (it reached 45 GB on one Mac). Xcode build folders, test runners, runtime compile caches and abandoned Cursor sandbox caches idle for 3 days or more count as safe, so auto-clean and quick clean pick them up; test results, old sessions and unknown files always wait for you. Nothing a program still has open, nothing with a socket or a git repo inside (bare repos included, whatever their name); they always go to the Trash and are re-checked item by item right before, open files included.
- **What is new since you last looked**: items that showed up since you last had the list open get a **New** badge, and a collapsed group opens by itself when it has one. Kept only on your Mac.
- **7 languages**: Português, English, Español, Français, Deutsch, 中文, 한국어 — switching instantly.
- **In-app feedback**: a bug or idea goes straight to the maintainer, no account needed. Right after a cleanup the app asks "Did you find what you expected?", and the same link lives in Settings.
- **Disk bar** at the top, colored by pressure: green → orange (<20%) → **red (<10%)**.
- **"Recoverable: X GB"**: the total you can free right now.
- **Risk tiers:**
  - 🟢 **Safe**: regenerates itself on the next build.
  - 🟡 **Caution**: rebuilds, but it costs (recompiling from scratch, re-downloading device symbols).
  - 🔵 **Informative**: large folders it shows just so you know where the space is, but **never deletes** (CoreSimulator, Application Support, Downloads, and folders of 1 GB or more that git ignores inside a project and are not a known build: logs, downloads, datasets).
  - 🟣 **Watched**: folders you pick with **Watch folder…** (or **Watch** on an informative item). They stay in their own section with their size and how much it changed in the week. Cleanup refuses to delete a watched folder or anything that contains it; auto-clean and `harbofly clean` also skip what is inside.
- **Trash-first by default**: restorable. **Permanent delete** exists, but it's opt-in and you confirm first.
- **Each item shows** its name, full path, and what it is.
- **"Select safe"** checks the whole safe tier at once.
- **Low-space notification**: warns you when free space drops below the threshold you pick (5/10/15/20%).
- **Automatic rescan** every 30 min + a manual button.
- **Auto-update** via [Sparkle](https://sparkle-project.org): notifies you when a new version ships (can be turned off).

## Safety

Since it's a tool that deletes files, it's built to be trustworthy:

- **Default = Trash** (restorable); nothing risky is pre-selected; confirmation before any deletion.
- **Open source end to end**: you can audit exactly what leaves your machine. Harbofly sends only anonymous, aggregate usage stats (events, GB recovered, cache categories, the folder names of large caches it doesn't recognize yet, plus non-identifying device info: Mac model, macOS version, language, country and theme) to learn what to improve. It is always on (no switch) and never includes your email, name, paths, or project names; cache categories go through an allow-list of generic names. No account, no login. See exactly what is sent in `Sources/Harbofly/Analytics.swift`.
- **Signed with a Developer ID + notarized** by Apple; **build provenance (SLSA)** on every release, verifiable with `gh attestation verify Harbofly.dmg --repo carloshpdoc/Harbofly`.

## What it scans

**Project folders** (`~/Development` plus the ones found on their own or added by you; `harbofly roots` lists them), up to depth 3:
`build`, `.build`, `node_modules`, `Pods`, `DerivedData` and the other stacks above, all classified 🟢 Safe. Cargo's `target` is also found down to depth 6.

**`~/Library`** (known targets):

| Path | Tier | What it is |
|------|------|------------|
| `Developer/Xcode/DerivedData` | 🟢 | Xcode build intermediates |
| `Developer/XcodeBuildMCP/workspaces` | 🟢 | XcodeBuildMCP workspaces |
| `Caches/org.swift.swiftpm` | 🟢 | Swift Package Manager cache |
| `Caches/Homebrew` | 🟢 | Homebrew downloads |
| `Caches/Yarn` | 🟢 | Yarn cache |
| `Caches/pip` | 🟢 | pip cache |
| `Developer/Xcode/iOS DeviceSupport` | 🟡 | Device symbols (recreated when you plug in an iPhone) |
| `Caches/ms-playwright` | 🟡 | Browsers downloaded by Playwright |
| `Caches/Google` | 🟡 | Google/Chrome cache |
| `Caches/*.ShipIt`, `Caches/*-updater` | 🟢 | Downloaded app updates (Electron/Squirrel) |
| `Containers/com.apple.CoreDevice.CoreDeviceService/…/AppInstallationBinaryDeltas` | 🟢 | Xcode incremental install packages for devices (needs Full Disk Access to be seen) |
| `Developer/Toolchains-disabled` | 🟡 | Xcode toolchains you disabled |
| `Application Support/Claude/vm_bundles` | 🟡 | Claude Desktop virtual machine image |
| `~/.local/share/claude/versions`, `cursor-agent/versions` (also the Cursor app's own copy), `~/.codex/…/releases` | 🟢 | Old AI agent versions (not the active, newest or in-use ones) |
| `~/.nvm`, `~/.local/share/mise`, `~/.pyenv`, `~/.local/share/uv/python` | 🟡 | Runtime versions superseded in the same series |

**Informative (read-only, never deleted):** `Library/Developer/CoreSimulator`, `Library/Application Support`, `Downloads`, and folders of 1 GB or more ignored by git in your projects.

Items under 10 MB are ignored to reduce noise. The targets live in `scanDevelopment()`, `scanLibrary()` and `scanInfo()` in `Sources/Harbofly/App.swift`, easy to tweak.

## Requirements

- macOS 14+ (Sonoma)
- Apple Silicon
- Swift 6 (Xcode toolchain)

## Build & Run

```bash
# Builds signed Harbofly.app and prints where it landed
./make-app.sh

# Open it (the icon shows up in the menu bar)
open Harbofly.app
```

To distribute outside the Mac App Store (sign with Developer ID, notarize, staple and build the styled `.dmg`):

```bash
# needs SIGN_ID, ASC_KEY_ID and ASC_ISSUER_ID in the env + the .p8 in ~/.appstoreconnect/private_keys/
./make-dmg.sh   # produces a ready-to-distribute Harbofly.dmg
```

Official releases go out via **GitHub Actions** when you push a `vX.Y.Z` tag: build + notarization + build provenance + `.dmg` + Sparkle appcast + automatic cask bump in the tap.

During development:

```bash
xcrun swift build            # debug
xcrun swift run              # run directly (no .app; Sparkle stays inert)
xcrun swift build -c release # release
```

## Versioning

- User-facing SemVer in the `VERSION` file (single source of truth).
- Monotonic build number = commit count (`git rev-list --count HEAD`).

## Structure

```
Harbofly/
├── Package.swift                 # SwiftPM (macOS 14+) + Sparkle dependency
├── Sources/Harbofly/App.swift    # the whole app: scanner + UI (display name in AppInfo.name)
├── Assets/                       # icon art (HarboflyIcon.png) + Harbofly.icns
├── VERSION                       # user-facing SemVer
├── appcast.xml                   # Sparkle update feed (generated on release)
├── make-app.sh                   # builds Harbofly.app (embeds + signs Sparkle)
├── make-dmg.sh                   # signs (Developer ID) + notarizes + builds the .dmg
├── make-icon.sh                  # generates the .icns from the art
├── .github/workflows/release.yml # release CI (tag v* → build/notarize/appcast/cask)
├── SETUP-SPARKLE.md              # how to configure the auto-update keys
└── README.md
```

## Auto-update (Sparkle)

The app checks a signed (EdDSA) appcast and offers the update. It stays **inert** until the keys are configured, see [`SETUP-SPARKLE.md`](SETUP-SPARKLE.md). Homebrew users update with `brew upgrade`.

## Roadmap and contributing

Planned next: a **Raycast extension and Apple Shortcuts**. The public roadmap lives at
[harbofly.app/#roadmap](https://harbofly.app/#roadmap).

Want to help? Start from an issue: the ones labeled
[`help wanted`](https://github.com/carloshpdoc/Harbofly/issues?q=is%3Aissue+is%3Aopen+label%3A%22help+wanted%22)
are open to contributors, and for anything else open an issue first so we agree on the
approach. Read [CONTRIBUTING.md](CONTRIBUTING.md), and if an AI agent writes code for you,
[AGENTS.md](AGENTS.md) (where things live, the safety and privacy rules, how to test).

## License

[GPL-3.0](LICENSE). You can use, study, modify and redistribute Harbofly; any distributed fork must stay open under the same license.
