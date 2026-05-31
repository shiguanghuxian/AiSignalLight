#!/usr/bin/env bash
set -euo pipefail

APP_NAME="AiSignalLight"
CLI_NAME="aisignalctl"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_BUNDLE="$ROOT_DIR/dist/release/$APP_NAME.app"
APP_BINARY="$APP_BUNDLE/Contents/MacOS/$APP_NAME"
APP_HELPER="$APP_BUNDLE/Contents/MacOS/$CLI_NAME"
APP_ENTITLEMENTS="$ROOT_DIR/Entitlements/AiSignalLight.entitlements"
HELPER_ENTITLEMENTS="$ROOT_DIR/Entitlements/aisignalctl.entitlements"

usage() {
  echo "usage: APP_STORE_SIGN_IDENTITY='<identity>' $0" >&2
}

SIGN_IDENTITY="${APP_STORE_SIGN_IDENTITY:-${SIGN_IDENTITY:-}}"
if [[ -z "$SIGN_IDENTITY" ]]; then
  usage
  exit 2
fi

if [[ ! -d "$APP_BUNDLE" ]]; then
  "$ROOT_DIR/script/package_app.sh" --release --no-archive
fi

/usr/bin/codesign --force --timestamp --options runtime \
  --entitlements "$HELPER_ENTITLEMENTS" \
  --sign "$SIGN_IDENTITY" \
  "$APP_HELPER"

/usr/bin/codesign --force --timestamp --options runtime \
  --entitlements "$APP_ENTITLEMENTS" \
  --sign "$SIGN_IDENTITY" \
  "$APP_BUNDLE"

/usr/bin/codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"
/usr/bin/codesign -dvvv --entitlements :- "$APP_BUNDLE"
/usr/bin/codesign -dvvv --entitlements :- "$APP_HELPER"

echo "Signed app: $APP_BUNDLE"
