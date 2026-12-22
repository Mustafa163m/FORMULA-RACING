"""Download and import the project's CC0 open-wheel car and circuit kit.

Run inside Unreal Editor 5.8:
    Tools > Execute Python Script > Tools/ImportLicensedAssets.py

The source GLBs are fetched from their pinned public URLs and imported through
Unreal's Interchange asset pipeline. Imported assets are saved under /Game/SourceAssets.
"""
import os
import urllib.request
import unreal

PROJECT_DIR = unreal.Paths.project_dir()
SOURCE_DIR = os.path.join(PROJECT_DIR, "SourceAssets")
os.makedirs(SOURCE_DIR, exist_ok=True)

ASSETS = [
    {
        "name": "FormulaCar_Tevy_CC0_LOD0.glb",
        "url": "https://tevy.dev/models/formula-car/v1/lod0.glb",
        "destination": "/Game/Vehicles/Source",
        "description": "46,816-triangle modern generic open-wheel car with 3 LODs",
    },
    {
        "name": "GrandPrixCircuit_CC0_StarterScene.glb",
        "url": "https://cdn.3dassets.dev/assets/15255/v1/model.glb",
        "destination": "/Game/Circuits/Source",
        "description": "83-piece formula car and modular Grand Prix circuit starter scene",
    },
]


def download_asset(asset):
    destination = os.path.join(SOURCE_DIR, asset["name"])
    if os.path.isfile(destination) and os.path.getsize(destination) > 1024:
        unreal.log("Already downloaded: " + asset["name"])
        return destination

    request = urllib.request.Request(
        asset["url"],
        headers={"User-Agent": "FORMULA-RACING-AssetPipeline/1.0"},
    )
    with urllib.request.urlopen(request, timeout=90) as response:
        payload = response.read()

    if len(payload) < 1024 or not payload[:4] == b"glTF":
        raise RuntimeError("Downloaded file is not a valid GLB: " + asset["name"])

    with open(destination, "wb") as output:
        output.write(payload)

    unreal.log("Downloaded %s (%d bytes)" % (asset["name"], len(payload)))
    return destination


def import_asset(asset, source_path):
    task = unreal.AssetImportTask()
    task.set_editor_property("filename", source_path)
    task.set_editor_property("destination_path", asset["destination"])
    task.set_editor_property("automated", True)
    task.set_editor_property("replace_existing", True)
    task.set_editor_property("save", True)

    tools = unreal.AssetToolsHelpers.get_asset_tools()
    tools.import_asset_tasks([task])

    imported = task.get_editor_property("imported_object_paths")
    if not imported:
        raise RuntimeError(
            "Interchange did not import %s. Check that Interchange and "
            "InterchangeEditor plugins are enabled." % asset["name"]
        )

    unreal.log("Imported %s: %s" % (asset["name"], ", ".join(imported)))


for asset in ASSETS:
    unreal.log("Preparing licensed asset: " + asset["description"])
    import_asset(asset, download_asset(asset))

unreal.EditorLoadingAndSavingUtils.save_dirty_packages(True, True)
unreal.log("FORMULA RACING CC0 asset import completed.")
