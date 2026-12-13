#!/bin/bash
set -e

DIR="$(cd "$(dirname "$0")" && pwd)"
APP_LOCAL="$DIR/Monitör Stüdyo.app"
APP_DEST="/Applications/Monitör Stüdyo.app"

echo "Monitör Stüdyo v3.0.0 derleniyor..."
mkdir -p "$APP_LOCAL/Contents/MacOS" "$APP_LOCAL/Contents/Resources"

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
  -o "$APP_LOCAL/Contents/MacOS/MonitorStudyo"

codesign --force --deep --sign - "$APP_LOCAL"
codesign --verify --deep --strict --verbose "$APP_LOCAL"

pkill -x MonitorStudyo 2>/dev/null || true
rm -rf "$APP_DEST"
cp -R "$APP_LOCAL" "$APP_DEST"

rm -f "$DIR/MonitorStudyo-v3.0-macOS.zip"
ditto -c -k --sequesterRsrc --keepParent "$APP_LOCAL" "$DIR/MonitorStudyo-v3.0-macOS.zip"

echo ""
echo "Kurulum tamamlandı: $APP_DEST"
echo "Başlatmak için: open \"$APP_DEST\""
