#!/bin/sh
# Downloads official Blender, verifies its checksum and unpacks it where the sandbox
# user can read it. Prints the path of the binary.
set -eu
VERSION=5.2.6
MAJOR=5.2
NAME="blender-${VERSION}-linux-x64"
URL="https://download.blender.org/release/Blender${MAJOR}"
DIR="$1"
mkdir -p "$DIR"
cd "$DIR"
curl -fsSL -o "$NAME.tar.xz" "$URL/$NAME.tar.xz"
curl -fsSL -o sums.sha256 "$URL/blender-${VERSION}.sha256"
grep "  $NAME.tar.xz\$" sums.sha256 | sha256sum -c - >&2
tar -xf "$NAME.tar.xz"
rm -f "$NAME.tar.xz"
chmod -R a+rX "$DIR"
printf '%s\n' "$DIR/$NAME/blender"
