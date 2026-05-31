#!/usr/bin/env bash
set -euo pipefail

CONFIGURATION="release"
ARCHIVE=1

usage() {
  echo "usage: $0 [--debug|--release] [--no-archive]" >&2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --debug|debug)
      CONFIGURATION="debug"
      ;;
    --release|release)
      CONFIGURATION="release"
      ;;
    --no-archive|no-archive)
      ARCHIVE=0
      ;;
    -h|--help|help)
      usage
      exit 0
      ;;
    *)
      usage
      exit 2
      ;;
  esac
  shift
done

APP_NAME="AiSignalLight"
CLI_NAME="aisignalctl"
BUNDLE_ID="com.shiguanghuxian.AiSignalLight"
MIN_SYSTEM_VERSION="13.0"
APP_VERSION="${APP_VERSION:-1.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
APP_CATEGORY="public.app-category.developer-tools"
COPYRIGHT_TEXT="Copyright © 2026 shiguanghuxian. All rights reserved."

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
CONFIG_DIST_DIR="$DIST_DIR/$CONFIGURATION"
APP_BUNDLE="$CONFIG_DIST_DIR/$APP_NAME.app"
APP_CONTENTS="$APP_BUNDLE/Contents"
APP_MACOS="$APP_CONTENTS/MacOS"
APP_RESOURCES="$APP_CONTENTS/Resources"
APP_BINARY="$APP_MACOS/$APP_NAME"
APP_HELPER="$APP_MACOS/$CLI_NAME"
INFO_PLIST="$APP_CONTENTS/Info.plist"
ICON_ICNS="$ROOT_DIR/Resources/AppIcon.icns"

cd "$ROOT_DIR"
"$ROOT_DIR/script/generate_app_icon.sh" >/dev/null

swift build -c "$CONFIGURATION"
BUILD_DIR="$(swift build -c "$CONFIGURATION" --show-bin-path)"
BUILD_BINARY="$BUILD_DIR/$APP_NAME"
BUILD_CLI="$BUILD_DIR/$CLI_NAME"
RESOURCE_BUNDLE="$BUILD_DIR/${APP_NAME}_${APP_NAME}.bundle"

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_MACOS" "$APP_RESOURCES" "$CONFIG_DIST_DIR"
rm -f "$CONFIG_DIST_DIR/$CLI_NAME" "$CONFIG_DIST_DIR/.DS_Store"
cp "$BUILD_BINARY" "$APP_BINARY"
cp "$BUILD_CLI" "$APP_HELPER"
cp "$ICON_ICNS" "$APP_RESOURCES/AppIcon.icns"
for lproj in "$ROOT_DIR"/Resources/*.lproj; do
  if [[ -d "$lproj" ]]; then
    cp -R "$lproj" "$APP_RESOURCES/"
  fi
done
if [[ -d "$RESOURCE_BUNDLE" ]]; then
  cp -R "$RESOURCE_BUNDLE" "$APP_RESOURCES/"
fi
chmod +x "$APP_BINARY" "$APP_HELPER"

cat >"$INFO_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>$APP_NAME</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleName</key>
  <string>$APP_NAME</string>
  <key>CFBundleDisplayName</key>
  <string>AI Signal Light</string>
  <key>CFBundleShortVersionString</key>
  <string>$APP_VERSION</string>
  <key>CFBundleVersion</key>
  <string>$BUILD_NUMBER</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>LSApplicationCategoryType</key>
  <string>$APP_CATEGORY</string>
  <key>LSMinimumSystemVersion</key>
  <string>$MIN_SYSTEM_VERSION</string>
  <key>NSHumanReadableCopyright</key>
  <string>$COPYRIGHT_TEXT</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
PLIST

/usr/bin/plutil -lint "$INFO_PLIST" >/dev/null

if [[ "$ARCHIVE" -eq 1 ]]; then
  ARCHIVE_PATH="$DIST_DIR/${APP_NAME}-${CONFIGURATION}.zip"
  rm -f "$ARCHIVE_PATH"
  (
    cd "$CONFIG_DIST_DIR"
    COPYFILE_DISABLE=1 /usr/bin/zip -qry "$ARCHIVE_PATH" "$APP_NAME.app"
  )
  echo "App: $APP_BUNDLE"
  echo "Archive: $ARCHIVE_PATH"
else
  echo "App: $APP_BUNDLE"
fi
