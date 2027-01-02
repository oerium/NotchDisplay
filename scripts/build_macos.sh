#!/bin/bash
# NotchDisplay macOS Universal derlemesi — yerel kur.sh ve GitHub Actions aynı betiği kullanır (L1, C5)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${OUT_DIR:-$ROOT/dist-macos}"
VER="$(python3 -c "import json; print(json.load(open('$ROOT/version.json'))['version'])")"
JSON_BUILD="$(python3 -c "import json; v = json.load(open('$ROOT/version.json')).get('build'); print('' if v is None else v)")"
BUILD_NUM="${BUILD_NUM:-${JSON_BUILD:-$(echo "$VER" | awk -F. '{printf "%d%02d%02d", $1, $2, $3}')}}"
APP="$OUT/NotchDisplay.app"

echo "==> NotchDisplay v${VER} (build ${BUILD_NUM}) macOS Universal derleniyor..."
rm -rf "$APP" "$OUT/build-bin"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$OUT/build-bin"

if [ ! -f "$ROOT/assets/AppIcon.icns" ]; then
  swift "$ROOT/scripts/generate_appicon.swift"
fi
cp "$ROOT/assets/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>tr</string>
    <key>CFBundleDisplayName</key>
    <string>NotchDisplay</string>
    <key>CFBundleExecutable</key>
    <string>NotchDisplay</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.notchdisplay.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>NotchDisplay</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VER}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUM}</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSCalendarsUsageDescription</key>
    <string>NotchDisplay Dinamik Çentik içinde yaklaşan takvim etkinliklerinizi göstermek için takvim erişimi ister.</string>
    <key>NSCalendarsFullAccessUsageDescription</key>
    <string>NotchDisplay Dinamik Çentik içinde yaklaşan takvim etkinliklerinizi göstermek için takvim erişimi ister.</string>
    <key>NSAppleEventsUsageDescription</key>
    <string>NotchDisplay Dinamik Çentik üzerinde YouTube, Facebook, Spotify ve Apple Music oynatma bilgilerini göstermek için tarayıcı ve müzik uygulamalarıyla iletişim kurar.</string>
</dict>
</plist>
PLIST

SRCS=(
  "$ROOT/Sources/DisplayEngine.swift" "$ROOT/Sources/BrightnessEngine.swift" "$ROOT/Sources/AudioEngine.swift"
  "$ROOT/Sources/OSDHUDWindow.swift" "$ROOT/Sources/NotchHubWindow.swift" "$ROOT/Sources/MediaKeyEngine.swift"
  "$ROOT/Sources/TrackpadGestureEngine.swift" "$ROOT/Sources/ScreenshotShelfWindow.swift" "$ROOT/Sources/RuleStore.swift" "$ROOT/Sources/AppUI.swift"
)
FRAMEWORKS=(
  -framework Cocoa -framework SwiftUI -framework CoreGraphics
  -framework ColorSync -framework CoreAudio -framework AudioToolbox
  -framework IOKit -framework EventKit -framework ApplicationServices
)

swiftc -O -parse-as-library -swift-version 5 -target arm64-apple-macos14.0 "${FRAMEWORKS[@]}" "${SRCS[@]}" -o "$OUT/build-bin/NotchDisplay-arm64"
swiftc -O -parse-as-library -swift-version 5 -target x86_64-apple-macos14.0 "${FRAMEWORKS[@]}" "${SRCS[@]}" -o "$OUT/build-bin/NotchDisplay-x86_64"
lipo -create -output "$APP/Contents/MacOS/NotchDisplay" "$OUT/build-bin/NotchDisplay-arm64" "$OUT/build-bin/NotchDisplay-x86_64"
rm -rf "$OUT/build-bin"

codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict --verbose "$APP"

ZIP="$OUT/NotchDisplay-v${VER}-macOS.zip"
DMG="$OUT/NotchDisplay-v${VER}-macOS.dmg"
rm -f "$ZIP" "$DMG"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"

STAGE="$OUT/dmg-stage"
rm -rf "$STAGE"; mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
for attempt in 1 2 3; do
  if hdiutil create -volname "NotchDisplay" -srcfolder "$STAGE" -ov -format UDZO "$DMG"; then break; fi
  [ "$attempt" -eq 3 ] && exit 1
  sleep 3
done
rm -rf "$STAGE"
echo "==> Hazır: $ZIP"
