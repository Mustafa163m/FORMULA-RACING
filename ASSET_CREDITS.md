# Asset credits and license register

All imported third-party assets must be suitable for redistribution inside a packaged game. Keep each source license with the asset record.

| Asset | Creator / source | Source URL | License | Intended use / changes |
|---|---|---|---|---|
| Modern open-wheel formula car, LOD0 (46,816 triangles; 3 LODs) | tevy | https://tevy.dev/models/formula-car | CC0 1.0 Universal | Main player/AI car source. Re-skin with original fictional team materials; configure pivots, collision and suspension hardpoints. |
| Formula Race Cars and Grand Prix Circuit kit (83 models; modular circuit pieces, barriers, pit equipment) | 3DAssets.dev | https://3dassets.dev/packs/grand-prix-circuit-and-open-wheel | CC0 1.0 Universal | Circuit construction kit and background vehicles/props. Assemble a fictional circuit and add original materials, signage and lighting. |

## Import

Run Tools/ImportLicensedAssets.py inside Unreal Editor 5.8. The script downloads pinned GLB URLs and imports them through Interchange. The source files are fetched at import time; they are not yet committed as binary files in this repository.

## Restrictions

- Do not add official Formula One, FIA, team or sponsor marks without permission.
- Do not use extracted models, sounds, textures, tracks, logos or broadcast footage from commercial racing games or broadcasts.
- Record the source and license for every additional third-party asset.
- Store ElevenLabs API credentials only in local environment variables or protected CI secrets, never in source control.
