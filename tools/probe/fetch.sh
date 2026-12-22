#!/usr/bin/env bash
set -u
mkdir -p assets ci-out
get() { curl -fsSL --retry 3 -A "FormulaRacingBuild/1.0 (github.com/Mustafa163m/FORMULA-RACING)" -o "assets/$1" "$2" && echo "ok $1 $(stat -c%s "assets/$1")" || echo "FAIL $1 $2"; }
get car.glb https://tevy.dev/models/formula-car/v1/lod0.glb
get circuit.glb https://cdn.3dassets.dev/assets/15255/v1/model.glb
get garage.glb https://cdn.3dassets.dev/assets/15218/v1/model.glb
P=https://dl.polyhaven.org/file/ph-assets
for t in asphalt_02 aerial_grass_rock gravel_floor concrete_wall_008; do
  for m in diff nor_gl rough; do get "${t}_${m}.jpg" "$P/Textures/jpg/4k/$t/${t}_${m}_4k.jpg"; done
done
get sky.hdr "$P/HDRIs/hdr/4k/kloofendal_48d_partly_cloudy_puresky_4k.hdr"
