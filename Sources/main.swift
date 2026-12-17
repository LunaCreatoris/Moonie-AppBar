// Moonie-AppBar: one icon in the menu bar opens a drawer holding the apps hidden from the
// menu bar (System Settings > Menu Bar > Allow in the Menu Bar). A click in the drawer runs
// that app's own menu bar action. Right-click: Manage… (each app in the bar, in the drawer or
// hidden everywhere, with a link to the macOS setting), the opt-in update check, and Quit.
//
//   moonie-appbar           run (Accessibility permission asked on first launch)
//   moonie-appbar --list    print every managed icon with where it is, then exit
import AppKit

if CommandLine.arguments.dropFirst().first == "--list" {
  guard Scanner.isTrusted(prompt: false) else {
    print("Accessibility not granted: allow Moonie-AppBar in System Settings > Privacy & Security > Accessibility.")
    exit(1)
  }
  let scanned = Scanner.items().map { $0.item }
  let excluded = Exclusions.load()
  for (item, placement) in managed(scanned, menuBarHeight: Scanner.menuBarHeight()) {
    let name = printable(label(of: item, among: scanned))
    let current = state(placement: placement, excluded: excluded.contains(item.bundleID))
    print("\(current.title.padding(toLength: 14, withPad: " ", startingAt: 0)) \(name)  [\(printable(item.bundleID))]")
  }
  exit(0)
}

final class AppDelegate: NSObject, NSApplicationDelegate {
  private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  private var drawer: NSPanel?
  private var outsideClicks: Any?
  private var manageWindow: NSWindow?
  private let updates = Updates()

  func applicationDidFinishLaunching(_ notification: Notification) {
    _ = Scanner.isTrusted(prompt: true)
    if let button = statusItem.button {
      button.image = NSImage(systemSymbolName: "chevron.down.circle", accessibilityDescription: "Moonie-AppBar")
      button.target = self
      button.action = #selector(clicked)
      button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }
    // Independent of Accessibility: the system prompt above does not wait, and neither does this question.
    DispatchQueue.main.async { self.updates.start() }
  }

  @objc private func clicked() {
    if NSApp.currentEvent?.type == .rightMouseUp { showMenu() } else { toggleDrawer() }
  }

  private func showMenu() {
    let menu = NSMenu()
    if let update = updates.available {
      menu.addItem(withTitle: UpdateTexts.updateLine(update.version), action: #selector(openRelease),
                   keyEquivalent: "").target = self
      menu.addItem(.separator())
    }
    menu.addItem(withTitle: "Manage…", action: #selector(openManage), keyEquivalent: "").target = self
    menu.addItem(.separator())
    let automatic = menu.addItem(withTitle: UpdateTexts.automaticSwitch, action: #selector(toggleAutomaticCheck),
                                 keyEquivalent: "")
    automatic.target = self
    automatic.state = updates.enabled ? .on : .off
    menu.addItem(withTitle: UpdateTexts.checkNow, action: #selector(checkNow), keyEquivalent: "").target = self
    menu.addItem(.separator())
    menu.addItem(withTitle: "Quit Moonie-AppBar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    statusItem.menu = menu
    statusItem.button?.performClick(nil)
    statusItem.menu = nil
  }

  // MARK: Updates

  @objc private func openRelease() {
    closeDrawer()
    if let update = updates.available { NSWorkspace.shared.open(update.page) }
  }

  @objc private func toggleAutomaticCheck() {
    updates.setEnabled(!updates.enabled)
  }

  @objc private func checkNow() {
    closeDrawer()
    updates.checkNow()
  }

  // MARK: Drawer

  private func toggleDrawer() {
    if drawer != nil { closeDrawer() } else { openDrawer() }
  }

  /// Reads the menu bar off the main thread (other apps may be slow to answer), then shows.
  private func openDrawer() {
    guard Scanner.isTrusted(prompt: false) else { return showDrawer(Views.message(Texts.allowAccessibility)) }
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let scanned = Scanner.items()
      DispatchQueue.main.async {
        guard let self else { return }
        let all = scanned.map { $0.item }
        let height = Scanner.menuBarHeight()
        let excluded = Exclusions.load()
        let known = KnownApps.update(seen: all, menuBarHeight: height)
        let hidden = drawerItems(all, menuBarHeight: height, excluded: excluded)
        let running = KnownApps.runningBundleIDs()
        let closed = unseenDrawerApps(known, seen: Set(all.map { $0.bundleID }), running: running, excluded: excluded)
          .filter { KnownApps.url(of: $0) != nil }
        guard !hidden.isEmpty || !closed.isEmpty else { return self.showDrawer(Views.message(Texts.nothingHidden)) }
        let tiles = hidden.map {
          DrawerTile(title: label(of: $0, among: all), icon: Scanner.icon(for: $0.pid), tooltip: $0.bundleID)
        } + closed.map {
          DrawerTile(title: $0.name, icon: KnownApps.icon(of: $0), tooltip: $0.bundleID,
                     closed: !running.contains($0.bundleID))
        }
        let (view, buttons) = Views.drawer(tiles, target: self, action: #selector(self.pressed(_:)))
        for (button, item) in zip(buttons, hidden) {
          if let element = scanned.first(where: { $0.item == item })?.element {
            self.pendingTargets[ObjectIdentifier(button)] = element
          }
        }
        for (button, app) in zip(buttons.dropFirst(hidden.count), closed) {
          self.pendingLaunches[ObjectIdentifier(button)] = app.bundleID
        }
        self.showDrawer(view)
      }
    }
  }

  private func showDrawer(_ shown: NSView) {
    var content = shown
    if let update = updates.available {
      content = Views.withUpdateLine(shown, version: update.version, target: self, action: #selector(openRelease)).view
    }
    elements = pendingTargets
    pendingTargets.removeAll()
    launches = pendingLaunches
    pendingLaunches.removeAll()
    let panel = NSPanel(
      contentRect: NSRect(origin: .zero, size: content.fittingSize),
      styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
    let box = NSVisualEffectView()
    box.material = .menu
    box.state = .active
    box.wantsLayer = true
    box.layer?.cornerRadius = 10
    box.addSubview(content)
    content.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      content.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 10),
      content.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -10),
      content.topAnchor.constraint(equalTo: box.topAnchor, constant: 10),
      content.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -10),
    ])
    panel.contentView = box
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = true
    panel.level = .popUpMenu
    panel.setContentSize(box.fittingSize)
    if let anchor = statusItem.button?.window?.frame {
      // Slide down from under the icon, kept on screen.
      let size = panel.frame.size
      let screen = statusItem.button?.window?.screen?.visibleFrame ?? .infinite
      let x = min(max(anchor.midX - size.width / 2, screen.minX + 4), screen.maxX - size.width - 4)
      panel.setFrameOrigin(NSPoint(x: x, y: anchor.minY - size.height - 4))
    }
    panel.alphaValue = 0
    panel.orderFrontRegardless()
    NSAnimationContext.runAnimationGroup { $0.duration = 0.12; panel.animator().alphaValue = 1 }
    drawer = panel
    outsideClicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
      self?.closeDrawer()
    }
  }

  private func closeDrawer() {
    if let outsideClicks { NSEvent.removeMonitor(outsideClicks) }
    outsideClicks = nil
    drawer?.orderOut(nil)
    drawer = nil
    // Closed with or without a click: the targets of this opening are no longer needed.
    elements.removeAll()
    launches.removeAll()
  }

  /// Which Accessibility element each drawer button clicks; reset at every opening.
  private var elements: [ObjectIdentifier: AXUIElement] = [:]
  /// Targets of the grid being built, moved into `elements` once the drawer shows.
  private var pendingTargets: [ObjectIdentifier: AXUIElement] = [:]

  /// The app each drawer button without a listed icon opens (launched when closed, asked to
  /// reopen when running), by bundle identifier.
  private var launches: [ObjectIdentifier: String] = [:]
  private var pendingLaunches: [ObjectIdentifier: String] = [:]

  @objc private func pressed(_ sender: NSButton) {
    let element = elements[ObjectIdentifier(sender)]
    let launch = launches[ObjectIdentifier(sender)]
    closeDrawer()
    if let element { Scanner.press(element) }
    if let launch, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: launch) {
      NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
  }

  // MARK: Manage window

  /// The app each Manage choice control belongs to, and its state when the window was built.
  private var choices: [ObjectIdentifier: (bundleID: String, name: String, current: AppState, manual: Bool)] = [:]
  /// The manual app each Remove button forgets.
  private var removals: [ObjectIdentifier: String] = [:]
  private var manageNote = ""

  @objc private func openManage() {
    closeDrawer()
    choices.removeAll()
    removals.removeAll()
    let scanned = Scanner.items().map { $0.item }
    let height = Scanner.menuBarHeight()
    let excluded = Exclusions.load()
    let known = KnownApps.update(seen: scanned, menuBarHeight: height)
    var entries: [(bundleID: String, name: String, row: ManageRow)] = managed(scanned, menuBarHeight: height).map { entry in
      let row = ManageRow(title: label(of: entry.item, among: scanned), icon: Scanner.icon(for: entry.item.pid),
                          state: state(placement: entry.placement, excluded: excluded.contains(entry.item.bundleID)))
      return (entry.item.bundleID, entry.item.appName, row)
    }
    let running = KnownApps.runningBundleIDs()
    for app in unseenApps(known, seen: Set(scanned.map { $0.bundleID })) where KnownApps.url(of: app) != nil {
      let isRunning = running.contains(app.bundleID)
      let row = ManageRow(title: app.name, icon: KnownApps.icon(of: app),
                          state: state(placement: unseenPlacement(app, running: isRunning),
                                       excluded: excluded.contains(app.bundleID)),
                          running: isRunning, manual: app.isManual)
      entries.append((app.bundleID, app.name, row))
    }
    let (stack, pickers, removes) = Views.manage(
      entries.map { $0.row }, trusted: Scanner.isTrusted(prompt: false), note: manageNote, target: self,
      pick: #selector(picked(_:)), settings: #selector(openSettings), refresh: #selector(openManage),
      add: #selector(addApp), remove: #selector(removeApp(_:)))
    for (picker, entry) in zip(pickers, entries) {
      choices[ObjectIdentifier(picker)] = (entry.bundleID, entry.name, entry.row.state, entry.row.manual)
    }
    for (button, entry) in zip(removes, entries) {
      if let button { removals[ObjectIdentifier(button)] = entry.bundleID }
    }
    let window = manageWindow ?? NSWindow(
      contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
    window.title = "Moonie-AppBar"
    window.isReleasedWhenClosed = false
    window.contentView = stack
    window.setContentSize(stack.fittingSize)
    if manageWindow == nil { window.center() }
    manageWindow = window
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }

  @objc private func picked(_ sender: NSSegmentedControl) {
    guard let choice = choices[ObjectIdentifier(sender)], let target = AppState(rawValue: sender.selectedSegment)
    else { return }
    let needed = change(to: target, from: choice.current)
    Exclusions.set(choice.bundleID, excluded: needed.excluded)
    if choice.manual {
      // AppBar cannot read where a manual app is: the choice made here is what it goes by.
      KnownApps.save(placed(KnownApps.load(), bundleID: choice.bundleID, at: target == .bar ? .menuBar : .drawer))
    }
    switch needed.macOS {
    case .switchOff?:
      manageNote = Texts.switchNote(choice.name, on: false)
      openSettings()
    case .switchOn?:
      manageNote = Texts.switchNote(choice.name, on: true)
      openSettings()
    case nil:
      manageNote = ""
    }
    openManage()
  }

  /// Adds an app by hand, for one whose menu bar icon Accessibility cannot see.
  @objc private func addApp() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.application]
    panel.directoryURL = URL(fileURLWithPath: "/Applications")
    panel.allowsMultipleSelection = false
    panel.prompt = "Add"
    NSApp.activate(ignoringOtherApps: true)
    guard panel.runModal() == .OK, let url = panel.url, let bundle = Bundle(url: url), let bundleID = bundle.bundleIdentifier,
      isManaged(bundleID: bundleID)
    else { return }
    let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    KnownApps.save(addedByHand(KnownApps.load(), bundleID: bundleID, name: name))
    openManage()
  }

  @objc private func removeApp(_ sender: NSButton) {
    guard let bundleID = removals[ObjectIdentifier(sender)] else { return }
    KnownApps.save(forgotten(KnownApps.load(), bundleID: bundleID))
    Exclusions.set(bundleID, excluded: false)
    openManage()
  }

  @objc private func openSettings() {
    NSWorkspace.shared.open(menuBarSettingsURL)
  }
}

/// The opt-in update check: the first-run question, the stored answer, the checks (at launch, then at most once
/// a day, or Check now), the sign of an available update, and the small window that shows a question or a result.
/// The decisions are in Sources/UpdateCheck.swift.
final class Updates: NSObject, NSWindowDelegate {
  private let defaults = UserDefaults.standard
  private let fetcher: ReleaseFetching = URLSessionReleaseFetcher()
  private let running = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
  private var timer: Timer?
  private var window: NSWindow?
  /// What the window shows; nil once it is closed.
  private var shown: UpdateWindowContent?
  /// What the window's buttons do, by tag; nil once answered.
  private var answers: [() -> Void] = []
  /// Called when the window is closed without a button (the first-run question counts that as Do not check).
  private var onClose: (() -> Void)?
  private(set) var available: AvailableUpdate?

  var asked: Bool { defaults.bool(forKey: UpdateDefaultsKey.asked) }
  var enabled: Bool { defaults.bool(forKey: UpdateDefaultsKey.enabled) }
  private var lastCheck: Date? { defaults.object(forKey: UpdateDefaultsKey.lastCheck) as? Date }

  func start() {
    // Hourly tick; shouldCheck lets at most one automatic check through every 24 hours.
    timer = Timer.scheduledTimer(withTimeInterval: 60 * 60, repeats: true) { [weak self] _ in self?.automatic(.periodic) }
    if needsFirstRunQuestion(asked: asked) { askFirstRun() } else { automatic(.launch) }
  }

  func setEnabled(_ on: Bool) {
    if bringQuestionToFront() { return }
    defaults.set(true, forKey: UpdateDefaultsKey.asked)
    defaults.set(on, forKey: UpdateDefaultsKey.enabled)
    if on { automatic(.periodic) }
  }

  func checkNow() {
    if bringQuestionToFront() { return }
    run(.manual) { [weak self] result in self?.showResult(result) }
  }

  /// While the first-run question is open, brings it to front and says so: the menu waits for its answer.
  private func bringQuestionToFront() -> Bool {
    guard questionBlocksMenu(shown: shown), let window else { return false }
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
    return true
  }

  private func automatic(_ trigger: CheckTrigger) {
    run(trigger) { _ in }
  }

  private func run(_ trigger: CheckTrigger, then done: @escaping (UpdateResult) -> Void) {
    guard shouldCheck(trigger, asked: asked, enabled: enabled, lastCheck: lastCheck, now: Date()) else { return }
    defaults.set(Date(), forKey: UpdateDefaultsKey.lastCheck)
    checkForUpdate(fetcher: fetcher, running: running) { [weak self] result in
      DispatchQueue.main.async {
        guard let self else { return }
        self.available = availableUpdate(after: result, previous: self.available)
        done(result)
      }
    }
  }

  private func askFirstRun() {
    present(.firstRunQuestion, title: UpdateTexts.questionTitle, text: UpdateTexts.questionBody,
            buttons: [UpdateTexts.checkAutomatically, UpdateTexts.doNotCheck],
            answers: [{ [weak self] in self?.answerFirstRun(.checkAutomatically) },
                      { [weak self] in self?.answerFirstRun(.doNotCheck) }],
            onClose: { [weak self] in self?.answerFirstRun(.closed) })
  }

  private func answerFirstRun(_ answer: FirstRunAnswer) {
    defaults.set(true, forKey: UpdateDefaultsKey.asked)
    defaults.set(firstRunEnables(answer), forKey: UpdateDefaultsKey.enabled)
    automatic(.launch)
  }

  private func showResult(_ result: UpdateResult) {
    if case let .available(_, page) = result {
      present(.result, title: UpdateTexts.manualResult(result), text: nil, buttons: [UpdateTexts.showRelease, UpdateTexts.ok],
              answers: [{ NSWorkspace.shared.open(page) }, {}], onClose: nil)
    } else {
      present(.result, title: UpdateTexts.manualResult(result), text: nil, buttons: [UpdateTexts.ok], answers: [{}],
              onClose: nil)
    }
  }

  private func present(_ content: UpdateWindowContent, title: String, text: String?, buttons: [String],
                       answers: [() -> Void], onClose: (() -> Void)?) {
    let (view, _) = Views.dialog(title: title, text: text, buttons: buttons, target: self, action: #selector(answered(_:)))
    window?.delegate = nil
    window?.close()
    let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
    window.title = "Moonie-AppBar"
    window.isReleasedWhenClosed = false
    window.contentView = view
    window.setContentSize(view.fittingSize)
    window.center()
    window.delegate = self
    self.window = window
    self.shown = content
    self.answers = answers
    self.onClose = onClose
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }

  @objc private func answered(_ sender: NSButton) {
    let answer = answers.indices.contains(sender.tag) ? answers[sender.tag] : nil
    answers = []
    onClose = nil
    shown = nil
    window?.close()
    answer?()
  }

  func windowWillClose(_ notification: Notification) {
    let closed = onClose
    onClose = nil
    answers = []
    window = nil
    shown = nil
    closed?()
  }
}

/// The apps the user hid everywhere (out of the drawer too), by bundle identifier, in
/// AppBar's own preferences.
enum Exclusions {
  private static let key = "excludedApps"

  static func load() -> Set<String> {
    Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
  }

  static func set(_ bundleID: String, excluded: Bool) {
    var apps = load()
    if excluded { apps.insert(bundleID) } else { apps.remove(bundleID) }
    UserDefaults.standard.set(apps.sorted(), forKey: key)
  }
}

/// The apps seen with a menu bar icon, kept in AppBar's own preferences between runs.
enum KnownApps {
  private static let key = "knownApps"

  static func load() -> [KnownApp] {
    guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
    return (try? JSONDecoder().decode([KnownApp].self, from: data)) ?? []
  }

  static func save(_ known: [KnownApp]) {
    if let data = try? JSONEncoder().encode(known) { UserDefaults.standard.set(data, forKey: key) }
  }

  /// Remembers what was just seen and returns the whole list.
  static func update(seen: [MenuBarItem], menuBarHeight: CGFloat) -> [KnownApp] {
    let known = remembered(load(), seen: seen, menuBarHeight: menuBarHeight)
    save(known)
    return known
  }

  /// The apps running now, by bundle identifier (whether or not their icon is listed).
  static func runningBundleIDs() -> Set<String> {
    Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier })
  }

  /// Where the app is installed; nil once it has been removed, which hides it from AppBar.
  static func url(of app: KnownApp) -> URL? {
    NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID)
  }

  static func icon(of app: KnownApp) -> NSImage {
    url(of: app).map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSWorkspace.shared.icon(for: .applicationBundle)
  }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
