#!/bin/bash
set -e

DIR="$(cd "$(dirname "$0")" && pwd)"
APP_LOCAL="$DIR/NotchDisplay.app"
APP_DEST="/Applications/NotchDisplay.app"
VER="$(python3 -c "import json; print(json.load(open('$DIR/version.json'))['version'])")"

echo "NotchDisplay v${VER} derleniyor..."
mkdir -p "$APP_LOCAL/Contents/MacOS" "$APP_LOCAL/Contents/Resources"

if [ ! -f "$DIR/assets/AppIcon.icns" ]; then
  swift "$DIR/scripts/generate_appicon.swift"
fi
cp "$DIR/assets/AppIcon.icns" "$APP_LOCAL/Contents/Resources/AppIcon.icns"

cat > "$APP_LOCAL/Contents/Info.plist" <<EOF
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
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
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
EOF

swiftc -O -parse-as-library \
  -framework Cocoa \
  -framework SwiftUI \
  -framework CoreGraphics \
  -framework ColorSync \
  -framework IOKit \
  -framework CoreAudio \
  -framework AudioToolbox \
  -framework EventKit \
  -framework ApplicationServices \
  "$DIR/Sources/DisplayEngine.swift" \
  "$DIR/Sources/BrightnessEngine.swift" \
  "$DIR/Sources/AudioEngine.swift" \
  "$DIR/Sources/RuleStore.swift" \
  "$DIR/Sources/OSDHUDWindow.swift" \
  "$DIR/Sources/NotchHubWindow.swift" \
  "$DIR/Sources/MediaKeyEngine.swift" \
  "$DIR/Sources/AppUI.swift" \
  -o "$APP_LOCAL/Contents/MacOS/NotchDisplay"

codesign --force --deep --sign - "$APP_LOCAL"
codesign --verify --deep --strict --verbose "$APP_LOCAL"

pkill -x NotchDisplay 2>/dev/null || true
rm -rf "$APP_DEST"
cp -R "$APP_LOCAL" "$APP_DEST"

rm -f "$DIR/NotchDisplay-v3.0-macOS.zip"
ditto -c -k --sequesterRsrc --keepParent "$APP_LOCAL" "$DIR/NotchDisplay-v3.0-macOS.zip"

echo ""
echo "Kurulum tamamlandı: $APP_DEST"
echo "Başlatmak için: open \"$APP_DEST\""
