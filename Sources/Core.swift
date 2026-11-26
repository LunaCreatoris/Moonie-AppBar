// The decisions of Moonie-AppBar, kept free of AppKit and Accessibility calls so they can be
// tested without a screen: which menu bar icons are managed, and which are in the drawer.
import CoreGraphics
import Foundation

/// One menu bar icon of another app, as the Accessibility API lists it.
struct MenuBarItem: Equatable {
  let pid: Int32
  let bundleID: String
  let appName: String
  /// Position of the icon among its app's own menu bar icons.
  let index: Int
  let frame: CGRect
}

enum Placement: String, Equatable, Codable {
  /// Shown in the menu bar.
  case menuBar
  /// Hidden from the menu bar (System Settings > Menu Bar): reachable from the drawer.
  case drawer
}

/// The bundle identifier of Moonie-AppBar itself.
let ownBundleID = "io.lunacreatoris.moonie-appbar"

/// The System Settings page holding the "Allow in the Menu Bar" switches (macOS 26).
let menuBarSettingsURL = URL(string: "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension")!

/// Apple's own menu bar items (Control Center, Spotlight, clock…) have their own settings;
/// only other apps' icons are managed.
func isManaged(bundleID: String) -> Bool {
  !bundleID.isEmpty && !bundleID.hasPrefix("com.apple.") && bundleID != ownBundleID
}

/// Where an icon sits. macOS 26 keeps a hidden icon in the Accessibility tree but moves it out
/// of the menu bar band: above the screen (seen at y = -1), or to a zero size elsewhere. A
/// shown icon lies inside the band, from the top of the screen down to the menu bar height.
/// Coordinates are the Accessibility ones: origin at the top left of the main screen.
func placement(of item: MenuBarItem, menuBarHeight: CGFloat, tolerance: CGFloat = 0.5) -> Placement {
  let frame = item.frame
  guard frame.width > 0, frame.height > 0 else { return .drawer }
  let insideBand = frame.minY >= -tolerance && frame.maxY <= menuBarHeight + tolerance
  return insideBand ? .menuBar : .drawer
}

/// The managed icons, each with its placement, sorted by app name then by position.
func managed(_ items: [MenuBarItem], menuBarHeight: CGFloat) -> [(item: MenuBarItem, placement: Placement)] {
  items
    .filter { isManaged(bundleID: $0.bundleID) }
    .sorted { ($0.appName.localizedLowercase, $0.index) < ($1.appName.localizedLowercase, $1.index) }
    .map { ($0, placement(of: $0, menuBarHeight: menuBarHeight)) }
}

/// The icons the drawer shows: the managed ones hidden from the menu bar, except the apps
/// the user chose to hide everywhere (`excluded`, by bundle identifier).
func drawerItems(_ items: [MenuBarItem], menuBarHeight: CGFloat, excluded: Set<String> = []) -> [MenuBarItem] {
  managed(items, menuBarHeight: menuBarHeight)
    .filter { $0.placement == .drawer && !excluded.contains($0.item.bundleID) }
    .map { $0.item }
}

/// What the user picks for an app in Manage.
enum AppState: Int, CaseIterable {
  case bar, drawer, hidden

  var title: String {
    switch self {
    case .bar: return "In the bar"
    case .drawer: return "In the drawer"
    case .hidden: return "Hidden"
    }
  }
}

/// An app's state: macOS decides bar or not (Allow in the Menu Bar); AppBar decides, among
/// the apps macOS hides, which ones stay out of the drawer too.
func state(placement: Placement, excluded: Bool) -> AppState {
  placement == .menuBar ? .bar : (excluded ? .hidden : .drawer)
}

/// The switch the user must flip in System Settings > Menu Bar, which AppBar cannot do itself.
enum MacOSSwitch: Equatable {
  case switchOn, switchOff
}

/// What picking a state takes: whether AppBar remembers the app as excluded from the drawer,
/// and which macOS switch to flip, if any.
struct Change: Equatable {
  let excluded: Bool
  let macOS: MacOSSwitch?
}

func change(to target: AppState, from current: AppState) -> Change {
  let macOS: MacOSSwitch?
  if current == .bar, target != .bar {
    macOS = .switchOff
  } else if current != .bar, target == .bar {
    macOS = .switchOn
  } else {
    macOS = nil
  }
  return Change(excluded: target == .hidden, macOS: macOS)
}

/// The label of an icon: its app's name, numbered when the app has several icons.
func label(of item: MenuBarItem, among items: [MenuBarItem]) -> String {
  let siblings = items.filter { $0.pid == item.pid }
  return siblings.count > 1 ? "\(item.appName) \(item.index + 1)" : item.appName
}

/// Text from another app made safe for a terminal: control characters (escape sequences,
/// tabs, newlines) are dropped, so a crafted app name cannot drive the terminal.
func printable(_ text: String) -> String {
  String(String.UnicodeScalarView(text.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }))
}

/// An app once seen with a menu bar icon, kept between runs so it stays in Manage and, when it
/// was last hidden from the bar, in the drawer even while closed (a click then launches it).
struct KnownApp: Equatable, Codable {
  let bundleID: String
  let name: String
  let lastPlacement: Placement
  /// Added by hand in Manage: an app whose icon Accessibility cannot see. Optional
  /// so that lists saved before it existed still load.
  var manual: Bool?

  init(bundleID: String, name: String, lastPlacement: Placement, manual: Bool? = nil) {
    self.bundleID = bundleID
    self.name = name
    self.lastPlacement = lastPlacement
    self.manual = manual
  }

  var isManual: Bool { manual == true }
}

/// The remembered apps updated with the managed apps seen now (name and placement refreshed),
/// keeping the ones not seen this time, sorted by name. An app with several icons counts as
/// in the drawer when any of them is.
func remembered(_ known: [KnownApp], seen: [MenuBarItem], menuBarHeight: CGFloat) -> [KnownApp] {
  var byID = Dictionary(known.map { ($0.bundleID, $0) }, uniquingKeysWith: { first, _ in first })
  var seenNow: [String: KnownApp] = [:]
  for (item, placement) in managed(seen, menuBarHeight: menuBarHeight) {
    let previous = seenNow[item.bundleID]
    let merged: Placement = previous?.lastPlacement == .drawer ? .drawer : placement
    seenNow[item.bundleID] = KnownApp(bundleID: item.bundleID, name: item.appName, lastPlacement: merged,
                                      manual: byID[item.bundleID]?.manual)
  }
  byID.merge(seenNow) { _, new in new }
  return byID.values.sorted { ($0.name.localizedLowercase, $0.bundleID) < ($1.name.localizedLowercase, $1.bundleID) }
}

/// The remembered apps whose menu bar icon is not listed now.
func unseenApps(_ known: [KnownApp], seen: Set<String>) -> [KnownApp] {
  known.filter { !seen.contains($0.bundleID) }
}

/// Where an unseen app is. Running, its icon was withdrawn: macOS removes some apps' icons from
/// the Accessibility tree once they are hidden from the menu bar, so it counts as in the drawer.
/// Closed, it keeps where it last was.
func unseenPlacement(_ app: KnownApp, running: Bool) -> Placement {
  // A manual app is never seen at all: its placement is the one chosen in Manage.
  running && !app.isManual ? .drawer : app.lastPlacement
}

/// The list with an app added by hand (once), starting in the menu bar.
func addedByHand(_ known: [KnownApp], bundleID: String, name: String) -> [KnownApp] {
  forgotten(known, bundleID: bundleID) + [KnownApp(bundleID: bundleID, name: name, lastPlacement: .menuBar, manual: true)]
}

/// The list with an app's placement set (for manual apps, whose placement AppBar cannot read).
func placed(_ known: [KnownApp], bundleID: String, at placement: Placement) -> [KnownApp] {
  known.map {
    $0.bundleID == bundleID ? KnownApp(bundleID: $0.bundleID, name: $0.name, lastPlacement: placement, manual: $0.manual) : $0
  }
}

/// The list without an app.
func forgotten(_ known: [KnownApp], bundleID: String) -> [KnownApp] {
  known.filter { $0.bundleID != bundleID }
}

/// The unseen apps the drawer offers (a click opens or launches them): in the drawer by
/// `unseenPlacement`, not hidden everywhere.
func unseenDrawerApps(_ known: [KnownApp], seen: Set<String>, running: Set<String>, excluded: Set<String>) -> [KnownApp] {
  unseenApps(known, seen: seen).filter {
    unseenPlacement($0, running: running.contains($0.bundleID)) == .drawer && !excluded.contains($0.bundleID)
  }
}
