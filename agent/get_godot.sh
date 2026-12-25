#!/bin/sh
# Downloads the official Godot editor used for the checks and verifies its checksum.
set -eu
VERSION=4.7.2-stable
NAME="Godot_v${VERSION}_linux.x86_64"
URL="https://github.com/godotengine/godot/releases/download/${VERSION}"
DIR="$1"
mkdir -p "$DIR"
cd "$DIR"
curl -fsSL -o "$NAME.zip" "$URL/$NAME.zip"
curl -fsSL -o SHA512-SUMS.txt "$URL/SHA512-SUMS.txt"
grep "  $NAME.zip\$" SHA512-SUMS.txt | sha512sum -c - >&2
mkdir -p bin
unzip -o -q "$NAME.zip" -d bin
chmod 755 bin "bin/$NAME"
printf '%s\n' "$DIR/bin/$NAME"
