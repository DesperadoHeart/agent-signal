#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build dist
sdk_path="$(xcrun --sdk macosx --show-sdk-path)"
architectures="${ARCHS:-arm64 x86_64}"
sources=(Sources/*.swift)
for architecture in $architectures; do
  xcrun swiftc -swift-version 5 -O -parse-as-library \
    -sdk "$sdk_path" -target "$architecture-apple-macos13.0" \
    -module-cache-path "${TMPDIR:-/tmp}/agent-signal-module-cache" \
    "${sources[@]}" -lsqlite3 -framework Network -framework Metal -framework QuartzCore -o ".build/AgentSignal-$architecture"
done
rm -rf "dist/Codex Signal.app" "dist/Codex-Signal-2.0.0-macOS.zip"
app_path="dist/Agent Signal.app"
mkdir -p "$app_path/Contents/MacOS" "$app_path/Contents/Resources" .build/AppIcon.iconset
binaries=()
for architecture in $architectures; do binaries+=(".build/AgentSignal-$architecture"); done
if [ "${#binaries[@]}" -gt 1 ]; then
  xcrun lipo -create "${binaries[@]}" -output "$app_path/Contents/MacOS/AgentSignal"
else
  cp "${binaries[0]}" "$app_path/Contents/MacOS/AgentSignal"
fi
cp Resources/Info.plist "$app_path/Contents/Info.plist"
xcrun swift -module-cache-path "${TMPDIR:-/tmp}/agent-signal-module-cache" scripts/make-icon.swift .build/AppIcon.iconset
xcrun iconutil -c icns .build/AppIcon.iconset -o "$app_path/Contents/Resources/AppIcon.icns"
cp INSTALL.zh-CN.md dist/安装说明.txt
codesign --force --sign - "$app_path"
codesign --verify --deep --strict "$app_path"
app_version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
archive="dist/Agent-Signal-${app_version}-macOS.zip"
staging=".build/package"
rm -rf "$staging"
mkdir -p "$staging"
cp -R "$app_path" "$staging/"
cp INSTALL.zh-CN.md "$staging/安装说明.txt"
ditto -c -k --sequesterRsrc --keepParent "$staging" "$archive"
echo "Built: $app_path"
echo "Share: $archive"
