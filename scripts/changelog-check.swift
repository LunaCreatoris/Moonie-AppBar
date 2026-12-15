// Check the guide's changelog pages (wiki/guide/<lang>/changelog.md) against each other, the git release tags
// and the guide's `status:` line:
// - every guide language has its changelog, with the same sections and anchors as the others;
// - an optional `## Unreleased {#unreleased}` comes first, then `## X.Y.Z - YYYY-MM-DD {#vX-Y-Z}` sections, versions
//   strictly descending and dates never increasing;
// - groups are only Breaking, New and Fixed (anchors `<section>-breaking|new|fixed`), in that order, titled in the
//   page's language (en Breaking / New / Fixed, fr Changements incompatibles / Nouveautés / Corrections);
// - every `vX.Y.Z` tag has its section, and every dated section from the oldest tag on has its tag;
// - with no tag: no dated section and `status: Unreleased`; else `status: Version <latest tag>` in every index.md.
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
// Group titles by guide language (frozen convention): the anchor says the kind, the title is the page's language
let groupTitles: [String: [String: String]] = [
    "en": ["breaking": "Breaking", "new": "New", "fixed": "Fixed"],
    "fr": ["breaking": "Changements incompatibles", "new": "Nouveautés", "fixed": "Corrections"],
]

// Parse one changelog page; problems are recorded against its path.
func parse(_ path: String, language: String) -> [Section] {
    guard let text = try? String(contentsOfFile: path, encoding: .utf8) else {
        fail("\(path): missing (every guide language has its changelog.md)")
        return []
    }
    var lines = text.components(separatedBy: "\n")
    var offset = 0
    if lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") {
        let front = lines[1..<end]
        for key in ["title", "description", "order"] where !front.contains(where: { $0.hasPrefix(key + ": ") }) {
            fail("\(path): front matter lacks `\(key):`")
        }
        offset = end + 1
        lines = Array(lines[(end + 1)...])
    } else {
        fail("\(path): no front matter (title, description, order)")
    }
    var sections: [Section] = []
    var anchors = Set<String>()
    var inFence = false
    for (index, line) in lines.enumerated() {
        let number = index + offset + 1
        let place = "\(path):\(number)"
        if line.hasPrefix("```") { inFence.toggle(); continue }
        if inFence { continue }
        if line.hasPrefix("# ") { fail("\(place): no h1 on a guide page"); continue }
        if line.hasPrefix("#### ") { fail("\(place): only ## and ### headings"); continue }
        if line.hasPrefix("## ") {
            let section: Section
            if line.hasSuffix(" {#unreleased}") {
                section = Section(line: number, version: nil, date: nil, anchor: "unreleased")
                if !sections.isEmpty { fail("\(place): Unreleased must be the first section") }
                if language == "en" && line != "## Unreleased {#unreleased}" {
                    fail("\(place): write it `## Unreleased {#unreleased}`")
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
            if let titles = groupTitles[language] {
                if found[1] != titles[kind] { fail("\(place): write it `### \(titles[kind]!) {#\(found[2])}`") }
            } else {
                fail("\(place): no group titles known for the language \(language) (add them to groupTitles)")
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

func gitTags(_ folder: String) -> [Version]? {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = ["git", "-C", folder, "tag", "--list", "v*"]
    let output = Pipe(), errorOutput = Pipe()
    process.standardOutput = output
    process.standardError = errorOutput
    do { try process.run() } catch {
        fail("git cannot be started (\(error.localizedDescription)): install git, it reads the release tags")
        return nil
    }
    let data = output.fileHandleForReading.readDataToEndOfFile()
    let errorData = errorOutput.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    if process.terminationStatus == 127 {
        fail("git not found: install git, it reads the release tags")
        return nil
    }
    guard process.terminationStatus == 0 else {
        let message = String(decoding: errorData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        fail("git tag failed in \(folder): \(message)")
        return nil
    }
    return String(decoding: data, as: UTF8.self).split(separator: "\n").compactMap { name in
        name.hasPrefix("v") ? Version(String(name.dropFirst())) : nil
    }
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
                 + "shallow CI checkout, fetch the tags (actions/checkout with fetch-depth: 0)")
        }
        wanted = "Unreleased"
    }
    for language in languages {
        let index = guideURL.appendingPathComponent(language).appendingPathComponent("index.md").path
        let text = (try? String(contentsOfFile: index, encoding: .utf8)) ?? ""
        let status = text.components(separatedBy: "\n").first { $0.hasPrefix("status: ") }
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
exit(1)
