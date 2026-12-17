// The screens of Moonie-AppBar, built from plain data: the app feeds them what it reads from
// the menu bar, and tests/goldens/capture.swift feeds them fixed data to pin them in images.
// Nothing here reads the menu bar or touches the Accessibility API.
import AppKit

/// One app in the drawer. A closed app is drawn dimmed, and a click launches it.
struct DrawerTile {
  let title: String
  let icon: NSImage
  let tooltip: String
  var closed = false
}

/// One app in the Manage list; a closed one is marked as not running, and one added by hand
/// gets a Remove button.
struct ManageRow {
  let title: String
  let icon: NSImage
  let state: AppState
  var running = true
  var manual = false
}

enum Texts {
  static let allowAccessibility = "Allow Moonie-AppBar in System Settings > Privacy & Security > Accessibility."
  static let nothingHidden = "Nothing hidden. Hide icons in System Settings > Menu Bar, or right-click this icon "
    + "and choose Manage…"
  static let noApp = "No app has a menu bar icon."
  static let manageHelp = "In the bar and out of it is macOS's own switch (System Settings > Menu Bar > Allow in the "
    + "Menu Bar): AppBar opens that page when a choice needs it. Drawer or hidden is AppBar's, at once. An app missing "
    + "here (its icon cannot be read) can be added by hand: a click in the drawer then opens the app."

  static func switchNote(_ app: String, on: Bool) -> String {
    "Switch \(printable(app)) \(on ? "on" : "off") under Allow in the Menu Bar, then Refresh."
  }
}

enum Views {
  static func message(_ text: String) -> NSTextField {
    let label = NSTextField(wrappingLabelWithString: text)
    label.preferredMaxLayoutWidth = 260
    label.font = .systemFont(ofSize: 12)
    return label
  }

  /// The drawer's content: four apps per row, each an icon above its name. Returns the view
  /// and its buttons, in the order of `tiles`, for the caller to wire.
  static func drawer(_ tiles: [DrawerTile], target: AnyObject?, action: Selector?) -> (view: NSView, buttons: [NSButton]) {
    let buttons = tiles.map { tile -> NSButton in
      let button = NSButton(title: tile.title, image: tile.icon, target: target, action: action)
      button.imagePosition = .imageAbove
      button.isBordered = false
      // A fixed cell, the icon scaled into its 36-point square: a tall or oversized icon never
      // runs over its name.
      button.imageScaling = .scaleProportionallyDown
      button.image?.size = NSSize(width: 36, height: 36)
      button.font = .systemFont(ofSize: 11)
      button.toolTip = tile.closed ? "Not running: click to open" : tile.tooltip
      if tile.closed { button.alphaValue = 0.45 }
      button.widthAnchor.constraint(equalToConstant: 78).isActive = true
      button.heightAnchor.constraint(equalToConstant: 60).isActive = true
      return button
    }
    let columns = 4
    let rows = stride(from: 0, to: buttons.count, by: columns).map { start -> [NSView] in
      let row: [NSView] = Array(buttons[start..<min(start + columns, buttons.count)])
      return row + Array(repeating: NSGridCell.emptyContentView, count: columns - row.count)
    }
    let grid = NSGridView(views: rows)
    grid.rowSpacing = 8
    grid.columnSpacing = 4
    return (grid, buttons)
  }

  /// The Manage window's content. Returns the view and one choice control per row, in the
  /// order of `rows`, for the caller to wire.
  static func manage(
    _ rows: [ManageRow], trusted: Bool, note: String, target: AnyObject?, pick: Selector?, settings: Selector?,
    refresh: Selector?, add: Selector? = nil, remove: Selector? = nil
  ) -> (view: NSView, pickers: [NSSegmentedControl], removes: [NSButton?]) {
    var pickers: [NSSegmentedControl] = []
    var removes: [NSButton?] = []
    let lines: [[NSView]] = rows.map { row in
      let icon = NSImageView(image: row.icon)
      icon.widthAnchor.constraint(equalToConstant: 24).isActive = true
      icon.heightAnchor.constraint(equalToConstant: 24).isActive = true
      let picker = NSSegmentedControl(
        labels: AppState.allCases.map { $0.title }, trackingMode: .selectOne, target: target, action: pick)
      picker.selectedSegment = row.state.rawValue
      pickers.append(picker)
      let name = NSTextField(labelWithString: row.title)
      var lines: [NSView] = [name]
      if !row.running || row.manual {
        let detail = NSTextField(labelWithString: [row.running ? nil : "not running", row.manual ? "added by hand" : nil]
          .compactMap { $0 }.joined(separator: ", "))
        detail.textColor = .secondaryLabelColor
        detail.font = .systemFont(ofSize: 11)
        lines.append(detail)
      }
      let names = NSStackView(views: lines)
      names.orientation = .vertical
      names.alignment = .leading
      names.spacing = 0
      var removeButton: NSButton?
      if row.manual {
        removeButton = NSButton(title: "Remove", target: target, action: remove)
        removeButton?.controlSize = .small
      }
      removes.append(removeButton)
      return [icon, names, picker, removeButton ?? NSGridCell.emptyContentView]
    }
    let list: NSView = lines.isEmpty ? message(trusted ? Texts.noApp : Texts.allowAccessibility) : NSGridView(views: lines)
    var views: [NSView] = [list, message(Texts.manageHelp)]
    if !note.isEmpty {
      let warning = message(note)
      warning.textColor = .systemOrange
      views.append(warning)
    }
    views.append(NSButton(title: "Open the macOS setting", target: target, action: settings))
    views.append(NSButton(title: "Add an app…", target: target, action: add))
    views.append(NSButton(title: "Refresh", target: target, action: refresh))
    let stack = NSStackView(views: views)
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 14
    stack.edgeInsets = NSEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
    return (stack, pickers, removes)
  }

  /// A small question or answer of AppBar's own (first-run question, Check now result): a bold title, an
  /// optional text, and its buttons on the right, the first one the default (Return) and the last one, when there
  /// are several, the cancel one (Escape). Drawn by AppBar itself rather than by NSAlert so the goldens can pin it
  /// (decision register). Returns the view and its buttons, in the order of `buttons`.
  static func dialog(title: String, text: String?, buttons: [String], target: AnyObject?, action: Selector?)
    -> (view: NSView, buttons: [NSButton])
  {
    let heading = NSTextField(wrappingLabelWithString: title)
    heading.preferredMaxLayoutWidth = 320
    heading.font = .boldSystemFont(ofSize: 13)
    var lines: [NSView] = [heading]
    if let text {
      let body = message(text)
      body.preferredMaxLayoutWidth = 320
      lines.append(body)
    }
    let controls = buttons.enumerated().map { index, title -> NSButton in
      let button = NSButton(title: title, target: target, action: action)
      button.tag = index
      if index == 0 { button.keyEquivalent = "\r" } else if index == buttons.count - 1 { button.keyEquivalent = "\u{1b}" }
      return button
    }
    // The default button on the right, as macOS places it.
    let row = NSStackView()
    row.setViews(Array(controls.reversed()), in: .trailing)
    row.orientation = .horizontal
    row.spacing = 8
    let stack = NSStackView(views: lines + [row])
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 10
    stack.edgeInsets = NSEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
    stack.widthAnchor.constraint(equalToConstant: 352).isActive = true
    // The row spans the whole width, its buttons gathered on the right.
    row.leadingAnchor.constraint(equalTo: stack.leadingAnchor, constant: 16).isActive = true
    row.trailingAnchor.constraint(equalTo: stack.trailingAnchor, constant: -16).isActive = true
    return (stack, controls)
  }

  /// The drawer's content with the quiet update sign above it: one link-coloured line that opens the release
  /// page. Returns the view and the line's button, for the caller to wire.
  static func withUpdateLine(_ content: NSView, version: String, target: AnyObject?, action: Selector?)
    -> (view: NSView, button: NSButton)
  {
    let line = NSButton(title: UpdateTexts.updateLine(version), target: target, action: action)
    line.isBordered = false
    line.font = .systemFont(ofSize: 12)
    line.contentTintColor = .linkColor
    line.attributedTitle = NSAttributedString(
      string: UpdateTexts.updateLine(version),
      attributes: [.foregroundColor: NSColor.linkColor, .font: NSFont.systemFont(ofSize: 12)])
    let stack = NSStackView(views: [line, content])
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 8
    return (stack, line)
  }
}
