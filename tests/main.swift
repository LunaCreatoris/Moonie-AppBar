// Tests of Sources/Core.swift, built with it into one binary by `just test` (no XCTest, which
// needs a full Xcode). Each check prints its name; any failure makes the run exit 1.
import Foundation

var failures = 0

func check(_ condition: Bool, _ name: String) {
  print("\(condition ? "ok  " : "FAIL") \(name)")
  if !condition { failures += 1 }
}

func item(_ pid: Int32, _ bundle: String, _ name: String, x: CGFloat, width: CGFloat = 24, index: Int = 0) -> MenuBarItem {
  MenuBarItem(pid: pid, bundleID: bundle, appName: name, index: index, frame: CGRect(x: x, y: 0, width: width, height: 24))
}

// Which icons are managed.
check(isManaged(bundleID: "com.bitwarden.desktop"), "a third-party app is managed")
check(!isManaged(bundleID: "com.apple.controlcenter"), "Apple's own items are left to System Settings")
check(!isManaged(bundleID: ownBundleID), "AppBar never manages its own icon")
check(!isManaged(bundleID: ""), "an app without a bundle identifier is ignored")

// Placement from the icon's frame (values seen on macOS 26, 33-point menu bar of a notched screen).
let bar: CGFloat = 33
func at(_ x: CGFloat, y: CGFloat, width: CGFloat = 24, height: CGFloat = 24) -> MenuBarItem {
  MenuBarItem(pid: 1, bundleID: "x.y", appName: "App", index: 0, frame: CGRect(x: x, y: y, width: width, height: height))
}
check(placement(of: at(1091, y: 4.5), menuBarHeight: bar) == .menuBar, "an icon inside the menu bar band is shown")
check(placement(of: at(1013, y: 3.5, height: 26), menuBarHeight: bar) == .menuBar, "a taller icon still inside the band is shown")
check(placement(of: at(1104, y: -1), menuBarHeight: bar) == .drawer, "an icon pushed above the screen is hidden (Bitwarden, hidden)")
check(placement(of: at(0, y: 1117, width: 0, height: 0), menuBarHeight: bar) == .drawer, "a zero-size icon is hidden")
check(placement(of: at(500, y: 600), menuBarHeight: bar) == .drawer, "an icon below the menu bar is not in the bar")
check(placement(of: at(10, y: 0, height: 33), menuBarHeight: bar) == .menuBar, "an icon filling the band exactly is shown")
check(placement(of: at(10, y: -0.4), menuBarHeight: bar) == .menuBar, "half a point of rounding is tolerated")

// The drawer and the management list.
let items = [
  item(10, "com.bitwarden.desktop", "Bitwarden", x: 1104, width: 34),
  item(20, "com.apple.controlcenter", "Control Center", x: 0, width: 0),
  item(30, "com.docker.docker", "Docker Desktop", x: 1091, width: 47),
  item(40, "com.runningwithcrayons.Alfred", "Alfred", x: 1435, width: 33),
].map { entry -> MenuBarItem in
  // Bitwarden and Alfred hidden (above the screen), Docker shown (inside the band).
  let y: CGFloat = entry.appName == "Docker Desktop" ? 4.5 : -1
  return MenuBarItem(pid: entry.pid, bundleID: entry.bundleID, appName: entry.appName, index: entry.index,
                     frame: CGRect(x: entry.frame.minX, y: y, width: entry.frame.width, height: 24))
}
check(drawerItems(items, menuBarHeight: bar).map { $0.appName } == ["Alfred", "Bitwarden"],
      "the drawer lists the hidden third-party icons, by name")
check(managed(items, menuBarHeight: bar).map { $0.item.appName } == ["Alfred", "Bitwarden", "Docker Desktop"],
      "the management list holds every third-party icon")
check(managed(items, menuBarHeight: bar).first { $0.item.appName == "Docker Desktop" }?.placement == .menuBar,
      "the management list says where each icon is")
check(drawerItems([], menuBarHeight: bar).isEmpty, "no icon, empty drawer")

// The three states the user picks in Manage.
check(state(placement: .menuBar, excluded: false) == .bar, "shown by macOS: in the bar")
check(state(placement: .menuBar, excluded: true) == .bar, "shown by macOS stays in the bar whatever AppBar remembers")
check(state(placement: .drawer, excluded: false) == .drawer, "hidden by macOS, not excluded: in the drawer")
check(state(placement: .drawer, excluded: true) == .hidden, "hidden by macOS and excluded: hidden everywhere")

check(change(to: .hidden, from: .drawer) == Change(excluded: true, macOS: nil), "drawer to hidden: AppBar alone")
check(change(to: .drawer, from: .hidden) == Change(excluded: false, macOS: nil), "hidden to drawer: AppBar alone")
check(change(to: .drawer, from: .bar) == Change(excluded: false, macOS: .switchOff), "bar to drawer: switch it off in macOS")
check(change(to: .hidden, from: .bar) == Change(excluded: true, macOS: .switchOff), "bar to hidden: off in macOS, remembered hidden")
check(change(to: .bar, from: .drawer) == Change(excluded: false, macOS: .switchOn), "drawer to bar: switch it on in macOS")
check(change(to: .bar, from: .hidden) == Change(excluded: false, macOS: .switchOn), "hidden to bar: on in macOS, no longer excluded")
check(change(to: .drawer, from: .drawer) == Change(excluded: false, macOS: nil), "the same state changes nothing")

let hiddenOne = MenuBarItem(pid: 10, bundleID: "com.bitwarden.desktop", appName: "Bitwarden", index: 0,
                            frame: CGRect(x: 1104, y: -1, width: 34, height: 24))
let drawerOne = MenuBarItem(pid: 40, bundleID: "com.runningwithcrayons.Alfred", appName: "Alfred", index: 0,
                            frame: CGRect(x: 1435, y: -1, width: 33, height: 24))
check(drawerItems([hiddenOne, drawerOne], menuBarHeight: bar, excluded: ["com.bitwarden.desktop"]).map { $0.appName }
      == ["Alfred"], "an excluded app is not in the drawer")

// Apps remembered between runs, so a closed one can still be launched from the drawer.
let seenItems = [
  MenuBarItem(pid: 70, bundleID: "com.electron.ollama", appName: "Ollama", index: 0,
              frame: CGRect(x: 900, y: -1, width: 24, height: 24)),
  MenuBarItem(pid: 71, bundleID: "com.docker.docker", appName: "Docker Desktop", index: 0,
              frame: CGRect(x: 1091, y: 4.5, width: 47, height: 24)),
  MenuBarItem(pid: 72, bundleID: "com.apple.controlcenter", appName: "Control Center", index: 0,
              frame: CGRect(x: 0, y: 0, width: 0, height: 0)),
]
let known = remembered([], seen: seenItems, menuBarHeight: bar)
check(known == [KnownApp(bundleID: "com.docker.docker", name: "Docker Desktop", lastPlacement: .menuBar),
                KnownApp(bundleID: "com.electron.ollama", name: "Ollama", lastPlacement: .drawer)],
      "the managed apps seen are remembered with where they last were, Apple's left out")
let renamed = [MenuBarItem(pid: 80, bundleID: "com.electron.ollama", appName: "Ollama 2", index: 0,
                           frame: CGRect(x: 900, y: 4.5, width: 24, height: 24))]
let updated = remembered(known, seen: renamed, menuBarHeight: bar)
check(updated.first { $0.bundleID == "com.electron.ollama" } == KnownApp(bundleID: "com.electron.ollama", name: "Ollama 2",
      lastPlacement: .menuBar), "a seen app updates its name and placement")
check(updated.contains { $0.bundleID == "com.docker.docker" }, "an app not seen this time is kept in memory")
// Remembered apps whose icon is not listed now: closed, or running with the icon withdrawn by
// macOS once hidden (seen with TheBoringNotch).
check(unseenApps(known, seen: ["com.docker.docker"]).map { $0.name } == ["Ollama"],
      "the unseen apps are the remembered ones whose icon is not listed now")
let docker = known[0]
check(unseenPlacement(docker, running: true) == .drawer,
      "a running app whose icon is no longer listed was hidden by macOS: drawer, though last seen in the bar")
check(unseenPlacement(docker, running: false) == .menuBar, "a closed app keeps where it last was")
check(unseenDrawerApps(known, seen: [], running: [], excluded: []).map { $0.name } == ["Ollama"],
      "closed, the drawer offers the apps last hidden from the bar")
check(unseenDrawerApps(known, seen: [], running: ["com.docker.docker"], excluded: []).map { $0.name }
      == ["Docker Desktop", "Ollama"], "running with its icon withdrawn, an app is in the drawer too")
check(unseenDrawerApps(known, seen: [], running: [], excluded: ["com.electron.ollama"]).isEmpty,
      "an app hidden everywhere stays out of the drawer")
check(unseenDrawerApps(known, seen: ["com.electron.ollama", "com.docker.docker"], running: [], excluded: []).isEmpty,
      "an app whose icon is listed is shown from that icon, not from memory")

// Apps added by hand, for apps whose icon Accessibility cannot see at all.
let withManual = addedByHand(known, bundleID: "com.example.unreadable", name: "Unreadable")
let unreadable = withManual.first { $0.bundleID == "com.example.unreadable" }
check(unreadable == KnownApp(bundleID: "com.example.unreadable", name: "Unreadable", lastPlacement: .menuBar, manual: true),
      "an app added by hand starts in the bar and is marked manual")
check(unseenPlacement(unreadable!, running: true) == .menuBar,
      "a manual app is never seen, so running does not mean hidden: its chosen placement holds")
let movedToDrawer = placed(withManual, bundleID: "com.example.unreadable", at: .drawer)
check(unseenDrawerApps(movedToDrawer, seen: [], running: ["com.example.unreadable"], excluded: []).contains {
  $0.bundleID == "com.example.unreadable" }, "a manual app put in the drawer is offered there")
check(remembered(withManual, seen: [], menuBarHeight: bar).first { $0.bundleID == "com.example.unreadable" }?.isManual == true,
      "remembering keeps the manual mark")
check(forgotten(withManual, bundleID: "com.example.unreadable").contains { $0.bundleID == "com.example.unreadable" } == false,
      "a manual app can be removed")
check(addedByHand(withManual, bundleID: "com.example.unreadable", name: "Unreadable").filter {
  $0.bundleID == "com.example.unreadable" }.count == 1, "adding the same app twice keeps one entry")
check(KnownApp(bundleID: "a", name: "A", lastPlacement: .drawer).isManual == false, "remembered apps are not manual")
let decoded = try? JSONDecoder().decode([KnownApp].self, from: Data(#"[{"bundleID":"a","name":"A","lastPlacement":"drawer"}]"#.utf8))
check(decoded?.first?.isManual == false, "apps saved before manual apps existed still load")

// Labels.
let two = [item(50, "a.b", "Tool", x: 10, index: 0), item(50, "a.b", "Tool", x: 40, index: 1)]
check(label(of: two[1], among: two) == "Tool 2", "an app with several icons gets them numbered")
check(label(of: items[0], among: items) == "Bitwarden", "an app with one icon keeps its plain name")

// Text from other apps, printed to a terminal by --list.
check(printable("Evil\u{1B}]0;pwned\u{07}App") == "Evil]0;pwnedApp", "terminal control characters are stripped")
check(printable("Café Ré\tseau\n") == "Café Réseau", "tabs and newlines go, accents stay")
check(printable("Bitwarden") == "Bitwarden", "a plain name is unchanged")

// The settings page.
check(menuBarSettingsURL.scheme == "x-apple.systempreferences", "the settings link opens System Settings")

// The update check (tests/UpdateCheckTests.swift).
updateCheckTests()
updateControllerTests()

print(failures == 0 ? "all checks passed" : "\(failures) check(s) failed")
exit(failures == 0 ? 0 : 1)
