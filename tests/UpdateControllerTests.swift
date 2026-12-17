// Tests of Sources/UpdateController.swift, the update check's glue: what start, the switch, Check now and the
// first-run question do to the stored answer and to the requests. Each test gets its own throwaway user defaults
// suite, never the app's own, and a fake fetcher: no network, no window.
import Foundation

/// Records what the controller asks the window to do.
final class WindowRecorder: UpdateWindowShowing {
  private(set) var shown: [UpdateWindowContent] = []
  private(set) var results: [UpdateResult] = []
  private(set) var broughtToFront = 0

  func show(_ content: UpdateWindowContent, result: UpdateResult?) {
    shown.append(content)
    if let result { results.append(result) }
  }

  func bringToFront() { broughtToFront += 1 }
}

/// A clock the tests move by hand.
final class TestClock {
  var now = Date(timeIntervalSinceReferenceDate: 800_000_000)
}

/// A controller over a fresh defaults suite, a fake fetcher and a fixed clock; the suite is removed afterwards.
func withController(_ outcome: FetchOutcome = .response(status: 404, body: Data()), asked: Bool? = nil,
                    enabled: Bool? = nil, clock: TestClock = TestClock(),
                    _ body: (UpdateController, UserDefaults, FakeFetcher, WindowRecorder) -> Void) {
  let suite = "moonie-appbar-tests-\(UUID().uuidString)"
  let defaults = UserDefaults(suiteName: suite)!
  defer { defaults.removePersistentDomain(forName: suite) }
  if let asked { defaults.set(asked, forKey: UpdateDefaultsKey.asked) }
  if let enabled { defaults.set(enabled, forKey: UpdateDefaultsKey.enabled) }
  let fetcher = FakeFetcher(outcome)
  let window = WindowRecorder()
  let controller = UpdateController(defaults: defaults, fetcher: fetcher, running: "0.5.1", now: { clock.now },
                                    onMain: { $0() })
  controller.window = window
  body(controller, defaults, fetcher, window)
}

func updateControllerTests() {
  let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

  // Before the first-run question is answered: the question, and no request at all.
  withController { controller, defaults, fetcher, window in
    controller.start()
    controller.tick()
    check(fetcher.requests.isEmpty, "start makes no request while the question is not answered")
    check(window.shown == [.firstRunQuestion], "start shows the first-run question when it was never answered")
    check(controller.shown == .firstRunQuestion, "the controller knows the question is on screen")
    check(defaults.object(forKey: UpdateDefaultsKey.asked) == nil,
          "showing the question stores nothing: quitting before answering asks again at the next launch")
  }
  withController(asked: true, enabled: false) { controller, _, fetcher, window in
    controller.start()
    controller.tick()
    check(fetcher.requests.isEmpty && window.shown.isEmpty, "start makes no request and asks nothing when the check is off")
  }
  withController(asked: true, enabled: true) { controller, _, fetcher, window in
    controller.start()
    check(fetcher.requests.count == 1 && window.shown.isEmpty, "start checks once, quietly, when the check is on")
  }

  // The answers to the question.
  withController { controller, defaults, fetcher, _ in
    controller.start()
    controller.windowClosed()
    check(defaults.object(forKey: UpdateDefaultsKey.asked) as? Bool == true
          && defaults.object(forKey: UpdateDefaultsKey.enabled) as? Bool == false,
          "closing the question stores asked = true and enabled = false")
    check(fetcher.requests.isEmpty && controller.shown == nil, "closing the question checks nothing and leaves no window")
    controller.windowClosed()
    check(defaults.bool(forKey: UpdateDefaultsKey.enabled) == false, "closing again changes nothing")
  }
  withController { controller, defaults, fetcher, _ in
    controller.start()
    controller.answerFirstRun(.checkAutomatically)
    check(defaults.bool(forKey: UpdateDefaultsKey.asked) && defaults.bool(forKey: UpdateDefaultsKey.enabled),
          "Check automatically stores asked = true and enabled = true")
    check(fetcher.requests.count == 1, "Check automatically checks at once")
    controller.windowClosed()
    check(defaults.bool(forKey: UpdateDefaultsKey.enabled), "the window closing after the answer does not undo it")
  }
  withController { controller, defaults, fetcher, _ in
    controller.start()
    controller.answerFirstRun(.doNotCheck)
    check(defaults.bool(forKey: UpdateDefaultsKey.asked) && !defaults.bool(forKey: UpdateDefaultsKey.enabled)
          && fetcher.requests.isEmpty, "Do not check stores the answer and checks nothing")
  }

  // The question blocks the menu.
  withController { controller, defaults, fetcher, window in
    controller.start()
    controller.checkNow()
    controller.setEnabled(true)
    check(fetcher.requests.isEmpty, "while the question is open, Check now and the switch send nothing")
    check(window.broughtToFront == 2 && window.shown == [.firstRunQuestion],
          "while the question is open, the menu only brings it to front")
    check(defaults.object(forKey: UpdateDefaultsKey.asked) == nil, "the switch does not answer the question for the user")
  }

  // Check now and the switch.
  withController(.response(status: 200, body: release("v0.6.0")), asked: true, enabled: false) { controller, defaults, fetcher, window in
    controller.checkNow()
    check(fetcher.requests.count == 1, "Check now checks even when the switch is off")
    check(window.shown == [.result] && window.results.count == 1, "Check now shows its result")
    check(controller.available?.version == "0.6.0", "an update found is kept for the quiet sign")
    check(defaults.object(forKey: UpdateDefaultsKey.lastCheck) as? Date == now, "an answered check records its time")
    check(defaults.object(forKey: UpdateDefaultsKey.lastAttempt) == nil, "Check now is not an automatic attempt")
    controller.windowClosed()
    check(controller.shown == nil && defaults.bool(forKey: UpdateDefaultsKey.enabled) == false,
          "closing a result changes no setting")
  }
  // A failed automatic check: tried again at the next hourly tick, not before; an answer holds for 24 hours.
  let clock = TestClock()
  withController(.failure, asked: true, enabled: true, clock: clock) { controller, defaults, fetcher, _ in
    controller.start()
    check(defaults.object(forKey: UpdateDefaultsKey.lastAttempt) as? Date == now, "an automatic check records its attempt")
    check(defaults.object(forKey: UpdateDefaultsKey.lastCheck) == nil, "a failed check does not record an answered check")
    clock.now = now + 30 * 60
    controller.tick()
    check(fetcher.requests.count == 1, "no second automatic attempt within the hour")
    clock.now = now + 60 * 60
    controller.tick()
    check(fetcher.requests.count == 2, "a failed check at launch is tried again at the next hourly tick")
  }
  let answeredClock = TestClock()
  withController(asked: true, enabled: true, clock: answeredClock) { controller, defaults, fetcher, _ in
    controller.start()
    check(defaults.object(forKey: UpdateDefaultsKey.lastCheck) as? Date == now, "a 404 counts as the day's check")
    answeredClock.now = now + 23 * 60 * 60
    controller.tick()
    check(fetcher.requests.count == 1, "no automatic check within 24 hours of an answer")
    answeredClock.now = now + 24 * 60 * 60
    controller.tick()
    check(fetcher.requests.count == 2, "the next automatic check comes 24 hours after the answer")
  }

  // The hourly tick: 5 minutes of tolerance, and it fires while a menu is open (common run loop modes).
  let timer = scheduleHourlyTick {}
  check(timer.timeInterval == 60 * 60 && timer.tolerance == 5 * 60, "the tick runs hourly with 5 minutes of tolerance")
  check(CFRunLoopContainsTimer(CFRunLoopGetMain(), timer, .commonModes),
        "the tick is in the common run loop modes, so it fires while a menu is open")
  timer.invalidate()

  withController(asked: false) { controller, defaults, fetcher, _ in
    controller.setEnabled(true)
    check(defaults.bool(forKey: UpdateDefaultsKey.asked) && defaults.bool(forKey: UpdateDefaultsKey.enabled),
          "turning the switch on with no question open stores the answer")
    check(fetcher.requests.count == 1, "turning the switch on checks when due")
    controller.setEnabled(false)
    check(!defaults.bool(forKey: UpdateDefaultsKey.enabled) && fetcher.requests.count == 1,
          "turning the switch off stores it and checks nothing")
  }
}
