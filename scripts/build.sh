#!/bin/sh
# Build "AI Accounts.app" (universal, ad-hoc signed) into build/.
# Needs only Apple's Command Line Tools: xcode-select --install
# The release workflow signs it with a Developer ID and notarizes it (README, Releasing).
set -eu
cd "$(dirname "$0")/.."
version=$(cat VERSION)
name="AI Accounts"
app="build/$name.app"
rm -rf build && mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/obj

for arch in arm64 x86_64; do
  swiftc -O -parse-as-library -target "$arch-apple-macos14.0" -o "build/obj/app-$arch" Sources/*.swift
done
lipo -create build/obj/app-arm64 build/obj/app-x86_64 -output "$app/Contents/MacOS/AIAccounts"

cp assets/AppIcon.icns "$app/Contents/Resources/"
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
