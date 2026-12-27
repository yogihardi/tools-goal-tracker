#!/bin/bash
# Test, build and install Focus on this Mac, stamped with its git version.
#   scripts/deploy.sh             install to /Applications and open it
#   scripts/deploy.sh --no-open   install only
# FOCUS_INSTALL_DIR installs somewhere else.
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "error: $*" >&2; exit 1; }

open_after=yes
case "${1:-}" in
  "") ;;
  --no-open) open_after=no ;;
  *) fail "unknown option: $1" ;;
esac

install_dir="${FOCUS_INSTALL_DIR:-/Applications}"
[ -d "$install_dir" ] && [ -w "$install_dir" ] || fail "can't write to $install_dir"
app="$install_dir/Focus.app"
staged="$install_dir/.Focus-new.app"
previous="$install_dir/.Focus-previous.app"
[ ! -e "$previous" ] || fail "an earlier install was interrupted. The old app is at $previous"

# Works even when xcode-select points at the Command Line Tools.
if ! xcodebuild -version >/dev/null 2>&1; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
  xcodebuild -version >/dev/null || fail "Xcode is needed to build Focus"
fi
command -v xcodegen >/dev/null || fail "xcodegen is needed: brew install xcodegen"

# On a tag: v0.2.0. After it: v0.2.0-3-gabc1234. No tags: abc1234.
# Uncommitted or untracked files add -dirty.
version="$(git describe --tags --match 'v[0-9]*' --always)"
[ -z "$(git status --porcelain)" ] || version="$version-dirty"
build_number="$(git rev-list --count HEAD)"
settings=("FOCUS_VERSION=$version" "CURRENT_PROJECT_VERSION=$build_number")
# macOS only accepts plain numbers here, so without a tag project.yml's value stays.
if [[ "$version" =~ ^v([0-9]+(\.[0-9]+){0,2}) ]]; then
  settings+=("MARKETING_VERSION=${BASH_REMATCH[1]}")
fi

echo "==> Testing"
swift test --package-path FocusCore

echo "==> Building $version"
xcodegen generate --quiet
xcodebuild -quiet -project Focus.xcodeproj -scheme Focus -configuration Release \
  -destination 'platform=macOS' -derivedDataPath build "${settings[@]}" build
built=build/Build/Products/Release/Focus.app
codesign --verify --strict "$built"
stamped="$(plutil -extract FocusVersion raw "$built/Contents/Info.plist")"
[ "$stamped" = "$version" ] || fail "the build is stamped '$stamped', not '$version'"

echo "==> Installing to $app"
rm -rf "$staged"
ditto "$built" "$staged"

# A normal quit, not a kill, so a running session is paused and saved.
running() { pgrep -f "^$app/Contents/MacOS/Focus" >/dev/null; }
if running; then
  osascript -e "tell application \"$app\" to quit" || true
  for _ in {1..20}; do running || break; sleep 0.5; done
  ! running || fail "Focus is still running. Quit it from its menu and try again."
fi

# Keep the old app until the new one is in place.
if [ -e "$app" ]; then mv "$app" "$previous"; fi
if ! mv "$staged" "$app"; then
  if [ -e "$previous" ]; then mv "$previous" "$app"; fi
  fail "the new version could not be installed"
fi
rm -rf "$previous"

echo "Installed Focus $version (build $build_number)"
if [ "$open_after" = yes ]; then open "$app"; fi
