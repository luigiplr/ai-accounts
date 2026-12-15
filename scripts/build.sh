#!/bin/sh
# Build "AI Accounts.app" (universal, ad-hoc signed) into build/.
# Needs only Apple's Command Line Tools: xcode-select --install
# The release workflow signs it with a Developer ID and notarizes it (README, Releasing).
set -eu
# The physical path: the App Intents tool matches source files by path, and trips
# over a symlinked one, like a worktree under /var/folders (really /private/var).
cd "$(dirname "$0")/.." && cd "$(pwd -P)"
version=$(cat VERSION)
name="AI Accounts"
app="build/$name.app"
rm -rf build && mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/obj

# The compiler also writes out the App Intents' constant values (Intents.swift),
# for the metadata step below.
echo '["AppIntent","AppEntity","EntityQuery","EnumerableEntityQuery","AppShortcutsProvider","AppEnum","TransientEntity","DynamicOptionsProvider"]' > build/obj/intents.json
for arch in arm64 x86_64; do
  swiftc -O -wmo -parse-as-library -module-name AIAccounts -target "$arch-apple-macos14.0" \
    -emit-const-values-path "build/obj/app-$arch.swiftconstvalues" \
    -Xfrontend -const-gather-protocols-file -Xfrontend build/obj/intents.json \
    -o "build/obj/app-$arch" Sources/*.swift
done
lipo -create build/obj/app-arm64 build/obj/app-x86_64 -output "$app/Contents/MacOS/AIAccounts"

cp assets/AppIcon.icns "$app/Contents/Resources/"

# Shortcuts, Siri and Spotlight find the app's actions in Metadata.appintents,
# made by Xcode's App Intents metadata processor. The Command Line Tools don't
# have it; without it the app works the same but offers no actions.
if processor=$(xcrun --find appintentsmetadataprocessor 2>/dev/null) && xcode=$(xcodebuild -version 2>/dev/null); then
  ls "$PWD"/Sources/*.swift > build/obj/sources.txt
  echo "$PWD/build/obj/app-arm64.swiftconstvalues" > build/obj/constvalues.txt
  "$processor" --output "$app/Contents/Resources" --module-name AIAccounts \
    --toolchain-dir "$(dirname "$(dirname "$(dirname "$(xcrun --find swiftc)")")")" \
    --sdk-root "$(xcrun --show-sdk-path)" --xcode-version "$(echo "$xcode" | awk '/Build version/ { print $3 }')" \
    --platform-family macOS --deployment-target 14.0 --target-triple arm64-apple-macos14.0 \
    --source-file-list build/obj/sources.txt --swift-const-vals-list build/obj/constvalues.txt \
    2> build/obj/appintents.log || { cat build/obj/appintents.log >&2; exit 1; }
else
  echo "note: no Xcode, so no Shortcuts actions (Metadata.appintents)" >&2
fi

# Each provider's icon, for the setup and hero stacks when that app isn't installed.
cp assets/providers/provider-*.png "$app/Contents/Resources/"

cat > "$app/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>io.github.luigiplr.ai-accounts</string>
  <key>CFBundleName</key><string>$name</string>
  <key>CFBundleDisplayName</key><string>$name</string>
  <key>CFBundleExecutable</key><string>AIAccounts</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$version</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>CFBundleURLTypes</key>
  <array>
    <dict>
      <key>CFBundleURLName</key><string>AI Accounts</string>
      <key>CFBundleURLSchemes</key><array><string>ai-accounts</string></array>
    </dict>
    <dict>
      <key>CFBundleURLName</key><string>Claude links, passed on to the right account</string>
      <key>CFBundleURLSchemes</key><array><string>claude</string><string>msauth.com.anthropic.claudefordesktop</string></array>
    </dict>
    <dict>
      <key>CFBundleURLName</key><string>Kimi links, passed on to the right account</string>
      <key>CFBundleURLSchemes</key><array><string>kimi</string><string>kimi-work</string></array>
    </dict>
    <dict>
      <key>CFBundleURLName</key><string>ChatGPT links, passed on to the right account</string>
      <key>CFBundleURLSchemes</key><array><string>codex</string></array>
    </dict>
    <dict>
      <key>CFBundleURLName</key><string>Vibe links, passed on to the right account</string>
      <key>CFBundleURLSchemes</key><array><string>lechat</string></array>
    </dict>
    <dict>
      <key>CFBundleURLName</key><string>Cursor links, passed on to the right account</string>
      <key>CFBundleURLSchemes</key><array><string>cursor</string></array>
    </dict>
    <dict>
      <key>CFBundleURLName</key><string>Devin links, passed on to the right account</string>
      <key>CFBundleURLSchemes</key><array><string>devin</string><string>windsurf</string></array>
    </dict>
    <dict>
      <key>CFBundleURLName</key><string>Qwen links, passed on to the right account</string>
      <key>CFBundleURLSchemes</key><array><string>qwen</string></array>
    </dict>
    <dict>
      <key>CFBundleURLName</key><string>DeepSeek Harness links, passed on to the right account</string>
      <key>CFBundleURLSchemes</key><array><string>dsh</string></array>
    </dict>
  </array>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHumanReadableCopyright</key><string>© 2026 Luigi Poole. MIT License. Not made by or affiliated with Anthropic.</string>
</dict>
</plist>
EOF

codesign --force --deep --sign - "$app"
echo "built $app ($version)"
