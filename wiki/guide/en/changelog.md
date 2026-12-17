---
title: Changelog
description: What changed in AppBar, version by version, newest first, and what to do when a change asks you to act.
order: 1
---

## Unreleased {#unreleased}

### New {#unreleased-new}

- AppBar can tell you when a new version is published. At its first start it asks whether it may check; if you
  agree, it asks GitHub once a day, sends only its version number and never downloads anything. The right-click menu
  turns the check on or off and checks at once with **Check for updates now**.

## 0.5.1 - 2026-12-11 {#v0-5-1}

### New {#v0-5-1-new}

- First release you can download: `Moonie-AppBar-0.5.1.zip`, on the project's GitHub releases page, holds the ready
  app for macOS 26 or later on Apple silicon. Nothing changes in the app itself.
- The app is not signed with an Apple developer ID, so macOS blocks its first opening. Open it once, then
  **System Settings > Privacy & Security > Open Anyway**.
- How to update is written down: quit AppBar, replace the app, open it again, then remove Moonie-AppBar from
  **System Settings > Privacy & Security > Accessibility** (the minus button) and allow it again. The permission
  belongs to each build.

## 0.5.0 - 2026-11-26 {#v0-5-0}

### Breaking {#v0-5-0-breaking}

- The app is renamed Moonie-AppBar: it is now `Moonie-AppBar.app`, no longer `MoonieAppBar.app`. Point anything that
  starts the old one (a login item, a launcher, a script) at `Moonie-AppBar.app`, then delete `MoonieAppBar.app`.
  Your choices and remembered apps carry over. If macOS asks again, grant Accessibility again.

### New {#v0-5-0-new}

- AppBar has its own icon in Applications and in the Finder.
- AppBar is free software, under the AGPL-3.0-or-later licence.

## 0.4.0 - 2026-11-26 {#v0-4-0}

### New {#v0-4-0-new}

- **Add an app…** in Manage: an app AppBar cannot read (some apps answer no Accessibility request) is added by hand.
  You choose its place in Manage, a click in the drawer opens the app, and **Remove** forgets it.

## 0.3.1 - 2026-11-26 {#v0-3-1}

### Fixed {#v0-3-1-fixed}

- An app still running whose icon macOS removes once hidden was shown as closed in Manage and missing from the
  drawer. It now stays in the drawer, and a click opens the app itself.

## 0.3.0 - 2026-11-26 {#v0-3-0}

### New {#v0-3-0-new}

- AppBar remembers the apps it has seen in the menu bar. A closed app that was hidden stays in the drawer, dimmed: a
  click opens it. Manage lists closed apps too, marked **not running**, so their choice can still be set.

## 0.2.1 - 2026-11-26 {#v0-2-1}

### Fixed {#v0-2-1-fixed}

- In the drawer, a tall icon no longer runs over its app's name.

## 0.2.0 - 2026-11-26 {#v0-2-0}

### New {#v0-2-0-new}

- Manage gives each app three choices: in the bar, in the drawer, or hidden everywhere. Between the drawer and
  hidden, the change takes effect at once; in or out of the bar, AppBar opens the macOS setting and says which app to
  switch.

## 0.1.1 - 2026-11-26 {#v0-1-1}

### Fixed {#v0-1-1-fixed}

- On macOS 26 the drawer stayed empty, as if every icon were shown. Hidden icons are now found.
- An app that does not answer no longer freezes AppBar.
- The app is better protected against code slipped into it to borrow its Accessibility permission.

## 0.1.0 - 2026-11-26 {#v0-1-0}

### New {#v0-1-0-new}

- First version. One icon in the menu bar opens a drawer with the apps you hid from the menu bar, each with its icon
  and name; a click does what a click on its menu bar icon would do.
- **Manage…** lists every app that has a menu bar icon and where it is, and opens the macOS setting.
