// Reads the menu bar of the other apps through the Accessibility API, and clicks an icon
// for real.
import AppKit
import ApplicationServices

/// An icon together with its Accessibility element, which a click goes through.
struct ScannedItem {
  let item: MenuBarItem
  let element: AXUIElement
}

/// How long another app may take to answer one question. Set on every element, since the
/// timeout belongs to the element it is set on: a slow or hostile app must not freeze AppBar.
private let messagingTimeout: Float = 0.25

private func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
  var value: CFTypeRef?
  return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
}

/// The values come from other processes: their types are checked, never assumed.
private func element(_ value: CFTypeRef?) -> AXUIElement? {
  guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
  let found = value as! AXUIElement  // the type is checked above
  AXUIElementSetMessagingTimeout(found, messagingTimeout)
  return found
}

private func axValue(_ value: CFTypeRef?, _ type: AXValueType) -> AXValue? {
  guard let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
  let found = value as! AXValue  // the type is checked above
  return AXValueGetType(found) == type ? found : nil
}

private func frame(of icon: AXUIElement) -> CGRect {
  var origin = CGPoint.zero
  var size = CGSize.zero
  if let value = axValue(attribute(icon, kAXPositionAttribute), .cgPoint) { AXValueGetValue(value, .cgPoint, &origin) }
  if let value = axValue(attribute(icon, kAXSizeAttribute), .cgSize) { AXValueGetValue(value, .cgSize, &size) }
  return CGRect(origin: origin, size: size)
}

enum Scanner {
  /// True once the user has allowed AppBar in Privacy & Security > Accessibility; asks once when not.
  static func isTrusted(prompt: Bool) -> Bool {
    let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
    return AXIsProcessTrustedWithOptions([key: prompt] as CFDictionary)
  }

  /// Every menu bar icon of the running apps (Apple's included; Core decides what is managed).
  static func items() -> [ScannedItem] {
    var found: [ScannedItem] = []
    for app in NSWorkspace.shared.runningApplications {
      let application = AXUIElementCreateApplication(app.processIdentifier)
      AXUIElementSetMessagingTimeout(application, messagingTimeout)
      guard let bar = element(attribute(application, "AXExtrasMenuBar")),
        let children = attribute(bar, kAXChildrenAttribute), CFGetTypeID(children) == CFArrayGetTypeID()
      else { continue }
      let icons = (children as! [CFTypeRef]).compactMap { element($0) }  // the array type is checked above
      for (index, icon) in icons.enumerated() {
        let item = MenuBarItem(
          pid: app.processIdentifier, bundleID: app.bundleIdentifier ?? "",
          appName: app.localizedName ?? app.bundleIdentifier ?? "?", index: index, frame: frame(of: icon))
        found.append(ScannedItem(item: item, element: icon))
      }
    }
    return found
  }

  /// The real height of the menu bar on the main screen (33 points on a notched screen, where
  /// NSStatusBar.thickness still says 22): the gap above the screen's visible frame.
  static func menuBarHeight() -> CGFloat {
    guard let screen = NSScreen.screens.first else { return NSStatusBar.system.thickness }
    let height = screen.frame.maxY - screen.visibleFrame.maxY
    return height > 0 ? height : NSStatusBar.system.thickness
  }

  /// Clicks the icon the way a mouse click would: its own menu or action runs. Sent off the
  /// main thread and without waiting, since the call only returns once the menu closes.
  static func press(_ element: AXUIElement) {
    DispatchQueue.global(qos: .userInitiated).async {
      _ = AXUIElementPerformAction(element, kAXPressAction as CFString)
    }
  }

  /// The app's own icon, which macOS hands out freely (the live menu bar icon would need a
  /// screen capture).
  static func icon(for pid: Int32) -> NSImage {
    NSRunningApplication(processIdentifier: pid)?.icon ?? NSWorkspace.shared.icon(for: .applicationBundle)
  }
}
