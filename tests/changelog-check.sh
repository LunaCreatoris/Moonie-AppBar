#!/usr/bin/env bash
# Tests of scripts/changelog-check.swift (built as build/changelog-check by `just changelog-tool`): the repository's
# own guide passes; in a scratch repository with a two-language guide, a good page passes and each kind of fault is
# refused with its message (languages out of step, order, dates, groups, anchors, tags, status), with and without
# release tags; and the CI checkout fetches the tags.
#
#   tests/changelog-check.sh
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
check="$repo/build/changelog-check"
[ -x "$check" ] || { echo "build/changelog-check missing: run just changelog-tool" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

(cd "$repo" && "$check" wiki/guide . >/dev/null)
# The CI checkout must bring the tags, or the check sees none
grep -qE '^ +fetch-depth: 0$' "$repo/.github/workflows/ci.yml" \
  || { echo "ci.yml: actions/checkout must set fetch-depth: 0 so the release tags are visible" >&2; exit 1; }

guide="$work/wiki/guide"
mkdir -p "$guide/en" "$guide/fr"
git -C "$work" init -q
gitc() { git -C "$work" -c user.name=test -c user.email=test@example.invalid -c commit.gpgsign=false -c tag.gpgsign=false "$@"; }
gitc commit -q --allow-empty -m one

# index LANG STATUS
index() {
  printf -- '---\ntitle: App\ndescription: An app.\nstatus: %s\norder: 1\n---\n\n## About {#about}\n' "$2" >"$guide/$1/index.md"
}
# page LANG: the changelog from stdin, after its front matter
page() {
  { printf -- '---\ntitle: Changelog\ndescription: What changed.\norder: 2\n---\n\n'; cat; } >"$guide/$1/changelog.md"
}
good_en() {
  page en <<'PAGE'
## Unreleased {#unreleased}

### New {#unreleased-new}

- Something.

## 0.3.0 - 2026-12-02 {#v0-3-0}

### Breaking {#v0-3-0-breaking}

- Renamed: point at the new name.

### New {#v0-3-0-new}

- Something.

```text
## not a heading inside a fence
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
## Non publié {#unreleased}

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
page en <<<'## Unreleased {#unreleased}'
page fr <<<'## Non publié {#unreleased}'
passes "never released: Unreleased only"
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
reset; edit en "### Fixed {#v0-2-0-fixed}" "### Changed {#v0-2-0-changed}"
refused "group not Breaking, New or Fixed" "groups are only Breaking, New and Fixed"
reset; edit en "### Fixed {#v0-2-0-fixed}" "### Fixed {#v0-3-0-fixed}"
refused "group anchored on another section" "groups are only Breaking, New and Fixed"
reset; edit en "### Fixed {#v0-2-0-fixed}" "### Fixes {#v0-2-0-fixed}"
refused "English group title" "write it \`### Fixed {#v0-2-0-fixed}\`"
reset; edit fr "### Corrections {#v0-2-0-fixed}" "### Fixed {#v0-2-0-fixed}"
refused "French group title" "write it \`### Corrections {#v0-2-0-fixed}\`"
reset; mkdir -p "$guide/de"; index de "Version 0.3.0"; cp "$guide/en/changelog.md" "$guide/de/changelog.md"
refused "a language without known group titles" "no group titles known for the language de"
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

gitc tag v0.4.0
reset; index en "Version 0.4.0"; index fr "Version 0.4.0"
refused "a tag without its section" "tag v0.4.0 has no section"
git -C "$work" tag -d v0.4.0 >/dev/null
gitc tag -d v0.2.0 >/dev/null
gitc tag v0.1.5
reset
refused "a dated section without its tag" "section 0.2.0 has no tag v0.2.0"

# git missing: a PATH without git
reset
cases=$((cases + 1))
if PATH="$work/no-bin" "$check" "$guide" "$work" >"$work/out" 2>&1; then echo "test git missing: not refused" >&2; exit 1; fi
grep -qF "git not found" "$work/out" || { echo "test git missing: no clear message" >&2; cat "$work/out" >&2; exit 1; }

echo "changelog-check: $cases cases pass"
