#!/bin/sh
# Retakes the README's screenshots into screenshots/, from a demo setup in a
# throwaway home folder (CFFIXED_USER_HOME), so no one's real accounts appear.
# Opens each screen in the background and captures just its window.
set -eu
cd "$(dirname "$0")/.."
[ -d "build/Accounts for Claude Desktop.app" ] || sh scripts/build.sh
APP="build/Accounts for Claude Desktop.app/Contents/MacOS/AccountsForClaude"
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

shot() { # shot <name> <args...>: launch, wait, capture the frontmost window of that process
  out=$1; shift
  CFFIXED_USER_HOME="$DEMO" "$APP" "$@" >/dev/null 2>&1 &
  pid=$!
  win=""
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    sleep 1
    win=$("$DEMO/winid" $pid | head -1)
    [ -n "$win" ] && break
  done
  sleep 2.5 # let the entrance animations settle
  if [ -n "$win" ]; then
    screencapture -l "$win" -x "screenshots/$out.png"
    sips -Z 1400 "screenshots/$out.png" >/dev/null # keep the repo light
    echo "screenshots/$out.png"
  fi
  kill $pid 2>/dev/null || true
  wait $pid 2>/dev/null || true
}

shot welcome -onboarded NO -OnboardingStartPage 0
shot setup -onboarded NO -OnboardingStartPage 1 -ScreenshotPermission blocked
shot accounts -onboarded YES -ScreenshotDockOn YES
shot add-account -onboarded YES -ScreenshotAddSheet YES -ScreenshotName Fieldwork -ScreenshotLogo "$DEMO/fieldwork.png"

# demo.gif: the main window playing its Dock options, captured with
# ScreenCaptureKit (only this app's window, whatever else is on screen).
swiftc -O -o "$DEMO/gif" scripts/demo/gif.swift
swiftc -O -o "$DEMO/record" scripts/demo/record.swift
mkdir -p "$DEMO/frames"
CFFIXED_USER_HOME="$DEMO" "$APP" -onboarded YES -ScreenshotDemo YES >/dev/null 2>&1 &
pid=$!
"$DEMO/record" $pid 5.6 "$DEMO/frames"
kill $pid 2>/dev/null || true
wait $pid 2>/dev/null || true
# Every other frame (about 12 a second) keeps the README's GIF a few MB.
"$DEMO/gif" screenshots/demo.gif 800 $(ls "$DEMO"/frames/*.png | awk 'NR % 2 == 1')

# demo.mp4 for the landing page: the same demo as a 2x, 60 fps H.264 video.
swiftc -O -o "$DEMO/record-video" scripts/demo/record-video.swift
CFFIXED_USER_HOME="$DEMO" "$APP" -onboarded YES -ScreenshotDemo YES >/dev/null 2>&1 &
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

