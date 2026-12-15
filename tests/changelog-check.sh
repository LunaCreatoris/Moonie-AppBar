#!/usr/bin/env bash
# Tests of scripts/changelog-check.swift (built as build/changelog-check by `just changelog-tool`): the repository's
# own guide passes; in a scratch repository with a two-language guide, a good page passes and each kind of fault is
# refused with its message (front matter, titles, raw HTML, languages out of step, order, dates, groups, anchors, tags,
# status), with and without release tags, with the tags read from git or from CHANGELOG_TAGS; git missing exits 2;
# and every workflow that runs `just ci` fetches the tags.
#
#   tests/changelog-check.sh
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
check="$repo/build/changelog-check"
[ -x "$check" ] || { echo "build/changelog-check missing: run just changelog-tool" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

(cd "$repo" && "$check" wiki/guide . >/dev/null)
# Every workflow job that runs `just ci` must check out with the tags, or the check sees none.
# gates FILE: one line per job of FILE that runs `just ci`: "ok JOB", or "bad JOB" when one of its actions/checkout
# steps lacks `fetch-depth: 0` (or it has none). Read per job and per step, not file-wide.
gates() {
  awk '
    function end_step() {
      if (step == "") return
      if (step ~ /\n *(- )?uses: actions\/checkout@/) { checkouts++; if (step !~ /\n +fetch-depth: 0 *(#.*)?\n/) unfetched++ }
      if (step ~ /\n *(- )?(run: )?just ci *\n/) gate = 1
      step = ""
    }
    function end_job() {
      end_step()
      if (job != "" && gate) print ((checkouts == 0 || unfetched > 0) ? "bad " : "ok ") job
      job = ""; gate = 0; checkouts = 0; unfetched = 0; steps_indent = -1
    }
    /^[^ #]/ { end_job(); in_jobs = ($0 ~ /^jobs:/); next }
    in_jobs && /^  [A-Za-z0-9_-]+:/ { end_job(); job = $1; sub(/:$/, "", job); next }
    job == "" { next }
    /^ +steps:/ { end_step(); match($0, /^ +/); steps_indent = RLENGTH; next }
    steps_indent >= 0 && /^ +- / { match($0, /^ +/); if (RLENGTH == steps_indent || RLENGTH == steps_indent + 2) { end_step(); step = "\n" } }
    step != "" { step = step $0 "\n" }
    END { end_job() }
  ' "$1"
}
found=0
for workflow in "$repo"/.github/workflows/*.yml; do
  while read -r state job; do
    found=$((found + 1))
    [ "$state" = ok ] \
      || { echo "$workflow: job $job runs just ci, so each of its actions/checkout steps must set fetch-depth: 0" >&2; exit 1; }
  done < <(gates "$workflow")
done
[ "$found" -gt 0 ] || { echo "no workflow job runs just ci" >&2; exit 1; }

guide="$work/wiki/guide"
mkdir -p "$guide/en" "$guide/fr"
git -C "$work" init -q
gitc() { git -C "$work" -c user.name=test -c user.email=test@example.invalid -c commit.gpgsign=false -c tag.gpgsign=false "$@"; }
gitc commit -q --allow-empty -m one

# index LANG STATUS
index() {
  printf -- '---\ntitle: App\ndescription: An app.\nstatus: %s\norder: 1\n---\n\n## About {#about}\n' "$2" >"$guide/$1/index.md"
}
# page LANG: the changelog from stdin, after its front matter (the page title in LANG)
page() {
  local title=Changelog
  [ "$1" = fr ] && title="Journal des versions"
  { printf -- '---\ntitle: %s\ndescription: What changed.\norder: 2\n---\n\n' "$title"; cat; } >"$guide/$1/changelog.md"
}
good_en() {
  page en <<'PAGE'
## Unreleased {#unreleased}

### New {#unreleased-new}

- Something, where 1 < 2 and `a <b> c` is code.

## 0.3.0 - 2026-12-02 {#v0-3-0}

### Breaking {#v0-3-0-breaking}

- Renamed: point at the new name.

### New {#v0-3-0-new}

- Something.

```text
## not a heading inside a fence
# nor an h1
<div>no raw HTML check inside a fence</div>
```

## 0.2.0 - 2026-12-01 {#v0-2-0}

### Fixed {#v0-2-0-fixed}

- Something.

## 0.1.0 - 2026-12-01 {#v0-1-0}

### New {#v0-1-0-new}

- First version.
PAGE
}
good_fr() {
  page fr <<'PAGE'
## Pas encore publié {#unreleased}

### Nouveautés {#unreleased-new}

- Quelque chose.

## 0.3.0 - 2026-12-02 {#v0-3-0}

### Changements incompatibles {#v0-3-0-breaking}

- Renommé : pointe vers le nouveau nom.

### Nouveautés {#v0-3-0-new}

- Quelque chose.

## 0.2.0 - 2026-12-01 {#v0-2-0}

### Corrections {#v0-2-0-fixed}

- Quelque chose.

## 0.1.0 - 2026-12-01 {#v0-1-0}

### Nouveautés {#v0-1-0-new}

- Première version.
PAGE
}
reset() {
  good_en; good_fr
  index en "Version 0.3.0"; index fr "Version 0.3.0"
}

cases=0
passes() {
  local name=$1
  cases=$((cases + 1))
  if ! "$check" "$guide" "$work" >"$work/out" 2>&1; then echo "test $name: refused" >&2; cat "$work/out" >&2; exit 1; fi
}
# refused NAME MESSAGE: the check fails and says MESSAGE
refused() {
  local name=$1 message=$2
  cases=$((cases + 1))
  if "$check" "$guide" "$work" >"$work/out" 2>&1; then echo "test $name: not refused" >&2; exit 1; fi
  if ! grep -qF -- "$message" "$work/out"; then
    echo "test $name: expected \"$message\", got:" >&2; cat "$work/out" >&2; exit 1
  fi
}
# edit LANG FROM TO: replace the first line FROM of LANG's changelog by TO (TO empty: drop it)
edit() {
  local file="$guide/$1/changelog.md"
  awk -v from="$2" -v to="$3" 'done || $0 != from { print; next } { done = 1; if (to != "") print to }' "$file" >"$file.new"
  if cmp -s "$file" "$file.new"; then echo "edit: \"$2\" not found in $1" >&2; exit 1; fi
  mv "$file.new" "$file"
}

# No tag at all
reset
index en Unreleased; index fr Unreleased
refused "dated sections without any tag" "no release tag is visible"
printf '## Unreleased {#unreleased}\n\n### New {#unreleased-new}\n\n- First.\n' | page en
printf '## Pas encore publié {#unreleased}\n\n### Nouveautés {#unreleased-new}\n\n- Premier.\n' | page fr
passes "never released: Unreleased only"
CHANGELOG_TAGS="" passes "never released: CHANGELOG_TAGS set but empty"
index en "Version 0.1.0"
refused "never released: status" "status must be \`status: Unreleased\`"

# Tags v0.2.0 (the oldest) and v0.3.0; 0.1.0 is older than the first tag, so it needs none
gitc tag v0.2.0
gitc tag v0.3.0
gitc tag not-a-version
reset
passes "good page"

reset; index fr "Version 0.2.0"
refused "status not the latest tag" "status must be \`status: Version 0.3.0\`"
reset; edit fr "## 0.2.0 - 2026-12-01 {#v0-2-0}" "## 0.2.0 - 2026-11-30 {#v0-2-0}"
refused "languages differ in dates" "differ in sections, dates or groups"
reset; edit en "### Fixed {#v0-2-0-fixed}" "### New {#v0-2-0-new}"
refused "languages differ in groups" "differ in sections, dates or groups"
reset; rm "$guide/fr/changelog.md"
refused "a language without its changelog" "fr/changelog.md: missing"
reset; edit en "## Unreleased {#unreleased}" "## Next {#unreleased}"
refused "Unreleased spelled otherwise in English" "write it \`## Unreleased {#unreleased}\`"
reset; edit en "## Unreleased {#unreleased}" ""; edit en "### New {#unreleased-new}" ""
edit en "## 0.1.0 - 2026-12-01 {#v0-1-0}" "## Unreleased {#unreleased}"; edit en "### New {#v0-1-0-new}" "### New {#unreleased-new}"
refused "Unreleased not first" "Unreleased must be the first section"
reset; edit en "## 0.2.0 - 2026-12-01 {#v0-2-0}" "## 0.2.0 - 2026-12-03 {#v0-2-0}"
refused "dates going up" "0.2.0 is dated after 0.3.0"
reset; edit en "## 0.1.0 - 2026-12-01 {#v0-1-0}" "## 0.4.0 - 2026-12-01 {#v0-4-0}"; edit en "### New {#v0-1-0-new}" "### New {#v0-4-0-new}"
refused "versions out of order" "0.4.0 must come after 0.2.0"
reset; edit en "## 0.1.0 - 2026-12-01 {#v0-1-0}" "## 0.2.0 - 2026-12-01 {#v0-2-0}"; edit en "### New {#v0-1-0-new}" ""
refused "a version twice" "anchor {#v0-2-0} used twice"
reset; edit en "## 0.2.0 - 2026-12-01 {#v0-2-0}" "## 0.2.0 - 2026-02-30 {#v0-2-0}"
refused "not a real date" "2026-02-30 is not a date"
reset; edit en "## 0.2.0 - 2026-12-01 {#v0-2-0}" "## 0.2.0 - 2026-12-01 {#v0-2}"
refused "wrong section anchor" "the anchor of 0.2.0 is {#v0-2-0}"
reset; edit en "## 0.2.0 - 2026-12-01 {#v0-2-0}" "## 0.2.0 - 2026-12-01"
refused "section without anchor" "a section is \`## X.Y.Z - YYYY-MM-DD {#vX-Y-Z}\`"
reset; edit en "## 0.2.0 - 2026-12-01 {#v0-2-0}" "## v0.2.0 - 2026-12-01 {#v0-2-0}"
refused "section not a version" "a section is \`## X.Y.Z - YYYY-MM-DD {#vX-Y-Z}\`"
reset; edit fr "## Pas encore publié {#unreleased}" "## Non publié {#unreleased}"
refused "Unreleased spelled otherwise in French" "write it \`## Pas encore publié {#unreleased}\`"
reset; edit en "### Fixed {#v0-2-0-fixed}" ""; edit fr "### Corrections {#v0-2-0-fixed}" ""
refused "a section with no group" "section {#v0-2-0} has no group"
reset; edit en "### Fixed {#v0-2-0-fixed}" "### Changed {#v0-2-0-changed}"
refused "group not Breaking, New or Fixed" "groups are only Breaking, New and Fixed"
reset; edit en "### Fixed {#v0-2-0-fixed}" "### Fixed {#v0-3-0-fixed}"
refused "group anchored on another section" "groups are only Breaking, New and Fixed"
reset; edit en "### Fixed {#v0-2-0-fixed}" "### Fixes {#v0-2-0-fixed}"
refused "English group title" "write it \`### Fixed {#v0-2-0-fixed}\`"
reset; edit fr "### Corrections {#v0-2-0-fixed}" "### Fixed {#v0-2-0-fixed}"
refused "French group title" "write it \`### Corrections {#v0-2-0-fixed}\`"
reset; mkdir -p "$guide/de"; index de "Version 0.3.0"; cp "$guide/en/changelog.md" "$guide/de/changelog.md"
refused "a language without known titles" "no titles known for de"
rm -r "$guide/de"
reset; edit en "### Breaking {#v0-3-0-breaking}" "### New {#v0-3-0-new}"
refused "group twice" "group {#v0-3-0-new} used twice"
reset; edit en "### Breaking {#v0-3-0-breaking}" "### Fixed {#v0-3-0-fixed}"; edit fr "### Changements incompatibles {#v0-3-0-breaking}" "### Corrections {#v0-3-0-fixed}"
refused "groups out of order" "groups go Breaking, New, Fixed"
reset; edit en "- First version." "# Changelog"
refused "an h1" "no h1 on a guide page"
reset; edit en "- First version." "#### Detail {#detail}"
refused "a level 4 heading" "only ## and ### headings"
reset; awk 'NR != 3' "$guide/en/changelog.md" >"$work/body" && mv "$work/body" "$guide/en/changelog.md"
refused "front matter without description" "front matter lacks \`description:\`"
reset; tail -n +6 "$guide/en/changelog.md" >"$work/body" && mv "$work/body" "$guide/en/changelog.md"
refused "no front matter" "no front matter"
reset; { echo; cat "$guide/en/changelog.md"; } >"$work/body" && mv "$work/body" "$guide/en/changelog.md"
refused "front matter not on the first line" "no front matter"
reset; edit en "order: 2" "order: 2\nstatus: Unreleased"
refused "unknown front matter key" "unknown front matter key \`status\`"
reset; edit en "order: 2" "order: 2\n  more text"
refused "front matter line not key: value" "front matter line is not \`key: value\`"
reset; edit en "order: 2" "order: 2\norder: 3"
refused "front matter key twice" "front matter key \`order\` given twice"
reset; edit en "title: Changelog" "title: Release notes"
refused "English page title" "title must be \`Changelog\`"
reset; edit fr "title: Journal des versions" "title: Changelog"
refused "French page title" "title must be \`Journal des versions\`"
reset; edit en "- First version." "- First <b>version</b>."
refused "raw HTML tag" "no raw HTML"
reset; edit fr "- Première version." "- Première version.</p>"
refused "raw HTML closing tag" "no raw HTML"

gitc tag v0.4.0
reset; index en "Version 0.4.0"; index fr "Version 0.4.0"
refused "a tag without its section" "tag v0.4.0 has no section"
git -C "$work" tag -d v0.4.0 >/dev/null
gitc tag -d v0.2.0 >/dev/null
gitc tag v0.1.5
reset
refused "a dated section without its tag" "section 0.2.0 has no tag v0.2.0"

# CHANGELOG_TAGS replaces git when set: git's tags (v0.1.5, v0.3.0) are ignored, and git is never started
reset
CHANGELOG_TAGS=$'v0.2.0\nv0.3.0\nnot-a-version' passes "tags from CHANGELOG_TAGS"
CHANGELOG_TAGS=$'v0.2.0\nv0.3.0' PATH="$work/no-bin" passes "CHANGELOG_TAGS needs no git"
CHANGELOG_TAGS=$'v0.2.0\nv0.3.0\nv0.4.0' refused "a CHANGELOG_TAGS tag without its section" "tag v0.4.0 has no section"
CHANGELOG_TAGS="" refused "CHANGELOG_TAGS empty: no tag" "fetch the tags (fetch-depth: 0)"

# Fences may use ~~~ as well as ```: their content is not checked
reset
cat >>"$guide/en/changelog.md" <<'PAGE'

~~~text
## not a heading inside a tilde fence
# nor an h1
<div>no raw HTML check inside a tilde fence</div>
~~~
PAGE
CHANGELOG_TAGS=$'v0.2.0\nv0.3.0' passes "a tilde fence"
reset
printf '\n~~~text\n```\n# still inside the tilde fence\n~~~\n' >>"$guide/en/changelog.md"
CHANGELOG_TAGS=$'v0.2.0\nv0.3.0' passes "a backtick line does not close a tilde fence"
reset
printf '\n~~~text\n~~~\n# an h1 after the tilde fence\n' >>"$guide/en/changelog.md"
CHANGELOG_TAGS=$'v0.2.0\nv0.3.0' refused "an h1 after a tilde fence" "no h1 on a guide page"

# CHANGELOG_TAGS is split on any whitespace, not only on new lines
reset
CHANGELOG_TAGS="v0.2.0 v0.3.0" passes "CHANGELOG_TAGS separated by spaces"
CHANGELOG_TAGS=$'v0.2.0\tv0.3.0\r\n' passes "CHANGELOG_TAGS separated by a tab, CRLF at the end"
CHANGELOG_TAGS="v0.2.0 v0.3.0 v0.4.0" refused "a space-separated tag without its section" "tag v0.4.0 has no section"

# index.md status is read from its front matter only
reset
printf -- '---\ntitle: App\ndescription: An app.\norder: 1\n---\n\nstatus: Version 0.3.0\n' >"$guide/en/index.md"
CHANGELOG_TAGS=$'v0.2.0\nv0.3.0' refused "status only in the body of index.md" "found \`none\`"
printf -- '---\ntitle: App\nstatus: Version 0.3.0\n---\n\nstatus: Version 0.2.0\n' >"$guide/en/index.md"
CHANGELOG_TAGS=$'v0.2.0\nv0.3.0' passes "a status line in the body is ignored"
printf -- 'status: Version 0.3.0\n' >"$guide/en/index.md"
CHANGELOG_TAGS=$'v0.2.0\nv0.3.0' refused "index.md without front matter" "found \`none\`"

# The workflow check reads each job and each checkout step, not the whole file
flows="$work/flows"
mkdir -p "$flows"
# gates_are NAME EXPECTED: the gates of $flows/w.yml are EXPECTED (lines joined by spaces)
gates_are() {
  cases=$((cases + 1))
  local got
  got=$(gates "$flows/w.yml" | tr '\n' ' ' | sed 's/ $//')
  [ "$got" = "$2" ] || { echo "test $1: gates \"$got\", expected \"$2\"" >&2; exit 1; }
}
cat >"$flows/w.yml" <<'YAML'
jobs:
  ci:
    runs-on: macos-26
    steps:
      - uses: actions/checkout@0000000000000000000000000000000000000000 # v7
        with:
          persist-credentials: false
          fetch-depth: 0
      - run: just ci
  other:
    steps:
      - uses: actions/checkout@0000000000000000000000000000000000000000 # v7
      - run: just build
YAML
gates_are "gate job fetches the tags, another job need not" "ok ci"
cat >"$flows/w.yml" <<'YAML'
jobs:
  ci:
    steps:
      - uses: actions/checkout@0000000000000000000000000000000000000000 # v7
      - run: just ci
  other:
    steps:
      - uses: actions/checkout@0000000000000000000000000000000000000000 # v7
        with:
          fetch-depth: 0
      - run: just build
YAML
gates_are "fetch-depth 0 in another job does not count" "bad ci"
cat >"$flows/w.yml" <<'YAML'
jobs:
  ci:
    steps:
      - uses: actions/checkout@0000000000000000000000000000000000000000 # v7
        with:
          fetch-depth: 0
      - uses: actions/checkout@0000000000000000000000000000000000000000 # v7
        with:
          path: second
      - run: |
          just lint
          just ci
YAML
gates_are "a second checkout without fetch-depth 0" "bad ci"
cat >"$flows/w.yml" <<'YAML'
jobs:
  ci:
    steps:
      - run: just ci
YAML
gates_are "a gate job with no checkout" "bad ci"
cat >"$flows/w.yml" <<'YAML'
jobs:
  build:
    steps:
      - uses: actions/checkout@0000000000000000000000000000000000000000 # v7
      - run: just ci-like
YAML
gates_are "a job that does not run just ci" ""

# git missing: a PATH without git
reset
cases=$((cases + 1))
status=0
PATH="$work/no-bin" "$check" "$guide" "$work" >"$work/out" 2>&1 || status=$?
[ "$status" -eq 2 ] || { echo "test git missing: exit $status, expected 2" >&2; cat "$work/out" >&2; exit 1; }
grep -qF "git not found" "$work/out" || { echo "test git missing: no clear message" >&2; cat "$work/out" >&2; exit 1; }

echo "changelog-check: $cases cases pass"
