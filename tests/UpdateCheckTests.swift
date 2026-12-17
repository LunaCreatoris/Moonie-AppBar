// Tests of Sources/UpdateCheck.swift: tag parsing, version comparison, the release page guard, the schedule, the
// request sent and the mapping of every answer of a fake HTTP layer. No real network: the fetcher is a fake.
import Foundation

/// Answers every request with a fixed outcome and remembers the requests it was given.
final class FakeFetcher: ReleaseFetching {
  let outcome: FetchOutcome
  private(set) var requests: [URLRequest] = []

  init(_ outcome: FetchOutcome) { self.outcome = outcome }

  func fetch(_ request: URLRequest, completion: @escaping (FetchOutcome) -> Void) {
    requests.append(request)
    completion(outcome)
  }
}

func release(_ tag: String, _ page: String = "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v9.9.9") -> Data {
  Data(#"{"tag_name": "\#(tag)", "html_url": "\#(page)", "name": "x", "draft": false}"#.utf8)
}

/// Serves a fixed answer to URLSession without any network, so the real fetcher can be run.
final class StubProtocol: URLProtocol {
  /// The body chunks sent one after another, and the Content-Length header announced (nil: none).
  nonisolated(unsafe) static var chunks: [Data] = []
  nonisolated(unsafe) static var announcedLength: Int?
  /// The status of the answer (a 3xx is sent as a plain answer, with a Location header).
  nonisolated(unsafe) static var status = 200
  /// When set, the first request is redirected there through the client, so the session's redirect delegate runs.
  nonisolated(unsafe) static var redirectTo: URL?
  /// Every request the stub was asked to load, in order.
  nonisolated(unsafe) static var requests: [URLRequest] = []

  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    StubProtocol.requests.append(request)
    if let target = StubProtocol.redirectTo, request.url != target {
      let moved = HTTPURLResponse(url: request.url!, statusCode: 302, httpVersion: "HTTP/1.1",
                                  headerFields: ["Location": target.absoluteString])!
      client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: target), redirectResponse: moved)
      client?.urlProtocolDidFinishLoading(self)
      return
    }
    var headers = ["Content-Type": "application/json"]
    if let length = StubProtocol.announcedLength { headers["Content-Length"] = String(length) }
    if (300..<400).contains(StubProtocol.status) { headers["Location"] = "https://evil.example/x" }
    let response = HTTPURLResponse(url: request.url!, statusCode: StubProtocol.status, httpVersion: "HTTP/1.1",
                                   headerFields: headers)!
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    for chunk in StubProtocol.chunks { client?.urlProtocol(self, didLoad: chunk) }
    client?.urlProtocolDidFinishLoading(self)
  }

  override func stopLoading() {}
}

/// Runs the real URLSession fetcher against the stub and waits for its outcome.
func fetchedThroughSession(chunks: [Data], announcedLength: Int? = nil, status: Int = 200,
                           redirectTo: URL? = nil) -> FetchOutcome? {
  StubProtocol.chunks = chunks
  StubProtocol.announcedLength = announcedLength
  StubProtocol.status = status
  StubProtocol.redirectTo = redirectTo
  StubProtocol.requests = []
  let configuration = releaseSessionConfiguration()
  configuration.protocolClasses = [StubProtocol.self]
  let done = DispatchSemaphore(value: 0)
  var outcome: FetchOutcome?
  URLSessionReleaseFetcher(configuration: configuration).fetch(releaseRequest(running: "0.5.1")) {
    outcome = $0
    done.signal()
  }
  return done.wait(timeout: .now() + 10) == .success ? outcome : nil
}

func isFailure(_ outcome: FetchOutcome?) -> Bool {
  if case .failure? = outcome { return true }
  return false
}

func bodySize(_ outcome: FetchOutcome?) -> Int? {
  if case let .response(_, body)? = outcome { return body.count }
  return nil
}

func checked(_ outcome: FetchOutcome, running: String = "0.5.1") -> UpdateResult {
  var result: UpdateResult?
  checkForUpdate(fetcher: FakeFetcher(outcome), running: running) { result = $0 }
  return result ?? .failed
}

func updateCheckTests() {
  // Tags.
  check(ReleaseVersion("v1.2.3") == ReleaseVersion(major: 1, minor: 2, patch: 3), "a vX.Y.Z tag parses")
  check(ReleaseVersion("1.2.3") == ReleaseVersion(major: 1, minor: 2, patch: 3), "an X.Y.Z tag parses")
  check(ReleaseVersion("v10.0.12")?.description == "10.0.12", "a version prints without the v")
  for bad in ["", "v", "1.2", "1.2.3.4", "v1.2.3-beta", "V1.2.3", "1.2.x", " 1.2.3", "1.2.3 ", "1..3", "-1.2.3",
              "+1.2.3", "1.2.+3", "vv1.2.3", "1.2.3\n", "\u{0661}.2.3", "99999999999999999999.0.0", "1.2.3/../x"] {
    check(ReleaseVersion(bad) == nil, "a malformed tag is refused: \(bad.debugDescription)")
  }

  // Comparison, numeric on MAJOR.MINOR.PATCH.
  check(ReleaseVersion("0.10.0")! > ReleaseVersion("0.9.9")!, "minor compares as a number, not as text")
  check(ReleaseVersion("1.0.0")! > ReleaseVersion("0.99.99")!, "major outranks minor and patch")
  check(ReleaseVersion("0.5.2")! > ReleaseVersion("0.5.1")!, "a newer patch is newer")
  check(!(ReleaseVersion("v0.5.1")! > ReleaseVersion("0.5.1")!), "the same version with or without v is not newer")
  check(ReleaseVersion("0.5.0")! < ReleaseVersion("0.5.1")!, "an older version is older")

  // The release page: only one of this repository's releases, else the latest release page.
  let latest = URL(string: "https://github.com/LunaCreatoris/Moonie-AppBar/releases/latest")!
  check(releasesLatestPage == latest, "the fallback page is the latest release of Moonie-AppBar")
  check(releasePage("https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v0.6.0")
        == URL(string: "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v0.6.0"),
        "the release's own page is used when it is one of this repository's releases")
  check(releasePage("https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/1.2.3")
        == URL(string: "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/1.2.3"),
        "a release tag without v is accepted")
  check(releasePage("https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v123456789.0.1")
        == URL(string: "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v123456789.0.1"),
        "a part of nine digits is accepted")
  for bad in [nil, "", "http://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v1.0.0",
              "https://evil.example/LunaCreatoris/Moonie-AppBar/releases/tag/v1.0.0",
              "https://github.com/LunaCreatoris/Other/releases/tag/v1.0.0",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases",
              "https://github.com.evil.example/LunaCreatoris/Moonie-AppBar/releases/tag/v1.0.0",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v1 0",
              "javascript:alert(1)//https://github.com/LunaCreatoris/Moonie-AppBar/releases/",
              "HTTPS://GITHUB.COM/LunaCreatoris/Moonie-AppBar/releases/tag/v1.0.0",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/%2e%2e/%2e%2e/Other/releases/tag/v1.0.0",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/%2E%2E/x",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/../../Other/releases/tag/v1.0.0",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/../../../x",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/@evil.example/x",
              "https://github.com@evil.example/LunaCreatoris/Moonie-AppBar/releases/tag/v1.0.0",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v1.0.0?next=https://evil.example",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v1.0.0#https://evil.example",
              "https://api.github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v1.0.0",
              "https://gist.github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v1.0.0",
              "https://github.com:8443/LunaCreatoris/Moonie-AppBar/releases/tag/v1.0.0",
              // Only the exact tag page of a v?D.D.D tag is kept: every other path under releases/ falls back.
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/%2e%2e",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v1.0.0%2F..%2F..%2Fx",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v1.0%2E0",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v1.0.0?",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v1.0.0#",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases//tag/v1.0.0",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag//v1.0.0",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v1.0.0;x",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v1.0.0@evil.example",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/./tag/v1.0.0",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/./v1.0.0",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/../tag/v1.0.0",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/download/v1.0.0/Moonie-AppBar.zip",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/latest",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/V1.0.0",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/vv1.0.0",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v1.0",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v1.0.0.0",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v1.0.0-beta",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v1..0",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v1234567890.0.0",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v\u{0661}.\u{0662}.\u{0663}",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v\u{FF11}.0.0",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v1.0.0/",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v1.0.0 ",
              "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v1.0.0\n",
              "https://github.com/LunaCreatoris/moonie-appbar/releases/tag/v1.0.0",
              "https://www.github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v1.0.0",
              "http://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/1.2.3"] as [String?] {
    check(releasePage(bad) == latest, "an unexpected html_url falls back to the latest page: \(String(describing: bad))")
  }

  // The request: GitHub's latest release, three headers, nothing else.
  let request = releaseRequest(running: "0.5.1")
  check(request.url == URL(string: "https://api.github.com/repos/LunaCreatoris/Moonie-AppBar/releases/latest"),
        "the request asks GitHub for the latest release of Moonie-AppBar")
  check(request.httpMethod == "GET", "the request is a GET")
  check(request.value(forHTTPHeaderField: "Accept") == "application/vnd.github+json", "the request asks for GitHub JSON")
  check(request.value(forHTTPHeaderField: "User-Agent") == "Moonie-AppBar/0.5.1", "the request names only the app and its version")
  check(request.value(forHTTPHeaderField: "Accept-Language") == "en",
        "the request asks in English, so the user's locale is never sent")
  check(Set(request.allHTTPHeaderFields?.keys.map { $0.lowercased() } ?? [])
        == ["accept", "user-agent", "accept-language"], "the request carries exactly Accept, User-Agent and Accept-Language")
  check(request.httpShouldHandleCookies == false, "the request sends no cookie")
  check(request.timeoutInterval == 10, "the request gives up after 10 s")
  check(request.httpBody == nil, "the request sends no body")
  let session = releaseSessionConfiguration()
  check(session.httpCookieStorage == nil && session.urlCache == nil && session.urlCredentialStorage == nil,
        "the session keeps no cookie, cache or credential")
  check(session.httpShouldSetCookies == false, "the session sets no cookie")
  check(session.timeoutIntervalForRequest == 10 && session.timeoutIntervalForResource == 10, "the session times out after 10 s")

  // When an automatic check runs.
  let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
  let day: TimeInterval = 24 * 60 * 60
  let hour: TimeInterval = 60 * 60
  func due(_ trigger: CheckTrigger, asked: Bool = true, enabled: Bool = true, answer: Date? = nil,
           attempt: Date? = nil) -> Bool {
    shouldCheck(trigger, asked: asked, enabled: enabled, lastAnswer: answer, lastAttempt: attempt, now: now)
  }
  check(!due(.launch, asked: false), "never before the question is answered")
  check(!due(.periodic, asked: false), "never periodically before the answer")
  check(!due(.launch, enabled: false), "never at launch when off")
  check(!due(.periodic, enabled: false), "never periodically when off")
  check(due(.launch, answer: now - 60, attempt: now - 60), "once at every launch when on")
  check(due(.periodic), "periodically when never checked")
  check(!due(.periodic, answer: now - day + 1, attempt: now - day + 1), "not within 24 hours of an answered check")
  check(due(.periodic, answer: now - day, attempt: now - day), "once 24 hours have passed")
  check(!due(.periodic, answer: now - 2 * hour, attempt: now - hour),
        "an answered check within 24 hours blocks the ticks, whatever failed since")
  check(due(.periodic, answer: now - 2 * day, attempt: now - hour),
        "a failed automatic check (at login, before the network is up) is tried again at the next hourly tick")
  check(due(.periodic, attempt: now - hour), "a first check that failed is tried again at the next hourly tick")
  check(!due(.periodic, answer: now - 2 * day, attempt: now - 30 * 60), "at most one automatic attempt per hour")
  check(hourlyTickTolerance == 5 * 60 && automaticAttemptSpacing == hour - hourlyTickTolerance,
        "the attempt spacing allows for the tick firing up to its tolerance late")
  check(due(.periodic, answer: now - 2 * day, attempt: now - hour + hourlyTickTolerance),
        "the tick after one that fired late still tries again")
  check(!due(.periodic, answer: now - 2 * day, attempt: now - automaticAttemptSpacing + 1), "not before the spacing")
  check(due(.periodic, answer: now + hour, attempt: now - 2 * hour),
        "an answered check in the future (clock moved back) does not block the checks")
  check(due(.periodic, answer: now - 2 * day, attempt: now + hour),
        "an attempt in the future (clock moved back) does not block the checks")
  check(shouldCheck(.manual, asked: false, enabled: false, lastAnswer: now, lastAttempt: now, now: now),
        "Check now runs whatever the switch says")
  check(countsAsAnswer(.upToDate) && countsAsAnswer(.available(version: "0.6.0", page: latest)),
        "the latest version (or a 404) and an update found count as the day's check")
  check(!countsAsAnswer(.failed), "a failed check does not use up the day")
  check(needsFirstRunQuestion(asked: false), "the question is asked while it has never been answered")
  check(!needsFirstRunQuestion(asked: true), "the question is asked once")
  check(firstRunEnables(.checkAutomatically), "Check automatically turns the check on")
  check(!firstRunEnables(.doNotCheck), "Do not check leaves it off")
  check(!firstRunEnables(.closed), "closing the question counts as Do not check")
  check(questionBlocksMenu(shown: .firstRunQuestion),
        "while the first-run question is on screen, Check now and the switch bring it to front instead of replacing it")
  check(!questionBlocksMenu(shown: .result), "a Check now result may be replaced by a new check")
  check(!questionBlocksMenu(shown: nil), "with no window open, the menu acts at once")
  check(UpdateDefaultsKey.asked == "updateCheckAsked" && UpdateDefaultsKey.enabled == "updateCheckEnabled",
        "the answer is stored under the keys of the shared contract")

  // The answers of GitHub, through a fake HTTP layer.
  let page = URL(string: "https://github.com/LunaCreatoris/Moonie-AppBar/releases/tag/v9.9.9")!
  check(checked(.response(status: 200, body: release("v0.6.0"))) == .available(version: "0.6.0", page: page),
        "a newer release is an update, with its page")
  check(checked(.response(status: 200, body: release("0.6.0", "https://evil.example/x"))) == .available(version: "0.6.0", page: latest),
        "a newer release with an unexpected page opens the latest release page")
  check(checked(.response(status: 200, body: release("v0.5.1"))) == .upToDate, "the same version is the latest")
  check(checked(.response(status: 200, body: release("v0.4.9"))) == .upToDate, "an older release is nothing to report")
  check(checked(.response(status: 200, body: release("nightly"))) == .failed, "an unparseable tag is nothing to report")
  check(checked(.response(status: 200, body: Data("{not json".utf8))) == .failed, "malformed JSON is nothing to report")
  check(checked(.response(status: 200, body: Data(#"{"html_url": "x"}"#.utf8))) == .failed, "a missing tag is nothing to report")
  check(checked(.response(status: 200, body: Data(#"{"tag_name": 7}"#.utf8))) == .failed, "a tag of the wrong type is nothing to report")
  check(checked(.response(status: 200, body: Data())) == .failed, "an empty answer is nothing to report")
  check(checked(.response(status: 404, body: Data(#"{"message":"Not Found"}"#.utf8))) == .upToDate,
        "no release published (404): this is the latest version")
  check(checked(.response(status: 403, body: Data(#"{"message":"API rate limit exceeded"}"#.utf8))) == .failed,
        "a rate limit (403) is a failure")
  check(checked(.response(status: 429, body: Data())) == .failed, "too many requests (429) is a failure")
  check(checked(.response(status: 500, body: release("v9.0.0"))) == .failed, "a server error is a failure, whatever its body")
  check(checked(.failure) == .failed, "a timeout or no network is a failure")
  check(checked(.response(status: 200, body: release("v1.0.0")), running: "dev") == .failed,
        "a running version that does not parse never claims an update")
  let fake = FakeFetcher(.failure)
  checkForUpdate(fetcher: fake, running: "0.5.1") { _ in }
  check(fake.requests.count == 1 && fake.requests.first?.url == releaseRequest(running: "0.5.1").url,
        "a check sends exactly one request")

  // The real fetcher caps the answer at 1 MiB: a bigger one is cancelled and counts as a failure.
  let mebibyte = 1 << 20
  check(maximumResponseBytes == mebibyte, "an answer is capped at 1 MiB")
  check(bodySize(fetchedThroughSession(chunks: [release("v0.6.0")])) == release("v0.6.0").count,
        "a normal answer comes through the real fetcher whole")
  check(bodySize(fetchedThroughSession(chunks: Array(repeating: Data(count: mebibyte / 4), count: 4))) == mebibyte,
        "an answer of exactly 1 MiB is kept")
  check(isFailure(fetchedThroughSession(chunks: Array(repeating: Data(count: mebibyte / 4), count: 4) + [Data(count: 1)])),
        "an answer that grows past 1 MiB while it streams is cancelled: failure")
  check(isFailure(fetchedThroughSession(chunks: [release("v0.6.0")], announcedLength: 2 * mebibyte)),
        "an answer announcing more than 1 MiB is refused before its body: failure")

  // On the wire: the session sends the request's own headers, Accept-Language: en included (CFNetwork would else
  // add the user's locale).
  _ = fetchedThroughSession(chunks: [release("v0.6.0")])
  let sent = StubProtocol.requests.first?.allHTTPHeaderFields ?? [:]
  check(StubProtocol.requests.count == 1 && sent["Accept-Language"] == "en"
        && sent["Accept"] == "application/vnd.github+json" && sent["User-Agent"] == "Moonie-AppBar/0.5.1",
        "the session sends Accept, User-Agent and Accept-Language: en")

  // No redirect is followed: a 3xx is a failure, and the other address is never asked.
  let elsewhere = URL(string: "https://evil.example/LunaCreatoris/Moonie-AppBar/releases/latest")!
  let redirected = fetchedThroughSession(chunks: [release("v9.0.0")], redirectTo: elsewhere)
  check(isFailure(redirected), "a redirect to another address is not followed: failure")
  check(!StubProtocol.requests.contains { $0.url == elsewhere }, "the redirect's address is never asked")
  for status in [301, 302, 303, 307, 308] {
    check(isFailure(fetchedThroughSession(chunks: [release("v9.0.0")], status: status)),
          "a \(status) answer is a failure")
  }

  // What the user sees.
  check(UpdateTexts.updateLine("0.6.0") == "Version 0.6.0 is available", "the quiet sign names the version")
  check(UpdateTexts.manualResult(.available(version: "0.6.0", page: page)) == "A new version, 0.6.0, is available.",
        "Check now says which version is available")
  check(UpdateTexts.manualResult(.upToDate) == "This is the latest version.", "Check now says it is the latest")
  check(UpdateTexts.manualResult(.failed) == "The check failed. Try again later.", "only Check now shows a failure")
  check(availableUpdate(after: .available(version: "0.6.0", page: page), previous: nil) == AvailableUpdate(version: "0.6.0", page: page),
        "an update found is shown")
  let shown = AvailableUpdate(version: "0.6.0", page: page)
  check(availableUpdate(after: .failed, previous: shown) == shown, "a failed check keeps the update already found")
  check(availableUpdate(after: .upToDate, previous: shown) == nil, "a check saying it is the latest clears the sign")
  check(availableUpdate(after: .failed, previous: nil) == nil, "a failed check shows nothing")
}
