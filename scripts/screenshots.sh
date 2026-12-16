#!/bin/sh
# Retakes the README's screenshots into screenshots/, from a demo setup in a
# throwaway home folder (CFFIXED_USER_HOME), so no one's real accounts appear.
# Opens each screen in the background and captures just its window.
set -eu
cd "$(dirname "$0")/.."
[ -d "build/AI Accounts.app" ] || sh scripts/build.sh
DEMO=$(mktemp -d)
trap 'rm -rf "$DEMO"; defaults delete io.github.luigiplr.ai-accounts.screenshots >/dev/null 2>&1 || true' EXIT
# A copy under its own bundle ID and without URL types: a throwaway home moves
# files, not preferences, so the real app's settings (window size) and link
# handlers stay untouched.
cp -R "build/AI Accounts.app" "$DEMO/Shots.app"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier io.github.luigiplr.ai-accounts.screenshots" -c "Delete :CFBundleURLTypes" "$DEMO/Shots.app/Contents/Info.plist"
codesign --force -s - "$DEMO/Shots.app" >/dev/null 2>&1
APP="$DEMO/Shots.app/Contents/MacOS/AIAccounts"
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
shot accounts - -onboarded YES
shot dock - -onboarded YES -ScreenshotDock YES -ScreenshotDockOn YES -ScreenshotFan YES
shot add-account smallest -onboarded YES -ScreenshotAddSheet YES -ScreenshotName Fieldwork -ScreenshotLogo "$DEMO/fieldwork.png"
shot settings smallest -onboarded YES -ScreenshotSettings YES
shot link-picker smallest -onboarded YES -ScreenshotLink "claude://login/callback"

# The landing page's cards, at twice the size the page shows them.
sips -Z 724 screenshots/add-account.png --out site/public/card-logos.png >/dev/null
cp screenshots/link-picker.png site/public/card-links.png
echo "site/public/card-logos.png, site/public/card-links.png"

# The landing page's hero: the main window, 2x and without its shadow, and the
# 1200x630 share image made from it.
sleep 1 # the last screenshot's copy of the app is still quitting
CFFIXED_USER_HOME="$DEMO" "$APP" -onboarded YES -ApplePersistenceIgnoreState YES >/dev/null 2>&1 &
pid=$!
sleep 3.5
"$DEMO/record" $pid 0 site/public/hero.png -
kill $pid 2>/dev/null || true
wait $pid 2>/dev/null || true
swiftc -O -o "$DEMO/og" scripts/demo/og.swift
"$DEMO/og" site/public/hero.png screenshots/icon.png "$DEMO/og.png"
# JPEG keeps them a tenth of the size.
sips -s format jpeg -s formatOptions 86 site/public/hero.png --out site/public/hero.jpg >/dev/null && rm site/public/hero.png
sips -s format jpeg -s formatOptions 88 "$DEMO/og.png" --out site/public/og.jpg >/dev/null
echo "site/public/hero.jpg, site/public/og.jpg"
