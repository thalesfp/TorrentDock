#!/bin/bash
# Usage: bundle-libraries.sh <app> [signing identity]
# Copies the Homebrew libraries into the app, then signs it. The default identity is ad hoc.
set -euo pipefail

app=$1
identity=${2:--}
prefix=/opt/homebrew
executable="$app/Contents/MacOS/$(basename "$app" .app)"
frameworks="$app/Contents/Frameworks"
licenses="$app/Contents/Resources/Licenses"

homebrew_references() {
    otool -L "$1" | awk -v prefix="$prefix/" 'NR > 1 && index($1, prefix) == 1 { print $1 }'
}

bundle_references() {
    local binary=$1 reference name

    for reference in $(homebrew_references "$binary"); do
        name=$(basename "$reference")

        if [ ! -e "$frameworks/$name" ]; then
            cp -L "$reference" "$frameworks/$name"
            chmod u+w "$frameworks/$name"
            install_name_tool -id "@executable_path/../Frameworks/$name" "$frameworks/$name"
            bundle_references "$frameworks/$name"
        fi

        install_name_tool -change "$reference" "@executable_path/../Frameworks/$name" "$binary"
    done
}

sign() {
    if [ "$identity" = "-" ]; then
        codesign --force --sign - "$1"
    else
        codesign --force --options runtime --timestamp --sign "$identity" "$1"
    fi
}

rm -rf "$frameworks" "$licenses"
mkdir -p "$frameworks" "$licenses"

bundle_references "$executable"
cp "$prefix/opt/libtorrent-rasterbar/LICENSE" "$licenses/libtorrent.txt"
cp "$prefix/opt/openssl@4/LICENSE.txt" "$licenses/OpenSSL.txt"

for library in "$frameworks"/*.dylib; do
    sign "$library"
done
sign "$app"
