#!/bin/sh
# Retakes the README's screenshots into screenshots/, from a demo setup in a
# throwaway home folder (CFFIXED_USER_HOME), so no one's real accounts appear.
# Opens each screen in the background and captures just its window.
set -eu
cd "$(dirname "$0")/.."
[ -d "build/AI Accounts.app" ] || sh scripts/build.sh
APP="build/AI Accounts.app/Contents/MacOS/AIAccounts"
DEMO=$(mktemp -d)
trap 'rm -rf "$DEMO"' EXIT
mkdir -p screenshots "$DEMO/Library/Preferences"

srcs=$(ls Sources/*.swift | grep -v '/App.swift$')
swiftc -O -target "$(uname -m)-apple-macos14.0" -o "$DEMO/demo" $srcs scripts/demo/main.swift
CFFIXED_USER_HOME="$DEMO" "$DEMO/demo" "$DEMO/fieldwork.png" "$DEMO"
for n in personal northwind lumen; do sips -Z 160 "$DEMO/icon-$n.png" --out "site/public/dock-$n.png" >/dev/null; done

cat > "$DEMO/winid.swift" <<'SWIFT'
import CoreGraphics
let pid = Int(CommandLine.arguments[1])!
// On-screen windows, frontmost first, so a sheet wins over its window.
let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as! [[String: Any]]
for w in list where (w["kCGWindowOwnerPID"] as? Int) == pid && (w["kCGWindowLayer"] as? Int) == 0
    && ((w["kCGWindowBounds"] as? [String: Any])?["Height"] as? Double ?? 0) > 100 {
    print(w["kCGWindowNumber"]!)
}
SWIFT
swiftc -O -o "$DEMO/winid" "$DEMO/winid.swift"

shot() { # shot <name> <smallest|-> <args...>: launch, then capture its window with ScreenCaptureKit
  out=$1; pick=$2; shift 2
  CFFIXED_USER_HOME="$DEMO" "$APP" -ApplePersistenceIgnoreState YES "$@" >/dev/null 2>&1 &
  pid=$!
  sleep 3.5 # let the window settle and its entrance animations finish
  if "$DEMO/record" $pid 0 "screenshots/$out.png" "$pick" && [ -s "screenshots/$out.png" ]; then
    sips -Z 1400 "screenshots/$out.png" >/dev/null # keep the repo light
    echo "screenshots/$out.png"
  else
    echo "screenshots/$out.png: no window" >&2
  fi
  kill $pid 2>/dev/null || true
  wait $pid 2>/dev/null || true
}

swiftc -O -o "$DEMO/record" scripts/demo/record.swift
shot welcome - -onboarded NO -OnboardingStartPage 0
shot setup - -onboarded NO -OnboardingStartPage 1 -ScreenshotPermission blocked
shot accounts - -onboarded YES -ScreenshotDockOn YES
shot add-account smallest -onboarded YES -ScreenshotAddSheet YES -ScreenshotName Fieldwork -ScreenshotLogo "$DEMO/fieldwork.png"

# demo.gif: the main window playing its Dock options, captured with
# ScreenCaptureKit (only this app's window, whatever else is on screen).
swiftc -O -o "$DEMO/gif" scripts/demo/gif.swift
mkdir -p "$DEMO/frames"
sleep 1 # the last screenshot's copy of the app is still quitting
CFFIXED_USER_HOME="$DEMO" "$APP" -ApplePersistenceIgnoreState YES -onboarded YES -ScreenshotDemo YES >/dev/null 2>&1 &
pid=$!
sleep 1
"$DEMO/record" $pid 5.6 "$DEMO/frames"
kill $pid 2>/dev/null || true
wait $pid 2>/dev/null || true
# Every other frame (about 12 a second) keeps the README's GIF a few MB.
"$DEMO/gif" screenshots/demo.gif 800 $(ls "$DEMO"/frames/*.png | awk 'NR % 2 == 1')

# demo.mp4 for the landing page: the same demo as a 2x, 60 fps H.264 video.
swiftc -O -o "$DEMO/record-video" scripts/demo/record-video.swift
CFFIXED_USER_HOME="$DEMO" "$APP" -ApplePersistenceIgnoreState YES -onboarded YES -ScreenshotDemo YES >/dev/null 2>&1 &
pid=$!
"$DEMO/record-video" $pid 6 site/public/demo.mp4
kill $pid 2>/dev/null || true
wait $pid 2>/dev/null || true
echo "site/public/demo.mp4"
swiftc -O -o "$DEMO/poster" scripts/demo/poster.swift
"$DEMO/poster" site/public/demo.mp4 site/public/demo-poster.png site/public/og.png
sips -s format jpeg -s formatOptions 82 site/public/demo-poster.png --out site/public/demo-poster.jpg >/dev/null && rm site/public/demo-poster.png
echo "site/public/demo-poster.jpg, site/public/og.png"
echo "screenshots/demo.gif ($(ls "$DEMO"/frames | wc -l | tr -d ' ') frames)"

