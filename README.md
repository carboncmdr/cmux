<h1 align="center">
  <img src="./Assets.xcassets/AppIconDark.imageset/AppIconDark.png" alt="cmux" width="120" />
  <br />
  cmux
</h1>

<p align="center">A personal, macOS-only build of <a href="https://github.com/manaflow-ai/cmux">cmux</a> — a Ghostty-based terminal with vertical tabs.</p>

<p align="center">
  <a href="https://github.com/carboncmdr/cmux/releases/latest"><img src="https://img.shields.io/github/v/release/carboncmdr/cmux?label=release" alt="Latest release" /></a>
  <a href="./LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--or--later-4c71f2" alt="License" /></a>
  <img src="https://img.shields.io/badge/platform-macOS%2014%2B-000000?logo=apple" alt="Platform" />
  <a href="https://github.com/carboncmdr/cmux/actions/workflows/build.yml"><img src="https://img.shields.io/github/actions/workflow/status/carboncmdr/cmux/build.yml?label=build" alt="Build" /></a>
</p>

<p align="center">
  English | <a href="README_cn.md">简体中文</a>
</p>

---

## What this is

This is my own build of cmux, based on upstream release tag **v0.65.2.2** with a handful of
patches on top. It is **not a fork on GitHub's fork network** — it is a standalone repository,
and its git history was deliberately flattened (see [DEVELOPMENT.md](DEVELOPMENT.md)).

Behaviour differences from the official cmux build:

- **Closing a workspace / tab / window no longer asks for confirmation just because a process
  is running** — `app.confirmCloseRunningProcess` (default off). Unsaved content, pinned
  workspaces and in-progress agent sessions stay protected.
- **Updates are never installed automatically, and every update comes from this repository**:
  the in-app Check for Updates… menu reads a signed appcast published with this repo's
  releases. The app may also check in the background (upstream default) and show a passive
  update pill, but nothing is installed until you click Install; the feed never points at the
  official cmux repo.
- The app is ad-hoc signed by default (no Developer ID, no notarization) and uses this
  project's own identity — bundle id `com.xhqing.cmux` and its own Preferences domain — so it
  never shares preferences or the update channel with the official cmux build. A local build
  can opt into a fixed signing identity (`CMUX_DEV_SIGN_IDENTITY`) so Screen Recording and
  other TCC grants survive rebuilds (see DEVELOPMENT.md §10). The control socket uses the
  app's own default location (`~/.local/state/cmux/cmux.sock`, resolved at launch), because a
  build-time path cannot survive being installed on another machine.

The patch list with the reasoning behind each change is in [PATCHES.md](PATCHES.md).

## Repository layout

Only what the macOS app needs is kept:

| Path | What it is |
| --- | --- |
| `Sources/` | App sources (AppKit / SwiftUI targets) |
| `Packages/macOS/`, `Packages/Shared/` | Local Swift packages the app links against |
| `Packages/iOS/CmuxMobile*` | The six iPhone packages the Xcode project actually depends on |
| `Resources/` | Bundled resources (webviews, localizations, terminfo, …) |
| `CLI/` | `cmux` command-line target |
| `TunnelExtension/`, `Native/`, `vendor/` | System extension, Rust FFI helpers, vendored libs |
| `cmuxTests/`, `cmuxCLITests/`, `cmuxUITests/`, `cmuxCLITestSupport/` | Test targets |
| `scripts/`, `config/`, `schemas/`, `skills/` | Build scripts, config scaffolding, bundled agent skills |
| `ghostty/` | Git submodule: the terminal engine |

Dropped on purpose: `web/` (marketing site), `docs/`, `ios/` (iOS app), `cmux-tui/`,
`webviews/`, `daemon/`, `coderouter/`, `agent-chat/`, `services/`, `workers/` (except one
helper), the 24 translated READMEs and upstream's 145 inherited workflows. Everything left is
GPL-3.0-or-later — the BUSL-licensed server pieces are gone with `web/` and friends.

## Install

The recommended path is the install script, which does download → verify → install →
strip quarantine → launch in one command (no need to clone this repo):

```bash
curl -fsSL https://raw.githubusercontent.com/carboncmdr/cmux/main/scripts/install-release.sh -o /tmp/cmux-install.sh
bash /tmp/cmux-install.sh
```

By default it installs the latest release into `/Applications` and asks before replacing
an existing copy. Useful flags: `--tag v0.65.2.2-r38` pins a version, `--dest <dir>` changes
the install location, `--no-launch` skips launching, `--yes` skips the confirmation
(required in non-interactive shells), and `--skip-checksum` bypasses the sha256 check in
an emergency.

### Manual install (fallback)

Grab the zip from the [latest release](https://github.com/carboncmdr/cmux/releases/latest):

```bash
unzip cmux-<version>-macos-arm64.zip -d /tmp/cmux-xhqing
xattr -dr com.apple.quarantine "/tmp/cmux-xhqing/cmux.app"
cp -R "/tmp/cmux-xhqing/cmux.app" /Applications/
```

The build is ad-hoc signed by default (no notarization either way). Setting
`CMUX_DEV_SIGN_IDENTITY` to a local code-signing identity keeps Screen Recording and other
TCC grants alive across rebuilds — see DEVELOPMENT.md §10. **A zip downloaded through a
browser — and everything extracted from it — carries the `com.apple.quarantine` attribute**,
so Gatekeeper blocks the app on first launch ("Apple could not verify \"cmux\" ...").
Manual installs therefore **must** run `xattr -dr com.apple.quarantine` first; otherwise
macOS reports the app as damaged or from an unidentified developer. The script above
downloads with `curl` (which does not set that attribute) and strips quarantine again
after installing, so it never hits this.

## Build

CI first: run the `build-macos` workflow (`workflow_dispatch`, `arch=arm64` by default), or
push a `v*-r[0-9]*` tag. Building locally needs Xcode 26 + Zig 0.16.0 + Rust, and takes a
couple of hours of downloads on a slow link — see [DEVELOPMENT.md](DEVELOPMENT.md).

## Documentation

| File | Contents |
| --- | --- |
| [DEVELOPMENT.md](DEVELOPMENT.md) | Build, install, versioning, workflow, PR gates |
| [PATCHES.md](PATCHES.md) | Every patch on top of upstream, with root-cause notes |
| [LATENCY.md](LATENCY.md) | How upstream's open typing-latency issues map to this baseline (with source evidence) |
| [SYNC.md](SYNC.md) | How to move to a new upstream release tag |
| [CHANGELOG.md](CHANGELOG.md) | Changelog |
| [TODO.md](TODO.md) | Open work |

## Credits and license

cmux is created by [Manaflow](https://github.com/manaflow-ai/cmux); the terminal engine is a
fork of [Ghostty](https://github.com/ghostty-org/ghostty). All upstream copyright stays with
its authors. This repository only carries the patches listed in [PATCHES.md](PATCHES.md) and a
flattened history; see [LICENSE](LICENSE) and [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md)
for the terms (GPL-3.0-or-later, plus third-party notices).
