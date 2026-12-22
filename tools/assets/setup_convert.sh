#!/usr/bin/env bash
# Installs the converter's pinned tools on a Linux build runner.
set -euo pipefail
cd "$(dirname "$0")"
npm install --no-save --silent @gltf-transform/core@4.1.0 @gltf-transform/extensions@4.1.0 @gltf-transform/functions@4.1.0 meshoptimizer@0.22.0
curl -fsSL -o /tmp/ktx.deb https://github.com/KhronosGroup/KTX-Software/releases/download/v4.4.2/KTX-Software-4.4.2-Linux-x86_64.deb
sudo dpkg -i /tmp/ktx.deb >/dev/null
