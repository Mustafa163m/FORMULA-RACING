#!/usr/bin/env bash
# Downloads the licensed assets (see game/CREDITS.md) into game/assets.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
out="$here/../../game/assets"
tmp="$(mktemp -d)"
mkdir -p "$out/textures" "$out/fonts"
get() { curl -fsSL --retry 3 -A "FormulaRacingBuild/1.0 (github.com/Mustafa163m/FORMULA-RACING)" -o "$1" "$2"; echo "ok $(basename "$1") $(wc -c < "$1")"; }

get "$tmp/car.glb" https://tevy.dev/models/formula-car/v1/lod0.glb
node "$here/convert.mjs" "$tmp/car.glb" "$out/car.glb"
if get "$tmp/tree.glb" https://tevy.dev/models/norway-spruce/v1/lod1.glb || get "$tmp/tree.glb" https://tevy.dev/models/norway-spruce/lod1.glb; then
  node "$here/convert.mjs" "$tmp/tree.glb" "$out/tree.glb" || echo "tree conversion failed"
fi

P=https://dl.polyhaven.org/file/ph-assets
for t in asphalt_02 aerial_grass_rock gravel_floor concrete_wall_008; do
  for m in diff nor_gl rough; do
    get "$out/textures/${t}_${m}.jpg" "$P/Textures/jpg/4k/$t/${t}_${m}_4k.jpg"
    normal=0; [ "$m" = nor_gl ] && normal=1
    printf '[remap]\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\ncompress/mode=2\ncompress/normal_map=%s\nmipmaps/generate=true\n' "$normal" > "$out/textures/${t}_${m}.jpg.import"
  done
done
get "$out/sky.hdr" "$P/HDRIs/hdr/4k/kloofendal_48d_partly_cloudy_puresky_4k.hdr"
get "$out/fonts/cairo.ttf" "https://github.com/google/fonts/raw/main/ofl/cairo/Cairo%5Bslnt%2Cwght%5D.ttf"
