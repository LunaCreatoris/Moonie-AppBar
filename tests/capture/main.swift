// Draws every screen of Moonie-AppBar with fixed data and writes one PNG per screen and theme
// into the folder given as argument (`just goldens`, `just goldens-check`). Built with
// Sources/Core.swift and Sources/Views.swift only: no menu bar reading, no Accessibility, so
// the images depend on nothing but the code and the macOS version (decision register).
import AppKit

_ = NSApplication.shared

guard CommandLine.arguments.count == 2 else {
  FileHandle.standardError.write("usage: capture <output folder>\n".data(using: .utf8)!)
  exit(2)
}
let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

/// The fixture apps: neutral names and Apple's own system symbols, so no real app is needed.
let fixtures: [(String, String)] = [
  ("Passwords", "lock.shield"), ("Tunnel", "network"), ("Music", "music.note"), ("Containers", "shippingbox"),
  ("Notes", "note.text"), ("Backup", "externaldrive"), ("Clipboard", "doc.on.clipboard"), ("Weather", "cloud.sun"),
  ("Timer", "timer"), ("Mail", "envelope"),
]

/// A symbol drawn at a real size: real app icons are bitmaps that take the size the views ask
/// for, while a symbol keeps its own point size unless configured.
func icon(_ symbol: String) -> NSImage {
  let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage()
  return image.withSymbolConfiguration(.init(pointSize: 22, weight: .regular)) ?? image
}

func tiles(_ count: Int) -> [DrawerTile] {
  fixtures.prefix(count).map { DrawerTile(title: $0.0, icon: icon($0.1), tooltip: "com.example.\($0.0.lowercased())") }
}

let states: [AppState] = [.bar, .drawer, .hidden, .drawer, .bar]
func rows(_ count: Int) -> [ManageRow] {
  fixtures.prefix(count).enumerated().map { ManageRow(title: $1.0, icon: icon($1.1), state: states[$0 % states.count]) }
}

/// A plain background standing in for the drawer's blurred material, which has nothing behind
/// it to blur when drawn off screen.
final class Background: NSView {
  override func draw(_ dirtyRect: NSRect) {
    NSColor.windowBackgroundColor.setFill()
    dirtyRect.fill()
  }
}

func render(_ content: NSView, named name: String) {
  for (theme, appearanceName) in [("light", NSAppearance.Name.aqua), ("dark", NSAppearance.Name.darkAqua)] {
    let appearance = NSAppearance(named: appearanceName)!
    let box = Background()
    box.appearance = appearance
    box.addSubview(content)
    content.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      content.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 10),
      content.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -10),
      content.topAnchor.constraint(equalTo: box.topAnchor, constant: 10),
      content.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -10),
    ])
    box.layoutSubtreeIfNeeded()
    let size = NSSize(width: ceil(box.fittingSize.width), height: ceil(box.fittingSize.height))
    box.frame = NSRect(origin: .zero, size: size)
    box.layoutSubtreeIfNeeded()
    let scale = 2
    guard let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale, pixelsHigh: Int(size.height) * scale,
      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)
    else { fatalError("cannot allocate \(name)") }
    rep.size = size
    appearance.performAsCurrentDrawingAppearance { box.cacheDisplay(in: box.bounds, to: rep) }
    guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("cannot encode \(name)") }
    try! png.write(to: output.appendingPathComponent("\(name)-\(theme).png"))
    content.removeFromSuperview()
  }
}

// Every screen and state. Adding a screen means adding its line here.
render(Views.drawer(tiles(3), target: nil, action: nil).view, named: "drawer-few")
render(Views.drawer(tiles(10), target: nil, action: nil).view, named: "drawer-many")
render(Views.drawer(tiles(2) + [DrawerTile(title: "Timer", icon: icon("timer"), tooltip: "com.example.timer",
                                            closed: true)], target: nil, action: nil).view, named: "drawer-with-closed")
render(Views.message(Texts.nothingHidden), named: "drawer-empty")
render(Views.message(Texts.allowAccessibility), named: "drawer-no-permission")
render(Views.manage(rows(5), trusted: true, note: "", target: nil, pick: nil, settings: nil, refresh: nil).view,
       named: "manage-list")
render(Views.manage(rows(5), trusted: true, note: Texts.switchNote("Tunnel", on: false), target: nil, pick: nil,
                    settings: nil, refresh: nil).view, named: "manage-switch-note")
render(Views.manage(rows(3) + [ManageRow(title: "Timer", icon: icon("timer"), state: .drawer, running: false)],
                    trusted: true, note: "", target: nil, pick: nil, settings: nil, refresh: nil).view,
       named: "manage-with-closed")
render(Views.manage(rows(2) + [ManageRow(title: "Weather", icon: icon("cloud.sun"), state: .drawer, manual: true),
                                ManageRow(title: "Mail", icon: icon("envelope"), state: .bar, running: false, manual: true)],
                    trusted: true, note: "", target: nil, pick: nil, settings: nil, refresh: nil).view,
       named: "manage-added-by-hand")
render(Views.manage([], trusted: true, note: "", target: nil, pick: nil, settings: nil, refresh: nil).view,
       named: "manage-empty")
render(Views.manage([], trusted: false, note: "", target: nil, pick: nil, settings: nil, refresh: nil).view,
       named: "manage-no-permission")

// The opt-in update check: the first-run question, each Check now result, and the quiet sign at the top of the
// drawer. The right-click menu (switch on or off, the sign as a menu item) is a native NSMenu, drawn by macOS in
// its own window and not capturable off screen, like the rest of that menu (decision register).
let fixturePage = URL(string: "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v9.9.9")!
render(Views.dialog(title: UpdateTexts.questionTitle, text: UpdateTexts.questionBody,
                    buttons: [UpdateTexts.checkAutomatically, UpdateTexts.doNotCheck], target: nil, action: nil).view,
       named: "update-first-run")
render(Views.dialog(title: UpdateTexts.manualResult(.available(version: "9.9.9", page: fixturePage)), text: nil,
                    buttons: [UpdateTexts.showRelease, UpdateTexts.ok], target: nil, action: nil).view,
       named: "update-check-available")
render(Views.dialog(title: UpdateTexts.manualResult(.upToDate), text: nil, buttons: [UpdateTexts.ok], target: nil,
                    action: nil).view, named: "update-check-latest")
render(Views.dialog(title: UpdateTexts.manualResult(.failed), text: nil, buttons: [UpdateTexts.ok], target: nil,
                    action: nil).view, named: "update-check-failed")
render(Views.withUpdateLine(Views.drawer(tiles(3), target: nil, action: nil).view, version: "9.9.9", target: nil,
                            action: nil).view, named: "drawer-update-available")
render(Views.withUpdateLine(Views.message(Texts.nothingHidden), version: "9.9.9", target: nil, action: nil).view,
       named: "drawer-empty-update-available")
