#!/bin/bash
# Usage: check-app.sh <app>
# Checks that the app is signed and starts on a Mac without Homebrew.
set -euo pipefail

app=$1
executable="$app/Contents/MacOS/$(basename "$app" .app)"

for binary in "$executable" "$app"/Contents/Frameworks/*.dylib; do
    if otool -L "$binary" | tail -n +2 | grep -F /opt/homebrew; then
        echo "error: $binary still loads Homebrew libraries" >&2
        exit 1
    fi
done

codesign --verify --deep --strict "$app"

home=$(mktemp -d)
trap 'rm -rf "$home"' EXIT
CFFIXED_USER_HOME="$home" sandbox-exec -p '(version 1)(allow default)(deny file-read* (subpath "/opt/homebrew"))' "$executable" &
pid=$!
sleep 8

if ! kill "$pid" 2>/dev/null; then
    echo "error: the app quit during startup" >&2
    exit 1
fi
wait "$pid" 2>/dev/null || true

echo "OK: $app starts without Homebrew"
