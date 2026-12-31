#!/bin/bash
# Captures the README screenshots: four from an iOS simulator and one from the Mac app.
# Usage: ./scripts/screenshots.sh [simulator-udid]   (defaults to the booted simulator)
# The Mac capture needs an unlocked screen and Screen Recording permission for the terminal.
set -euo pipefail
cd "$(dirname "$0")/.."

DEVICE="${1:-booted}"
OUT="docs/screenshots"
DERIVED="${TMPDIR:-/tmp}/ShoesBall-screenshots"
BUNDLE="dev.ividi.ShoesBall"
mkdir -p "$OUT"

if [ "$DEVICE" = "booted" ]; then
  DESTINATION="generic/platform=iOS Simulator"
else
  DESTINATION="id=$DEVICE"
fi
xcodebuild -project ShoesBall.xcodeproj -scheme ShoesBall -configuration Debug \
  -destination "$DESTINATION" -derivedDataPath "$DERIVED" build -quiet
xcrun simctl install "$DEVICE" "$DERIVED/Build/Products/Debug-iphonesimulator/ShoesBall.app"

# name, seconds to wait before the capture, then the launch arguments
capture() {
  local name="$1" wait="$2"
  shift 2
  xcrun simctl terminate "$DEVICE" "$BUNDLE" >/dev/null 2>&1 || true
  xcrun simctl launch "$DEVICE" "$BUNDLE" -uiTesting -skipSplash -language en "$@" >/dev/null
  sleep "$wait"
  xcrun simctl io "$DEVICE" screenshot "$OUT/$name.png" >/dev/null
  echo "$OUT/$name.png"
}

capture home 4 -appearance light
capture match 22 -screen watch
capture manager 14 -managerDemo -managerAdvance 3 -managerTab squad
capture player 14 -playerDemo -playerAdvance 3 -playerTab home
xcrun simctl terminate "$DEVICE" "$BUNDLE" >/dev/null 2>&1 || true

# The Mac window, found by the process that owns it.
xcodebuild -project ShoesBall.xcodeproj -scheme ShoesBall -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath "$DERIVED" CODE_SIGNING_ALLOWED=NO build -quiet
"$DERIVED/Build/Products/Debug/ShoesBall.app/Contents/MacOS/ShoesBall" -uiTesting -skipSplash -language en -screen watch >/dev/null 2>&1 &
MAC_PID=$!
trap 'kill "$MAC_PID" >/dev/null 2>&1 || true' EXIT
sleep 22
WINDOW=$(swift - "$MAC_PID" <<'SWIFT'
import CoreGraphics
import Foundation
let pid = Int(CommandLine.arguments[1]) ?? 0
let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
// The app owns its menu bar as well: the game is its largest window.
func area(_ window: [String: Any]) -> Double {
    let bounds = window[kCGWindowBounds as String] as? [String: Double] ?? [:]
    return (bounds["Width"] ?? 0) * (bounds["Height"] ?? 0)
}
let own = windows.filter { ($0[kCGWindowOwnerPID as String] as? Int) == pid }
if let window = own.max(by: { area($0) < area($1) }), let number = window[kCGWindowNumber as String] as? Int {
    print(number)
}
SWIFT
)
if [ -n "$WINDOW" ] && screencapture -x -o -l "$WINDOW" "$OUT/mac-match.png" 2>/dev/null; then
  echo "$OUT/mac-match.png"
else
  echo "Mac capture skipped: unlock the screen and allow Screen Recording, then run again." >&2
fi
