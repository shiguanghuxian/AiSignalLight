#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SOURCE_PNG="$ROOT_DIR/Resources/AppIcon.png"
OUTPUT_ICNS="$ROOT_DIR/Resources/AppIcon.icns"
ICONSET_DIR="$ROOT_DIR/.build/AppIcon.iconset"

if [[ ! -f "$SOURCE_PNG" ]]; then
  echo "missing icon source: $SOURCE_PNG" >&2
  exit 1
fi

mkdir -p "$ICONSET_DIR" "$ROOT_DIR/Resources"
rm -rf "$ICONSET_DIR"
mkdir -p "$ICONSET_DIR"

make_icon() {
  local points="$1"
  local scale="$2"
  local pixels=$((points * scale))
  local suffix=""
  if [[ "$scale" -eq 2 ]]; then
    suffix="@2x"
  fi

  /usr/bin/sips -z "$pixels" "$pixels" "$SOURCE_PNG" \
    --out "$ICONSET_DIR/icon_${points}x${points}${suffix}.png" >/dev/null
}

make_icon 16 1
make_icon 16 2
make_icon 32 1
make_icon 32 2
make_icon 128 1
make_icon 128 2
make_icon 256 1
make_icon 256 2
make_icon 512 1
make_icon 512 2

/usr/bin/iconutil -c icns "$ICONSET_DIR" -o "$OUTPUT_ICNS"
echo "$OUTPUT_ICNS"
