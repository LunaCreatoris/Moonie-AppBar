# Moonie-AppBar

[![ci](https://github.com/LunaCreatoris/Moonie-AppBar/actions/workflows/ci.yml/badge.svg)](https://github.com/LunaCreatoris/Moonie-AppBar/actions/workflows/ci.yml)

A light macOS menu bar drawer: one icon opens a panel holding the apps hidden from the menu bar (System Settings >
Menu Bar), and a click there runs that app's own menu bar action. Each app can be put in the bar, in the drawer or
hidden everywhere. AppKit and the Accessibility API only: no screen capture, no private interface.

A step-by-step guide is in [English](wiki/guide/en/index.md) and in [French](wiki/guide/fr/index.md).

## What it does

- **One icon in the menu bar.** A click opens the drawer: the apps you hid from the menu bar, with their icon and
  name. A click on one does what a click on its menu bar icon would do: its menu opens, or the app opens.
- **Manage…** (right-click the icon): every app with a menu bar icon, each **In the bar**, **In the drawer** or
  **Hidden**. Drawer or hidden is AppBar's own choice, saved at once; in or out of the bar stays macOS's switch, which
  AppBar opens (System Settings > Menu Bar) and names, but never flips itself.
- **Tells you about new versions**, only if you agree at its first start (see Requirements).
- **Remembers** the apps it has seen: a closed app stays in the drawer, dimmed, and a click opens it. An app that
  answers no Accessibility request is added by hand (**Add an app…** in Manage).
- `Moonie-AppBar --list` (or `just list`) prints every managed icon and where it is.

## Requirements

- **macOS 26 or later** (`LSMinimumSystemVersion` 26.0 in `Resources/Info.plist`): it relies on how macOS 26 hides
  menu bar icons (System Settings > Menu Bar > Allow in the Menu Bar). The released zip is built on Apple silicon;
  an Intel Mac builds it from source.
- **The Accessibility permission** (System Settings > Privacy & Security > Accessibility). AppBar asks for it at its
  first start (`AXIsProcessTrustedWithOptions`). It is what lets it read the other apps' menu bar icons
  (`AXExtrasMenuBar`, their position and name) and click one for you (`AXPress`, the same as a mouse click). Without
  it, the drawer only says where to allow it. It reads nothing else and records nothing.
- **Network: only if you agree.** At its first start AppBar asks whether it may check for updates. If you agree, it
  asks GitHub (`api.github.com`) at each start and then once a day for the latest release of Moonie-AppBar, sending
  only its name and version (`User-Agent: Moonie-AppBar/<version>`): no account, cookie or identifier. It never
  downloads or installs anything; a newer version shows as **Version X.Y.Z is available** in the drawer and the
  right-click menu, which opens the release page. If you decline, it sends nothing anywhere. The right-click menu
  turns it on or off (**Check for updates automatically**) and checks at once (**Check for updates now**).
- To build it: the Xcode Command Line Tools (`swiftc`, `codesign`) and [just](https://github.com/casey/just).

## Install

1. Download `Moonie-AppBar-<version>.zip` from the
   [latest release](https://github.com/LunaCreatoris/Moonie-AppBar/releases/latest), unzip it and move
   `Moonie-AppBar.app` to `/Applications`.
2. **It is not signed with an Apple developer ID and not notarized** (an ad hoc signature, with the hardened runtime),
   so Gatekeeper blocks its first opening. Open it once, then **System Settings > Privacy & Security > Open Anyway**.
   Or, in Terminal: `xattr -dr com.apple.quarantine /Applications/Moonie-AppBar.app`.
3. Allow it in **System Settings > Privacy & Security > Accessibility** when it asks, then hide the icons you do not
   want to see in **System Settings > Menu Bar**: they are in the drawer.

To start it at login, add it in **System Settings > General > Login Items**.

**Updating**: quit it, replace the app, open it again. macOS ties the Accessibility permission to the build's
signature, and each build has its own: remove Moonie-AppBar from the Accessibility list (the minus button) and allow
it again.

## Build from source

```sh
just run      # build build/Moonie-AppBar.app and start it (quit it from its right-click menu)
just build    # build only
just package  # build, then zip it as build/Moonie-AppBar-<version>.zip, the release asset
```

`just` lists every recipe. `just ci` is the full gate, the same on a Mac and on GitHub Actions (`macos-26` runner):
`just lint` (type-check every source with warnings as errors, ShellCheck on the scripts, actionlint and
`scripts/check-workflows.sh` on the workflows, the linters pinned by SHA-256 in `scripts/lint-tools.sh`), `just test`,
`just changelog-check` (the guide's changelog, `wiki/guide/<lang>/changelog.md`: the same sections in every
language, newest first, one section per `vX.Y.Z` tag, and the guide's `status:` set to the latest tag),
`just goldens-check` (every screen drawn with fixed data, compared byte for byte with `tests/goldens`), and
`just verify` (the build is signed with the hardened runtime). `just privacy-check` scans the tracked files for the
words of your own list (`PRIVATE_WORDS_FILE`, kept outside the repository).

### Goldens

Every screen is pinned to an image in `tests/goldens`. Native AppKit rendering changes between macOS versions, so the
goldens are drawn on one reference machine, GitHub's `macos-26` runner, and `tests/goldens/MACOS_VERSION` records the
macOS version and build they were drawn on. `just goldens-check` compares byte for byte on any Mac running that macOS
major.minor (for `26.7.2`, any `26.7.x` of any build: GitHub's runners mix them, and they draw the same bytes); on
another major.minor it prints one line saying the comparison is skipped and passes. On GitHub Actions `ci.yml` sets
`GOLDENS_REQUIRED=1`, so a runner on another macOS major.minor fails the gate instead of skipping.

To regenerate them, when the UI changes on purpose or when GitHub moves the runner to a new macOS minor:

```sh
gh workflow run goldens.yml                  # or Actions > goldens > Run workflow (on main)
gh run list --workflow goldens.yml --limit 1 # the run's id, once it has succeeded
rm -f tests/goldens/*.png                    # the artifact holds every screen: no stale golden stays behind
gh run download <run id> --name goldens --dir tests/goldens
```

Look at the images (`git diff --stat tests/goldens`, then open the ones that changed), and commit them with
`MACOS_VERSION`. `just goldens` draws them on your own Mac, to look at a change before pushing; those are not the
reference set. `just goldens-stability` draws every screen twice and compares the runs.

A `vX.Y.Z` tag on `main`, equal to `VERSION`, runs the same gate, builds the zip on macOS and attaches it to a new
GitHub release (`.github/workflows/release.yml`).

## Uninstall

1. Quit it (right-click its icon, **Quit**), and remove it from **Login Items** if you added it.
2. Remove it from **System Settings > Privacy & Security > Accessibility** (the minus button).
3. Delete `/Applications/Moonie-AppBar.app`, and its settings (the update choice included):
   `defaults delete io.lunacreatoris.moonie-appbar`.

The apps you hid stay hidden by macOS: switch them back on in **System Settings > Menu Bar**.

## Limits

- The drawer shows each app's own icon, not its live menu bar icon: a badge or a changing state is not shown (that
  would need the screen recording permission).
- Apple's own items (Wi-Fi, sound, battery, clock…) keep their own settings and are not in the drawer.
- Some apps answer no Accessibility request, or lose their icon once hidden: AppBar then opens the app itself instead
  of clicking its icon.
- The goldens are byte-exact on one macOS major.minor: a new macOS minor may change the rendering, and they are then
  drawn again with the goldens workflow and looked at.

## Licence

Copyright (C) 2026 LunaCreatoris. Moonie-AppBar is free software under the GNU Affero General Public License, version 3
or (at your option) any later version (SPDX: `AGPL-3.0-or-later`); the full text is in `LICENSE`.
