#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "error: xcodegen is required. Install it with: brew install xcodegen" >&2
  exit 127
fi

cd "$ROOT_DIR"
xcodegen generate --spec "$ROOT_DIR/project.yml" --project "$ROOT_DIR"
