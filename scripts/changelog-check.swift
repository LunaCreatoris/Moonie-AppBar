// Check the guide's changelog pages (wiki/guide/<lang>/changelog.md) against each other, the git release tags
// and the guide's `status:` line:
// - every guide language has its changelog, with the same sections, dates and groups as the others;
// - front matter first, one-line `key: value` entries, only title, description and order, the title in the page's
//   language (en Changelog, fr Journal des versions); no h1 and no raw HTML outside code;
// - an optional `## Unreleased {#unreleased}` comes first, then `## X.Y.Z - YYYY-MM-DD {#vX-Y-Z}` sections, versions
//   strictly descending and dates never increasing;
// - every section has at least one group; groups are only Breaking, New and Fixed (anchors
//   `<section>-breaking|new|fixed`), each at most once, in that order, titled in the page's language (en Breaking /
//   New / Fixed, fr Changements incompatibles / Nouveautés / Corrections); Unreleased is titled en Unreleased,
//   fr Pas encore publié;
// - every `vX.Y.Z` tag has its section, and every dated section from the oldest tag on has its tag;
// - with no tag: no dated section and `status: Unreleased`; else `status: Version <latest tag>` in every index.md.
//
// The tags come from the CHANGELOG_TAGS environment variable when it is set, even empty (one tag per line, for a run
// where git is not available, such as in Docker), else from `git tag --list`. git missing exits 2.
//
//   changelog-check [guide folder] [git folder]   (defaults: wiki/guide and the current folder)
import Foundation

struct Version: Comparable, Hashable, CustomStringConvertible {
    let major: Int, minor: Int, patch: Int
    var description: String { "\(major).\(minor).\(patch)" }
    var anchor: String { "v\(major)-\(minor)-\(patch)" }
    static func < (a: Version, b: Version) -> Bool {
        (a.major, a.minor, a.patch) < (b.major, b.minor, b.patch)
    }
    init?(_ text: String) {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }
        var numbers: [Int] = []
        for part in parts {
            // Digits only, no leading zero (a leading zero would make two spellings of one version)
            guard !part.isEmpty, part.allSatisfy({ $0.isASCII && $0.isNumber }), part == "0" || !part.hasPrefix("0"),
                  let value = Int(part) else { return nil }
            numbers.append(value)
        }
        major = numbers[0]; minor = numbers[1]; patch = numbers[2]
    }
}

struct Section {
    let line: Int
    let version: Version?  // nil for Unreleased
    let date: String?
    let anchor: String
    var groups: [String] = []
}

var errors: [String] = []
func fail(_ message: String) { errors.append(message) }

func matches(_ pattern: String, _ text: String) -> [String]? {
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
    let range = NSRange(text.startIndex..., in: text)
    guard let match = regex.firstMatch(in: text, range: range) else { return nil }
    return (0..<match.numberOfRanges).map { index in
        Range(match.range(at: index), in: text).map { String(text[$0]) } ?? ""
    }
}

func isRealDate(_ text: String) -> Bool {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(identifier: "UTC")
    formatter.dateFormat = "yyyy-MM-dd"
    formatter.isLenient = false
    guard let date = formatter.date(from: text) else { return false }
    return formatter.string(from: date) == text
}

let groupOrder = ["breaking", "new", "fixed"]
let frontMatterKeys = ["title", "description", "order"]

// Titles by guide language (frozen convention): the anchors say the kind, the titles are in the page's language
struct Titles {
    let page: String
    let unreleased: String
    let groups: [String: String]
}
let titlesByLanguage: [String: Titles] = [
    "en": Titles(page: "Changelog", unreleased: "Unreleased",
                 groups: ["breaking": "Breaking", "new": "New", "fixed": "Fixed"]),
    "fr": Titles(page: "Journal des versions", unreleased: "Pas encore publié",
                 groups: ["breaking": "Changements incompatibles", "new": "Nouveautés", "fixed": "Corrections"]),
]

// True when the line holds a raw HTML tag (`<` followed by a letter or `/`) outside inline code spans
func hasRawHTML(_ line: String) -> Bool {
    var outside = ""
    var rest = Substring(line)
    while let open = rest.firstIndex(of: "`") {
        outside += rest[..<open]
        let run = rest[open...].prefix { $0 == "`" }
        let after = rest[run.endIndex...]
        guard let close = after.range(of: String(run)) else {
            // An unclosed backtick run is literal text
            outside += after
            rest = ""
            break
        }
        rest = after[close.upperBound...]
    }
    outside += rest
    let characters = Array(outside)
    for (index, character) in characters.enumerated() where character == "<" && index + 1 < characters.count {
        let next = characters[index + 1]
        if next == "/" || (next.isASCII && next.isLetter) { return true }
    }
    return false
}

// Parse one changelog page; problems are recorded against its path.
func parse(_ path: String, language: String) -> [Section] {
    guard let text = try? String(contentsOfFile: path, encoding: .utf8) else {
        fail("\(path): missing (every guide language has its changelog.md)")
        return []
    }
    let titles = titlesByLanguage[language]
    if titles == nil { fail("\(path): no titles known for \(language) (add them to titlesByLanguage)") }
    var lines = text.components(separatedBy: "\n")
    var offset = 0
    if lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") {
        var front: [String: String] = [:]
        for (index, line) in lines[1..<end].enumerated() {
            let place = "\(path):\(index + 2)"
            guard let found = matches(#"^([A-Za-z0-9_-]+): (\S.*)$"#, line) else {
                fail("\(place): front matter line is not `key: value`")
                continue
            }
            let key = found[1]
            if !frontMatterKeys.contains(key) {
                fail("\(place): unknown front matter key `\(key)` (only \(frontMatterKeys.joined(separator: ", ")))")
            } else if front[key] != nil {
                fail("\(place): front matter key `\(key)` given twice")
            } else {
                front[key] = found[2]
            }
        }
        for key in frontMatterKeys where front[key] == nil {
            fail("\(path): front matter lacks `\(key):`")
        }
        if let titles, let title = front["title"], title != titles.page {
            fail("\(path): title must be `\(titles.page)`, found `\(title)`")
        }
        offset = end + 1
        lines = Array(lines[(end + 1)...])
    } else {
        fail("\(path): no front matter (title, description, order)")
    }
    var sections: [Section] = []
    var anchors = Set<String>()
    // The marker (``` or ~~~) of the open code fence; only the same marker closes it
    var fence: String?
    for (index, line) in lines.enumerated() {
        let number = index + offset + 1
        let place = "\(path):\(number)"
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if let marker = ["```", "~~~"].first(where: { trimmed.hasPrefix($0) }) {
            if fence == nil { fence = marker } else if fence == marker { fence = nil }
            continue
        }
        if fence != nil { continue }
        if hasRawHTML(line) { fail("\(place): no raw HTML on a guide page (put it in `code` or write Markdown)") }
        if line.hasPrefix("# ") { fail("\(place): no h1 on a guide page"); continue }
        if line.hasPrefix("#### ") { fail("\(place): only ## and ### headings"); continue }
        if line.hasPrefix("## ") {
            let section: Section
            if line.hasSuffix(" {#unreleased}") {
                section = Section(line: number, version: nil, date: nil, anchor: "unreleased")
                if !sections.isEmpty { fail("\(place): Unreleased must be the first section") }
                if let titles, line != "## \(titles.unreleased) {#unreleased}" {
                    fail("\(place): write it `## \(titles.unreleased) {#unreleased}`")
                }
            } else if let found = matches(#"^## ([0-9.]+) - ([0-9]{4}-[0-9]{2}-[0-9]{2}) \{#([a-z0-9-]+)\}$"#, line),
                      let version = Version(found[1]) {
                section = Section(line: number, version: version, date: found[2], anchor: found[3])
                if found[3] != version.anchor { fail("\(place): the anchor of \(version) is {#\(version.anchor)}") }
                if !isRealDate(found[2]) { fail("\(place): \(found[2]) is not a date") }
            } else {
                fail("\(place): a section is `## X.Y.Z - YYYY-MM-DD {#vX-Y-Z}` or `## Unreleased {#unreleased}`")
                continue
            }
            if !anchors.insert(section.anchor).inserted { fail("\(place): anchor {#\(section.anchor)} used twice") }
            sections.append(section)
            continue
        }
        if line.hasPrefix("### ") {
            guard var section = sections.popLast() else {
                fail("\(place): a group sits under a version section")
                continue
            }
            defer { sections.append(section) }
            guard let found = matches(#"^### (.+) \{#([a-z0-9-]+)\}$"#, line),
                  found[2].hasPrefix(section.anchor + "-"),
                  let kind = Optional(String(found[2].dropFirst(section.anchor.count + 1))),
                  groupOrder.contains(kind) else {
                fail("\(place): groups are only Breaking, New and Fixed, anchored {#\(section.anchor)-breaking|new|fixed}")
                continue
            }
            if let title = titles?.groups[kind], found[1] != title {
                fail("\(place): write it `### \(title) {#\(found[2])}`")
            }
            if section.groups.contains(kind) {
                fail("\(place): group {#\(found[2])} used twice")
            } else if let last = section.groups.last,
                      groupOrder.firstIndex(of: last)! > groupOrder.firstIndex(of: kind)! {
                fail("\(place): groups go Breaking, New, Fixed")
            }
            section.groups.append(kind)
            if !anchors.insert(found[2]).inserted { fail("\(place): anchor {#\(found[2])} used twice") }
        }
    }
    for section in sections where section.groups.isEmpty {
        fail("\(path):\(section.line): section {#\(section.anchor)} has no group (Breaking, New or Fixed)")
    }
    // Versions strictly descending, dates never increasing
    let dated = sections.filter { $0.version != nil }
    for (newer, older) in zip(dated, dated.dropFirst()) {
        if !(older.version! < newer.version!) {
            fail("\(path):\(older.line): \(older.version!) must come after \(newer.version!) (newest first)")
        }
        if older.date! > newer.date! {
            fail("\(path):\(older.line): \(older.version!) is dated after \(newer.version!)")
        }
    }
    return sections
}

// Set when git cannot be run at all: the check then exits 2, not 1
var gitMissing = false

// Release tags (`vX.Y.Z`, other names ignored) among the given tag names, separated by any whitespace
func releaseTags(_ names: String) -> [Version] {
    names.split(whereSeparator: \.isWhitespace).compactMap { name in
        name.hasPrefix("v") ? Version(String(name.dropFirst())) : nil
    }
}

func gitTags(_ folder: String) -> [Version]? {
    if let names = ProcessInfo.processInfo.environment["CHANGELOG_TAGS"] { return releaseTags(names) }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = ["git", "-C", folder, "tag", "--list"]
    let output = Pipe(), errorOutput = Pipe()
    process.standardOutput = output
    process.standardError = errorOutput
    do { try process.run() } catch {
        gitMissing = true
        fail("git cannot be started (\(error.localizedDescription)): install git, it reads the release tags")
        return nil
    }
    let data = output.fileHandleForReading.readDataToEndOfFile()
    let errorData = errorOutput.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    if process.terminationStatus == 127 {
        gitMissing = true
        fail("git not found: install git, it reads the release tags")
        return nil
    }
    guard process.terminationStatus == 0 else {
        let message = String(decoding: errorData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        fail("git tag failed in \(folder): \(message)")
        return nil
    }
    return releaseTags(String(decoding: data, as: UTF8.self))
}

let arguments = CommandLine.arguments
let guide = arguments.count > 1 ? arguments[1] : "wiki/guide"
let gitFolder = arguments.count > 2 ? arguments[2] : "."
let guideURL = URL(fileURLWithPath: guide)
let files = FileManager.default
let languages = ((try? files.contentsOfDirectory(atPath: guide)) ?? []).filter {
    files.fileExists(atPath: guideURL.appendingPathComponent($0).appendingPathComponent("index.md").path)
}.sorted()
if languages.isEmpty { fail("\(guide): no guide language (no <lang>/index.md)") }

var pages: [String: [Section]] = [:]
for language in languages {
    pages[language] = parse(guideURL.appendingPathComponent(language).appendingPathComponent("changelog.md").path,
                            language: language)
}

// Same sections, dates and groups in every language
func outline(_ sections: [Section]) -> [String] {
    sections.map { "\($0.anchor) \($0.date ?? "") [\($0.groups.joined(separator: " "))]" }
}
if let reference = languages.first {
    for language in languages.dropFirst() where outline(pages[language]!) != outline(pages[reference]!) {
        let mine = Set(outline(pages[language]!)), theirs = Set(outline(pages[reference]!))
        let detail = mine.symmetricDifference(theirs).sorted().joined(separator: "; ")
        fail("\(language)/changelog.md and \(reference)/changelog.md differ in sections, dates or groups"
             + (detail.isEmpty ? " (order)" : ": \(detail)"))
    }
}

if let tags = gitTags(gitFolder), let reference = languages.first {
    let sections = pages[reference]!
    let dated = Set(sections.compactMap { $0.version })
    let wanted: String
    if let latest = tags.max(), let oldest = tags.min() {
        for tag in tags.sorted(by: >) where !dated.contains(tag) {
            fail("tag v\(tag) has no section in the changelog")
        }
        for version in dated.sorted(by: >) where version >= oldest && !tags.contains(version) {
            fail("section \(version) has no tag v\(version) (only versions older than v\(oldest) may lack one)")
        }
        wanted = "Version \(latest)"
    } else {
        if !dated.isEmpty {
            fail("no release tag is visible, yet the changelog has dated sections: tag each release vX.Y.Z, or, on a "
                 + "shallow CI checkout, fetch the tags (fetch-depth: 0) in actions/checkout")
        }
        wanted = "Unreleased"
    }
    for language in languages {
        let index = guideURL.appendingPathComponent(language).appendingPathComponent("index.md").path
        let text = (try? String(contentsOfFile: index, encoding: .utf8)) ?? ""
        // `status:` counts only inside the front matter block (first line `---` up to the next `---`)
        let lines = text.components(separatedBy: "\n")
        var status: String?
        if lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") {
            status = lines[1..<end].first { $0.hasPrefix("status: ") }
        }
        if status != "status: \(wanted)" {
            fail("\(index): status must be `status: \(wanted)`, found `\(status ?? "none")`")
        }
    }
}

if errors.isEmpty {
    print("changelog: \(languages.joined(separator: ", ")) agree with each other, the tags and the status")
    exit(0)
}
for message in errors { FileHandle.standardError.write(Data((message + "\n").utf8)) }
exit(gitMissing ? 2 : 1)
