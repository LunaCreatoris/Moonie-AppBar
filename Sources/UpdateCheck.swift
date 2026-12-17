// The update check of Moonie-AppBar, kept free of AppKit so it can be tested without a screen or a network: the
// request sent to GitHub, how its answer maps to a result, when an automatic check runs, and the words shown.
// Opt-in: nothing is sent before the user has answered the first-run question (decision register).
import Foundation

/// The repository whose releases are checked.
let releaseRepository = "LunaCreatoris/Moonie-AppBar"
/// The page opened when a release's own page cannot be trusted.
let releasesLatestPage = URL(string: "https://github.com/\(releaseRepository)/releases/latest")!
private let releaseTagPagePrefix = "https://github.com/\(releaseRepository)/releases/tag/"
private let latestReleaseAPI = URL(string: "https://api.github.com/repos/\(releaseRepository)/releases/latest")!
private let requestTimeout: TimeInterval = 10
/// At most one answered automatic check (an update, the latest version or a 404) per this interval.
let automaticCheckInterval: TimeInterval = 24 * 60 * 60
/// The automatic checks run on an hourly tick, which may fire up to its tolerance late.
let hourlyTickInterval: TimeInterval = 60 * 60
let hourlyTickTolerance: TimeInterval = 5 * 60
/// At most one automatic attempt per hour: a tick that fired late does not make the next one wait an extra hour.
let automaticAttemptSpacing: TimeInterval = hourlyTickInterval - hourlyTickTolerance

/// A release version, MAJOR.MINOR.PATCH, compared numerically.
struct ReleaseVersion: Comparable, CustomStringConvertible {
  let major: Int
  let minor: Int
  let patch: Int

  init(major: Int, minor: Int, patch: Int) {
    self.major = major
    self.minor = minor
    self.patch = patch
  }

  /// Parses `vX.Y.Z` or `X.Y.Z`: ASCII digits only, nothing before or after. Anything else is nil.
  init?(_ tag: String) {
    let text = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
    let parts = text.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count == 3 else { return nil }
    var numbers: [Int] = []
    for part in parts {
      guard !part.isEmpty, part.count <= 9, part.unicodeScalars.allSatisfy({ ("0"..."9").contains($0) }),
        let number = Int(part)
      else { return nil }
      numbers.append(number)
    }
    self.init(major: numbers[0], minor: numbers[1], patch: numbers[2])
  }

  var description: String { "\(major).\(minor).\(patch)" }

  static func < (lhs: ReleaseVersion, rhs: ReleaseVersion) -> Bool {
    (lhs.major, lhs.minor, lhs.patch) < (rhs.major, rhs.minor, rhs.patch)
  }
}

/// The release page to open: the release's own `html_url` only when it is exactly this repository's tag page,
/// `https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/<tag>`, with `<tag>` a `v?D.D.D` version (lowercase
/// `v`, 1 to 9 ASCII digits per part, as ReleaseVersion parses it); anything else gives the latest release page. An
/// exact match leaves no room for encoded characters, queries, fragments, dot segments or other release paths.
func releasePage(_ htmlURL: String?) -> URL {
  // Compared byte for byte, not by Swift's canonical equivalence.
  guard let htmlURL, htmlURL.utf8.starts(with: releaseTagPagePrefix.utf8),
    let tag = String(htmlURL.utf8.dropFirst(releaseTagPagePrefix.utf8.count)), ReleaseVersion(tag) != nil,
    let url = URL(string: htmlURL)
  else { return releasesLatestPage }
  return url
}

/// The one request a check sends: GitHub's latest release, with the app's name and version as its only detail. The
/// language is fixed to English, as CFNetwork would otherwise add the user's locale.
func releaseRequest(running: String) -> URLRequest {
  var request = URLRequest(url: latestReleaseAPI, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData,
                           timeoutInterval: requestTimeout)
  request.httpMethod = "GET"
  request.httpShouldHandleCookies = false
  request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
  request.setValue("Moonie-AppBar/\(running)", forHTTPHeaderField: "User-Agent")
  request.setValue("en", forHTTPHeaderField: "Accept-Language")
  return request
}

/// An ephemeral session: no cookie, no cache, no credential kept, 10 s at most.
func releaseSessionConfiguration() -> URLSessionConfiguration {
  let configuration = URLSessionConfiguration.ephemeral
  configuration.httpCookieStorage = nil
  configuration.httpShouldSetCookies = false
  configuration.httpCookieAcceptPolicy = .never
  configuration.urlCache = nil
  configuration.urlCredentialStorage = nil
  configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
  configuration.timeoutIntervalForRequest = requestTimeout
  configuration.timeoutIntervalForResource = requestTimeout
  return configuration
}

/// What the HTTP layer answers: a status and a body, or nothing (offline, timeout, any transport error).
enum FetchOutcome {
  case response(status: Int, body: Data)
  case failure
}

/// The HTTP layer, faked in the tests.
protocol ReleaseFetching {
  func fetch(_ request: URLRequest, completion: @escaping (FetchOutcome) -> Void)
}

/// The largest answer read: GitHub's latest release is a few kilobytes, so anything past 1 MiB is not trusted.
let maximumResponseBytes = 1 << 20

/// The real HTTP layer, over an ephemeral URLSession. Its completion runs on a background queue. An answer that
/// announces more than maximumResponseBytes, or grows past it while it streams, is cancelled and is a failure. No
/// redirect is followed: a 3xx answer is a failure.
struct URLSessionReleaseFetcher: ReleaseFetching {
  var configuration: URLSessionConfiguration = releaseSessionConfiguration()

  func fetch(_ request: URLRequest, completion: @escaping (FetchOutcome) -> Void) {
    let session = URLSession(configuration: configuration, delegate: CappedBodyCollector(completion: completion),
                             delegateQueue: nil)
    session.dataTask(with: request).resume()
    // The session keeps its delegate until its task ends, then lets it go.
    session.finishTasksAndInvalidate()
  }
}

/// Collects one answer's body on the session's serial delegate queue, and stops it past the cap.
private final class CappedBodyCollector: NSObject, URLSessionDataDelegate {
  private let completion: (FetchOutcome) -> Void
  private var body = Data()
  private var tooLarge = false

  init(completion: @escaping (FetchOutcome) -> Void) { self.completion = completion }

  func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                  completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
    // An unknown length is -1: it is checked while the body streams.
    if response.expectedContentLength > Int64(maximumResponseBytes) {
      tooLarge = true
      return completionHandler(.cancel)
    }
    completionHandler(.allow)
  }

  func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
    guard !tooLarge else { return }
    if body.count + data.count > maximumResponseBytes {
      tooLarge = true
      body = Data()
      return dataTask.cancel()
    }
    body.append(data)
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                  newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
    // Never follow: the answer must come from the address asked, so the redirect itself ends the task.
    completionHandler(nil)
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    guard !tooLarge, error == nil, let http = task.response as? HTTPURLResponse,
      !(300..<400).contains(http.statusCode)
    else { return completion(.failure) }
    completion(.response(status: http.statusCode, body: body))
  }
}

enum UpdateResult: Equatable {
  /// A newer release, with the page to open.
  case available(version: String, page: URL)
  /// The running version is the latest one, or no release is published (404).
  case upToDate
  /// No answer that can be trusted: offline, timeout, rate limit, server error, malformed answer or tag. Only a
  /// manual check says so; an automatic one reports nothing.
  case failed
}

private struct LatestRelease: Decodable {
  let tag_name: String
  let html_url: String?
}

/// Maps an answer of the HTTP layer to a result, against the running version.
func updateResult(_ outcome: FetchOutcome, running: String) -> UpdateResult {
  guard case let .response(status, body) = outcome else { return .failed }
  if status == 404 { return .upToDate }
  guard status == 200, let current = ReleaseVersion(running),
    let latest = try? JSONDecoder().decode(LatestRelease.self, from: body),
    let version = ReleaseVersion(latest.tag_name)
  else { return .failed }
  return version > current ? .available(version: version.description, page: releasePage(latest.html_url)) : .upToDate
}

/// Runs one check through `fetcher` and gives its result.
func checkForUpdate(fetcher: ReleaseFetching, running: String, completion: @escaping (UpdateResult) -> Void) {
  fetcher.fetch(releaseRequest(running: running)) { completion(updateResult($0, running: running)) }
}

/// What starts a check.
enum CheckTrigger {
  case launch, periodic, manual
}

/// Whether a check runs now. Check now always does; an automatic one only once the question is answered and the
/// switch is on: at each launch, then on a tick once 24 hours have passed since the last answered check and an
/// hour since the last automatic attempt. A failed check (offline at login, rate limit…) is not an answer, so the
/// next tick tries again. A time in the future (the clock moved back) counts as due.
func shouldCheck(_ trigger: CheckTrigger, asked: Bool, enabled: Bool, lastAnswer: Date?, lastAttempt: Date?,
                 now: Date) -> Bool {
  if trigger == .manual { return true }
  guard asked, enabled else { return false }
  if trigger == .launch { return true }
  func elapsed(since last: Date?, _ interval: TimeInterval) -> Bool {
    guard let last else { return true }
    return last > now || now.timeIntervalSince(last) >= interval
  }
  return elapsed(since: lastAnswer, automaticCheckInterval) && elapsed(since: lastAttempt, automaticAttemptSpacing)
}

/// Whether a result uses up the day: an update found or the latest version (a 404 included) does, a failure not.
func countsAsAnswer(_ result: UpdateResult) -> Bool { result != .failed }

/// The first-run question is asked once, also to a user updating from a version without it.
func needsFirstRunQuestion(asked: Bool) -> Bool { !asked }

/// How the first-run question was left.
enum FirstRunAnswer {
  case checkAutomatically, doNotCheck, closed
}

/// Only an explicit yes turns the check on; closing the question counts as no.
func firstRunEnables(_ answer: FirstRunAnswer) -> Bool { answer == .checkAutomatically }

/// What AppBar's small update window shows.
enum UpdateWindowContent {
  case firstRunQuestion, result
}

/// Whether the menu's Check now and switch only bring the open window to front. The first-run question is never
/// replaced: it is answered, or closed (Do not check), before anything else, so it is never asked again for nothing.
func questionBlocksMenu(shown: UpdateWindowContent?) -> Bool { shown == .firstRunQuestion }

/// The keys of the user defaults (shared contract), plus the times of the last answered check and of the last
/// automatic attempt.
enum UpdateDefaultsKey {
  static let asked = "updateCheckAsked"
  static let enabled = "updateCheckEnabled"
  static let lastCheck = "updateCheckLastTime"
  static let lastAttempt = "updateCheckLastAttempt"
}

/// The update shown by the quiet sign in the menu and the drawer.
struct AvailableUpdate: Equatable {
  let version: String
  let page: URL
}

/// The sign after a check: a found update shows, the latest version clears it, a failure changes nothing.
func availableUpdate(after result: UpdateResult, previous: AvailableUpdate?) -> AvailableUpdate? {
  switch result {
  case let .available(version, page): return AvailableUpdate(version: version, page: page)
  case .upToDate: return nil
  case .failed: return previous
  }
}

enum UpdateTexts {
  static let questionTitle = "Check for updates automatically?"
  static let questionBody = "Moonie-AppBar can ask GitHub once a day whether a newer version is published. It sends "
    + "only its version number, and it never downloads or installs anything. This choice can be changed at any time "
    + "in the menu of the Moonie-AppBar icon (right-click)."
  static let checkAutomatically = "Check automatically"
  static let doNotCheck = "Do not check"
  static let automaticSwitch = "Check for updates automatically"
  static let checkNow = "Check for updates now"
  static let showRelease = "Show the release"
  static let ok = "OK"

  static func updateLine(_ version: String) -> String { "Version \(version) is available" }

  static func manualResult(_ result: UpdateResult) -> String {
    switch result {
    case let .available(version, _): return "A new version, \(version), is available."
    case .upToDate: return "This is the latest version."
    case .failed: return "The check failed. Try again later."
    }
  }
}
