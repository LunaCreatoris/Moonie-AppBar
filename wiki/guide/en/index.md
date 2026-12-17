---
title: Moonie-AppBar
description: AppBar keeps the apps you hide from the menu bar one click away.
status: Version 0.5.1
github: https://github.com/LunaCreatoris/Moonie-AppBar
order: 10
---

## What AppBar does {#what-appbar-does}

AppBar puts one icon in the menu bar. A click on it opens a drawer holding the apps you hid from the menu bar, with
their icon and name. A click on an app in the drawer does what a click on its menu bar icon would do: its menu opens,
or the app opens.

You hide icons with macOS itself: **System Settings > Menu Bar > Allow in the Menu Bar**. AppBar does not move or cover
anything in the menu bar, takes no screenshot and uses no private interface. The icons behind the notch of a laptop
screen are reached the same way: hide them, and they are in the drawer.

## Getting started {#getting-started}

1. Install it from the zip of the
   [latest release](https://github.com/LunaCreatoris/Moonie-AppBar/releases/latest): move `Moonie-AppBar.app` to
   `/Applications`. It is not signed with an Apple developer ID, so macOS blocks its first opening: open it once,
   then **System Settings > Privacy & Security > Open Anyway**. Or build and start it from the repository: `just run`.
2. Allow it once in **System Settings > Privacy & Security > Accessibility**. That permission lets it list the menu
   bar icons and click them for you.
3. Hide the icons you do not want to see, in **System Settings > Menu Bar**.
4. Click the AppBar icon: the hidden apps are in the drawer.

## Managing the list {#managing}

Right-click the AppBar icon, then **Manage…**: every app that has a menu bar icon, each with three choices.

| Choice | What happens |
|---|---|
| **In the bar** | Its icon shows in the menu bar. |
| **In the drawer** | Hidden from the menu bar, one click away in the drawer. |
| **Hidden** | Hidden from the menu bar and left out of the drawer. |

Between the drawer and hidden, the change is AppBar's own and takes effect at once. In or out of the bar is macOS's
switch: AppBar opens **System Settings > Menu Bar** and says which app to switch on or off there; then press
**Refresh**. `just list` prints the same list in a terminal.

## Updates {#updates}

At its first start, AppBar asks whether it may check for updates. With **Check automatically**, it asks GitHub at
each start, then once a day, whether a newer version is published. It sends only its version number, and it never
downloads or installs anything. With **Do not check**, or if the question is closed, it contacts nothing.

When a newer version is published, **Version X.Y.Z is available** shows at the top of the drawer and of the
right-click menu: a click opens its release page. To update, follow the steps of the release.

The right-click menu holds the choice: **Check for updates automatically** turns the check on or off, and
**Check for updates now** checks at once and says the result.

## Good to know {#good-to-know}

- AppBar remembers the apps it has seen. A closed app that was hidden from the bar stays in the drawer, dimmed: a
  click opens it. Manage lists it too, marked **not running**, so its choice can be set while it is closed.
- Some apps have their icon removed altogether by macOS once hidden. AppBar still knows them: they stay in the
  drawer, and a click opens the app itself (its icon can no longer be clicked).
- An app AppBar cannot read at all (some apps answer no Accessibility request) is added by hand:
  **Add an app…** in Manage. Its choice is then the one you make there, a click in the drawer opens the app, and
  **Remove** forgets it.

- The drawer shows each app's own icon, not its live menu bar icon (a badge or a changing state is not shown).
- macOS 26 or later.
- Apple's own items (Wi-Fi, sound, battery, clock…) keep their own settings and are not in the drawer.
- What changed in each version, and what to do when you update: [Changelog](changelog.md).
