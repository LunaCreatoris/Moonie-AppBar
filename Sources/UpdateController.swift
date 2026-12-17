// The glue of the update check, kept free of AppKit so it can be tested: what start, the hourly tick, the switch,
// Check now and the first-run question do to the stored answer and to the requests. The window itself is AppKit's
// (Updates in Sources/main.swift), behind UpdateWindowShowing; the decisions are in Sources/UpdateCheck.swift.
import Foundation

/// What shows the small update window: AppKit in the app, a recorder in the tests.
protocol UpdateWindowShowing: AnyObject {
  /// Shows the first-run question, or a Check now result, in place of any window already open.
  func show(_ content: UpdateWindowContent, result: UpdateResult?)
  /// Brings the open window to front.
  func bringToFront()
}

/// Starts the hourly tick on the main run loop. The tolerance lets the system group its wake-ups; the common modes
/// let it fire while a menu or a window is being tracked, which the default mode alone would hold back.
func scheduleHourlyTick(_ tick: @escaping () -> Void) -> Timer {
  let timer = Timer(timeInterval: hourlyTickInterval, repeats: true) { _ in tick() }
  timer.tolerance = hourlyTickTolerance
  RunLoop.main.add(timer, forMode: .common)
  return timer
}

final class UpdateController {
  private let defaults: UserDefaults
  private let fetcher: ReleaseFetching
  private let running: String
  private let now: () -> Date
  /// Runs the fetcher's answer on the main thread (at once in the tests).
  private let onMain: (@escaping () -> Void) -> Void
  weak var window: UpdateWindowShowing?
  /// What the window shows; nil once it is closed.
  private(set) var shown: UpdateWindowContent?
  private(set) var available: AvailableUpdate?

  init(defaults: UserDefaults, fetcher: ReleaseFetching, running: String, now: @escaping () -> Date = { Date() },
       onMain: @escaping (@escaping () -> Void) -> Void = { DispatchQueue.main.async(execute: $0) }) {
    self.defaults = defaults
    self.fetcher = fetcher
    self.running = running
    self.now = now
    self.onMain = onMain
  }

  var asked: Bool { defaults.bool(forKey: UpdateDefaultsKey.asked) }
  var enabled: Bool { defaults.bool(forKey: UpdateDefaultsKey.enabled) }
  private var lastCheck: Date? { defaults.object(forKey: UpdateDefaultsKey.lastCheck) as? Date }
  private var lastAttempt: Date? { defaults.object(forKey: UpdateDefaultsKey.lastAttempt) as? Date }

  /// At launch: the first-run question until it is answered, else the launch check. Showing the question stores
  /// nothing, so quitting while it is open asks it again at the next launch.
  func start() {
    if needsFirstRunQuestion(asked: asked) { show(.firstRunQuestion, result: nil) } else { automatic(.launch) }
  }

  /// The hourly tick; the schedule decides whether it checks.
  func tick() { automatic(.periodic) }

  func setEnabled(_ on: Bool) {
    if bringQuestionToFront() { return }
    defaults.set(true, forKey: UpdateDefaultsKey.asked)
    defaults.set(on, forKey: UpdateDefaultsKey.enabled)
    if on { automatic(.periodic) }
  }

  func checkNow() {
    if bringQuestionToFront() { return }
    run(.manual) { [weak self] result in self?.show(.result, result: result) }
  }

  /// A button of the first-run question.
  func answerFirstRun(_ answer: FirstRunAnswer) {
    shown = nil
    defaults.set(true, forKey: UpdateDefaultsKey.asked)
    defaults.set(firstRunEnables(answer), forKey: UpdateDefaultsKey.enabled)
    automatic(.launch)
  }

  /// The window closed: without an answer, the first-run question counts as Do not check.
  func windowClosed() {
    if shown == .firstRunQuestion { return answerFirstRun(.closed) }
    shown = nil
  }

  /// While the first-run question is open, brings it to front and says so: the menu waits for its answer.
  private func bringQuestionToFront() -> Bool {
    guard questionBlocksMenu(shown: shown) else { return false }
    window?.bringToFront()
    return true
  }

  private func show(_ content: UpdateWindowContent, result: UpdateResult?) {
    shown = content
    window?.show(content, result: result)
  }

  private func automatic(_ trigger: CheckTrigger) {
    run(trigger) { _ in }
  }

  private func run(_ trigger: CheckTrigger, then done: @escaping (UpdateResult) -> Void) {
    guard shouldCheck(trigger, asked: asked, enabled: enabled, lastAnswer: lastCheck, lastAttempt: lastAttempt,
                      now: now())
    else { return }
    // The attempt is recorded before the request, so a check that never answers still waits for the next tick.
    if trigger != .manual { defaults.set(now(), forKey: UpdateDefaultsKey.lastAttempt) }
    checkForUpdate(fetcher: fetcher, running: running) { [weak self] result in
      self?.onMain {
        guard let self else { return }
        if countsAsAnswer(result) { self.defaults.set(self.now(), forKey: UpdateDefaultsKey.lastCheck) }
        self.available = availableUpdate(after: result, previous: self.available)
        done(result)
      }
    }
  }
}
