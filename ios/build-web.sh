#!/bin/bash
# Builds the web game at the repository root and copies dist/ into
# ios/DarbyDo/web/, which the Xcode project bundles as a folder reference.
set -euo pipefail

IOS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$IOS_DIR/.." && pwd)"
WEB_DIR="$IOS_DIR/DarbyDo/web"

if ! command -v bun >/dev/null 2>&1; then
  if [ -f "$WEB_DIR/index.html" ]; then
    echo "Note: bun is not installed; using the existing web build in $WEB_DIR"
    exit 0
  fi
  echo "Error: bun is not installed and $WEB_DIR/index.html does not exist." >&2
  echo "Install bun (https://bun.sh) or copy a prebuilt dist/ into $WEB_DIR." >&2
  exit 1
fi

cd "$REPO_DIR"

if [ ! -d node_modules ]; then
  echo "Installing dependencies..."
  bun install --frozen-lockfile
fi

# Same version stamp as deploy.sh
BUILD_TIME=$(date '+%Y%m%d%H%M%S')
echo "{\"version\": \"$BUILD_TIME\"}" > public/version.json
echo "Version: $BUILD_TIME"

echo "Building..."
bun run build

echo "Copying dist/ to $WEB_DIR..."
rm -rf "$WEB_DIR"
mkdir -p "$WEB_DIR"
cp -R dist/. "$WEB_DIR/"

echo "Done."
