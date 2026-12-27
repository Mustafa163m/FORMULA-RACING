#!/bin/sh
# Downloads official Blender, checks its checksum and unpacks it into $1.
# Prints the path of the binary. Does nothing if it is already there (CI cache).
set -eu
VERSION=5.2.6
NAME="blender-${VERSION}-linux-x64"
URL="https://download.blender.org/release/Blender${VERSION%.*}"
mkdir -p "$1"
cd "$1"
if [ ! -x "$NAME/blender" ]; then
    curl -fsSL --retry 3 -o "$NAME.tar.xz" "$URL/$NAME.tar.xz"
    curl -fsSL --retry 3 -o sums.sha256 "$URL/blender-${VERSION}.sha256"
    grep "  $NAME.tar.xz\$" sums.sha256 | sha256sum -c - >&2
    tar -xf "$NAME.tar.xz"
    rm -f "$NAME.tar.xz"
fi
printf '%s\n' "$1/$NAME/blender"
