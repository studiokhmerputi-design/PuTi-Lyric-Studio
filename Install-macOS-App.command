#!/bin/bash
set -e
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_DIR="$HOME/Desktop/ពូ.ទិ និពន្ធទំនុក.app"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cat > "$APP_DIR/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>launcher</string>
  <key>CFBundleIdentifier</key><string>com.puti.lyricstudio</string>
  <key>CFBundleName</key><string>ពូ.ទិ និពន្ធទំនុក</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
EOF
cat > "$APP_DIR/Contents/MacOS/launcher" <<EOF
#!/bin/bash
if [ -d "/Applications/Google Chrome.app" ]; then
  open -na "Google Chrome" --args --app="https://ais-dev-3tfjx42eh7wdasnvw6m2yr-974315282658.asia-southeast1.run.app"
elif [ -d "/Applications/Microsoft Edge.app" ]; then
  open -na "Microsoft Edge" --args --app="https://ais-dev-3tfjx42eh7wdasnvw6m2yr-974315282658.asia-southeast1.run.app"
else
  open "https://ais-dev-3tfjx42eh7wdasnvw6m2yr-974315282658.asia-southeast1.run.app"
fi
EOF
chmod +x "$APP_DIR/Contents/MacOS/launcher"
if [ -f "$SCRIPT_DIR/puti-logo-512.png" ] && command -v sips >/dev/null 2>&1 && command -v iconutil >/dev/null 2>&1; then
  TMP_ICONSET=$(mktemp -d)/AppIcon.iconset
  mkdir -p "$TMP_ICONSET"
  cp "$SCRIPT_DIR/puti-logo-512.png" "$TMP_ICONSET/icon_512x512.png"
  sips -z 256 256 "$TMP_ICONSET/icon_512x512.png" --out "$TMP_ICONSET/icon_256x256.png" >/dev/null 2>&1
  sips -z 128 128 "$TMP_ICONSET/icon_512x512.png" --out "$TMP_ICONSET/icon_128x128.png" >/dev/null 2>&1
  sips -z 64 64 "$TMP_ICONSET/icon_512x512.png" --out "$TMP_ICONSET/icon_32x32@2x.png" >/dev/null 2>&1
  sips -z 32 32 "$TMP_ICONSET/icon_512x512.png" --out "$TMP_ICONSET/icon_32x32.png" >/dev/null 2>&1
  iconutil -c icns "$TMP_ICONSET" -o "$APP_DIR/Contents/Resources/AppIcon.icns" >/dev/null 2>&1 || true
fi
open "$APP_DIR"
