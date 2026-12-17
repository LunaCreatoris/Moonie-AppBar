# Recipes for Moonie-AppBar. `just` lists them. macOS only by nature: see the decision register.

set shell := ["bash", "-eu", "-o", "pipefail", "-c"]

version := trim(read("VERSION"))
# The release asset: the app, zipped by ditto (the signature lives in the bundle; no extended attributes, no AppleDouble files)
package_zip := "build/Moonie-AppBar-" + version + ".zip"

# List the recipes
default:
    @just --list

# Run the tests of the decision logic (Sources/Core.swift, Sources/UpdateCheck.swift, Sources/UpdateController.swift), of the workflow check, of the goldens script and of the changelog check
[macos]
test: changelog-tool
    mkdir -p build
    /usr/bin/swiftc -warnings-as-errors -o build/core-tests Sources/Core.swift Sources/UpdateCheck.swift Sources/UpdateController.swift tests/main.swift tests/UpdateCheckTests.swift tests/UpdateControllerTests.swift
    ./build/core-tests
    bash tests/check-workflows.sh
    bash tests/goldens.sh
    bash tests/changelog-check.sh

# Build the changelog check (scripts/changelog-check.swift) as build/changelog-check
[macos]
changelog-tool:
    mkdir -p build
    /usr/bin/swiftc -warnings-as-errors -module-name ChangelogCheck -o build/changelog-check scripts/changelog-check.swift

# Check the guide's changelog pages: same sections in every language, newest first, one section per release tag, status = latest tag
[macos]
changelog-check: changelog-tool
    @git --version >/dev/null || { echo "changelog-check: git is required, it reads the release tags" >&2; exit 2; }
    ./build/changelog-check wiki/guide .

# Download the pinned linters (ShellCheck, actionlint) into build/tools, checked against their SHA-256
[macos]
lint-tools:
    bash scripts/lint-tools.sh build/tools

# Type-check every source with warnings as errors, check the shell scripts and the GitHub Actions workflows
[macos]
lint: lint-tools
    /usr/bin/swiftc -typecheck -warnings-as-errors Sources/*.swift
    /usr/bin/swiftc -typecheck -warnings-as-errors Sources/Core.swift Sources/UpdateCheck.swift Sources/UpdateController.swift tests/main.swift tests/UpdateCheckTests.swift tests/UpdateControllerTests.swift
    /usr/bin/swiftc -typecheck -warnings-as-errors Sources/Core.swift Sources/UpdateCheck.swift Sources/UpdateController.swift Sources/Views.swift tests/capture/main.swift
    /usr/bin/swiftc -typecheck -warnings-as-errors -module-name ChangelogCheck scripts/changelog-check.swift
    build/tools/shellcheck scripts/*.sh tests/*.sh
    build/tools/actionlint -shellcheck build/tools/shellcheck
    bash scripts/check-workflows.sh .github/workflows

# Derive Resources/AppIcon.icns from the guide's mark (wiki/guide/mark.svg); run again when the mark changes
[macos]
icon:
    bash scripts/icon.sh wiki/guide/mark.svg Resources/AppIcon.icns

# Build build/Moonie-AppBar.app
[macos]
build:
    bash scripts/build.sh build

# Build, then start the app from build/ (quit it from its right-click menu)
[macos]
run: build
    open build/Moonie-AppBar.app

# Print every managed menu bar icon and where it is (needs the Accessibility permission)
[macos]
list: build
    build/Moonie-AppBar.app/Contents/MacOS/Moonie-AppBar --list

# Check the built app is signed with the hardened runtime (without it, code injected into the
# trusted binary would inherit its Accessibility permission)
[macos]
verify: build
    /usr/bin/codesign -dv build/Moonie-AppBar.app 2>&1 | grep 'flags=.*runtime' >/dev/null \
      || { echo "Moonie-AppBar.app lacks the hardened runtime" >&2; exit 1; }
    /usr/bin/codesign --verify --deep --strict build/Moonie-AppBar.app

# Build the screen capture tool (tests/capture): every screen drawn with fixed data
[macos]
capture-tool:
    mkdir -p build
    /usr/bin/swiftc -warnings-as-errors -o build/capture Sources/Core.swift Sources/UpdateCheck.swift Sources/UpdateController.swift Sources/Views.swift tests/capture/main.swift

# Regenerate the GUI goldens and their MACOS_VERSION (the reference set comes from the goldens workflow on GitHub)
[macos]
goldens: capture-tool
    bash scripts/goldens.sh write tests/goldens

# Zip the built app for a release (build/Moonie-AppBar-<version>.zip), as the release workflow attaches it
[macos]
package: build
    rm -f {{package_zip}}
    /usr/bin/ditto -c -k --norsrc --noextattr --noacl --keepParent build/Moonie-AppBar.app {{package_zip}}
    @echo {{package_zip}}

# Compare the screens with the goldens byte for byte; on another macOS major.minor it skips, or fails with GOLDENS_REQUIRED=1
[macos]
goldens-check: capture-tool
    bash scripts/goldens.sh check tests/goldens

# Draw the screens twice and compare: a flaky golden is a bug in the capture
[macos]
goldens-stability: capture-tool
    bash scripts/goldens.sh stability tests/goldens

# Refuse private details in the tracked files before publishing (PRIVATE_WORDS_FILE: local list, never committed)
[macos]
privacy-check:
    bash scripts/privacy-check.sh

# Full gate, the same on a Mac and on GitHub Actions: lint (workflows included), tests, changelog, goldens, build and its signature check
[macos]
ci: lint test changelog-check goldens-check verify
