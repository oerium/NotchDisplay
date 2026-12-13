#!/bin/bash
set -e

DIR="$(cd "$(dirname "$0")" && pwd)"
APP_LOCAL="$DIR/Monitör Stüdyo.app"
APP_DEST="/Applications/Monitör Stüdyo.app"

echo "Monitör Stüdyo derleniyor..."
mkdir -p "$APP_LOCAL/Contents/MacOS" "$APP_LOCAL/Contents/Resources"

swiftc -O -parse-as-library \
  -framework Cocoa \
  -framework SwiftUI \
  -framework CoreGraphics \
  -framework ColorSync \
  -framework IOKit \
  -framework CoreAudio \
  -framework AudioToolbox \
  -framework ApplicationServices \
  "$DIR/Sources/DisplayEngine.swift" \
  "$DIR/Sources/BrightnessEngine.swift" \
  "$DIR/Sources/AudioEngine.swift" \
  "$DIR/Sources/RuleStore.swift" \
  "$DIR/Sources/OSDHUDWindow.swift" \
  "$DIR/Sources/MediaKeyEngine.swift" \
  "$DIR/Sources/AppUI.swift" \
  -o "$APP_LOCAL/Contents/MacOS/MonitorStudyo"

codesign --force --deep --sign - "$APP_LOCAL"
codesign --verify --verbose "$APP_LOCAL"

pkill -x MonitorStudyo 2>/dev/null || true
rm -rf "$APP_DEST"
cp -R "$APP_LOCAL" "$APP_DEST"
tccutil reset Accessibility com.monitorstudyo.app 2>/dev/null || true

rm -f "$DIR/MonitorStudyo-v2.1-macOS.zip"
ditto -c -k --sequesterRsrc --keepParent "$APP_LOCAL" "$DIR/MonitorStudyo-v2.1-macOS.zip"

echo ""
echo "Kurulum tamamlandı: $APP_DEST"
echo "Not: Klavye medya tuşları için Sistem Ayarları -> Gizlilik ve Güvenlik -> Erişilebilirlik içinden Monitör Stüdyo'yu ekleyip açın, ardından uygulamayı başlatın:"
echo "open \"$APP_DEST\""
