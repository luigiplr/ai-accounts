#!/bin/sh
# Packs the app into a drag-to-install disk image:
#   sh scripts/make-dmg.sh "build/AI Accounts.app" build/ai-accounts-mac.dmg
# The window shows the app, an arrow and Applications over assets/dmg-background.tiff, with
# the app's icon on the volume. dmgbuild (pinned in scripts/dmg-requirements.txt) writes the
# window's layout itself, with no Finder or AppleScript, so it runs on a build machine with
# no one logged in. Needs macOS 14 or later and Python 3.11 or later (python3, or $PYTHON).
# It doesn't sign the image; the release signs and notarizes it (README, Releasing).
set -eu
[ $# -eq 2 ] || { echo "usage: make-dmg.sh <app> <out.dmg>" >&2; exit 2; }
app=$1 out=$2
root=$(cd "$(dirname "$0")/.." && pwd)
[ -f "$app/Contents/Info.plist" ] || { echo "make-dmg: $app is not an app bundle" >&2; exit 1; }

python=${PYTHON:-python3}
"$python" -c 'import sys; sys.exit(sys.version_info < (3, 11))' 2>/dev/null \
  || { echo "make-dmg: dmgbuild needs Python 3.11 or later; set PYTHON to one" >&2; exit 1; }

# dmgbuild in its own virtualenv, installed from the pinned wheels and checked against their hashes.
reqs="$root/scripts/dmg-requirements.txt"
want=$(sed -n 's/^dmgbuild==\([0-9.]*\).*/\1/p' "$reqs")
venv=${DMG_VENV:-$root/build/dmg-venv}
if [ "$("$venv/bin/dmgbuild" --version 2>/dev/null)" != "dmgbuild $want" ]; then
  rm -rf "$venv"
  "$python" -m venv "$venv"
  "$venv/bin/pip" install --quiet --disable-pip-version-check --require-hashes --no-deps --only-binary :all: -r "$reqs"
fi

mkdir -p "$(dirname "$out")"
rm -f "$out"
"$venv/bin/dmgbuild" -s "$root/scripts/dmg-settings.py" \
  -D app="$app" -D background="$root/assets/dmg-background.tiff" -D volume_icon="$root/assets/AppIcon.icns" \
  "AI Accounts" "$out"
echo "built $out"
