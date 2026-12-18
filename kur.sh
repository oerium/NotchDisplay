#!/bin/bash
# NotchDisplay yerel kurulum: CI ile aynı derleme betiğini kullanır, sonra /Applications'a kurar
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
OUT_DIR="$DIR/dist-macos" bash "$DIR/scripts/build_macos.sh"

APP_DEST="/Applications/NotchDisplay.app"
pkill -x NotchDisplay 2>/dev/null || true
if [ -d "$APP_DEST" ]; then mv "$APP_DEST" "$DIR/dist-macos/NotchDisplay.previous.app"; fi
if cp -R "$DIR/dist-macos/NotchDisplay.app" "$APP_DEST"; then
  rm -rf "$DIR/dist-macos/NotchDisplay.previous.app"
else
  mv "$DIR/dist-macos/NotchDisplay.previous.app" "$APP_DEST"
  echo "Kurulum başarısız, önceki sürüm geri yüklendi." >&2
  exit 1
fi
echo ""
echo "Kurulum tamamlandı: $APP_DEST"
echo "Başlatmak için: open \"$APP_DEST\""
