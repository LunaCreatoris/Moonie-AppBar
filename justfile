# Recipes for Moonie-AppBar. `just` lists them. macOS only by nature: see the decision register.

set shell := ["bash", "-eu", "-o", "pipefail", "-c"]

# List the recipes
default:
    @just --list

# Run the tests of the decision logic (Sources/Core.swift)
[macos]
test:
    mkdir -p build
    /usr/bin/swiftc -warnings-as-errors -o build/core-tests Sources/Core.swift tests/main.swift
    ./build/core-tests

# Type-check every source with warnings as errors, and check the shell scripts
[macos]
lint:
    /usr/bin/swiftc -typecheck -warnings-as-errors Sources/*.swift
    /usr/bin/swiftc -typecheck -warnings-as-errors Sources/Core.swift tests/main.swift
    /usr/bin/swiftc -typecheck -warnings-as-errors Sources/Core.swift Sources/Views.swift tests/capture/main.swift
    nix run nixpkgs#shellcheck -- scripts/*.sh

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
    /usr/bin/swiftc -warnings-as-errors -o build/capture Sources/Core.swift Sources/Views.swift tests/capture/main.swift

# Regenerate the GUI goldens in tests/goldens (look at them before committing)
[macos]
goldens: capture-tool
    bash scripts/goldens.sh write tests/goldens

# Compare freshly drawn screens with the committed goldens; any byte of difference fails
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

# Full gate: lint, tests, goldens, build and its signature check
[macos]
ci: lint test goldens-check verify
