"""Create a first playable circuit level after ImportLicensedAssets.py.

Run inside Unreal Editor 5.8 after the C++ project has compiled:
    Tools > Execute Python Script > Tools/BuildStarterCircuit.py

The script refuses to overwrite an existing level. It requires one imported
straight track mesh and the tevy formula car static mesh.
"""
import os
import unreal

MAP_PATH = "/Game/Maps/GrandPrixCircuit"
VEHICLE_ASSET_ROOT = "/Game/Vehicles/Source"
CIRCUIT_ASSET_ROOT = "/Game/Circuits/Source"


def find_static_mesh(root, preferred_terms):
    paths = unreal.EditorAssetLibrary.list_assets(
        root, recursive=True, include_folder=False
    )
    meshes = []
    for path in paths:
        asset = unreal.EditorAssetLibrary.load_asset(path)
        if isinstance(asset, unreal.StaticMesh):
            meshes.append((path, asset))

    for term in preferred_terms:
        for path, asset in meshes:
            if term in path.lower():
                return asset, path

    available = "\n".join(path for path, _ in meshes)
    raise RuntimeError(
        "Could not find a required StaticMesh under %s. Imported meshes:\n%s"
        % (root, available)
    )


if unreal.EditorAssetLibrary.does_asset_exist(MAP_PATH):
    raise RuntimeError(
        MAP_PATH + " already exists. It was not overwritten; rename or remove it manually first."
    )

vehicle_mesh, vehicle_path = find_static_mesh(
    VEHICLE_ASSET_ROOT, ["formula", "openwheel", "open_wheel", "car"]
)
track_mesh, track_path = find_static_mesh(
    CIRCUIT_ASSET_ROOT, ["straight20", "straight_20", "straight", "track_straight"]
)

# The track is static world geometry; use its triangle mesh for collision against
# the cars' simple box chassis. The moving cars themselves do not use complex collision.
body_setup = track_mesh.get_editor_property("body_setup")
if not body_setup:
    track_mesh.create_body_setup()
    body_setup = track_mesh.get_editor_property("body_setup")
if not body_setup:
    raise RuntimeError("Could not create collision setup for the imported track mesh.")
body_setup.set_editor_property(
    "collision_trace_flag", unreal.CollisionTraceFlag.CTF_USE_COMPLEX_AS_SIMPLE
)
body_setup.modify()
track_mesh.modify()
unreal.EditorAssetLibrary.save_loaded_asset(track_mesh)

level_editor = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
if not level_editor.new_level(MAP_PATH):
    raise RuntimeError("Unreal could not create " + MAP_PATH)

actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)

circuit = actors.spawn_actor_from_class(
    unreal.FormulaCircuitBuilder.static_class(),
    unreal.Vector(0.0, 0.0, 0.0),
    unreal.Rotator(0.0, 0.0, 0.0),
)
circuit.set_actor_label("Grand Prix Circuit")
circuit.set_editor_property("track_segment_mesh", track_mesh)
circuit.set_editor_property("car_body_mesh", vehicle_mesh)
circuit.set_editor_property("track_mesh_segment_length", 2000.0)
circuit.set_editor_property("checkpoint_count", 3)

spline = circuit.get_component_by_class(unreal.SplineComponent)
spline.clear_spline_points()

# Original fictional circuit centre-line, dimensions in Unreal centimetres.
# Short resampled spline pieces let the 20 m modular road mesh follow corners.
control_points = [
    (-4000.0, 0.0, 0.0),
    (18000.0, 0.0, 0.0),
    (34000.0, 5000.0, 0.0),
    (41000.0, 19000.0, 0.0),
    (35000.0, 33000.0, 0.0),
    (21000.0, 40000.0, 0.0),
    (5000.0, 35000.0, 0.0),
    (-10000.0, 46000.0, 0.0),
    (-25000.0, 35000.0, 0.0),
    (-30000.0, 16000.0, 0.0),
    (-22000.0, 3000.0, 0.0),
]
for x, y, z in control_points:
    spline.add_spline_point(
        unreal.Vector(x, y, z),
        unreal.SplineCoordinateSpace.LOCAL,
        False,
    )

spline.set_closed_loop(True, False)
for index in range(len(control_points)):
    spline.set_spline_point_type(
        index, unreal.SplinePointType.CURVE_AUTO, False
    )
spline.update_spline()

# Re-apply the mesh after the spline is ready so the construction pass rebuilds the road.
circuit.set_editor_property("track_segment_mesh", track_mesh)
circuit.set_editor_property("car_body_mesh", vehicle_mesh)

# Player start sits behind the start/finish gate, facing down the opening straight.
player_start = actors.spawn_actor_from_class(
    unreal.PlayerStart.static_class(),
    unreal.Vector(-6500.0, -350.0, 82.0),
    unreal.Rotator(0.0, 0.0, 0.0),
)
player_start.set_actor_label("Player Grid Slot")

# Seven opponents form two staggered rows. Their pawn class automatically creates AI.
grid = [
    (-6500.0, 350.0), (-7300.0, -350.0), (-7300.0, 350.0),
    (-8100.0, -350.0), (-8100.0, 350.0), (-8900.0, -350.0),
    (-8900.0, 350.0),
]
for index, (x, y) in enumerate(grid, start=1):
    opponent = actors.spawn_actor_from_class(
        unreal.FormulaAICarPawn.static_class(),
        unreal.Vector(x, y, 82.0),
        unreal.Rotator(0.0, 0.0, 0.0),
    )
    opponent.set_actor_label("AI Formula %02d" % index)

# Mobile-friendly outdoor lighting. Final exposure and shadow budgets are tuned per device tier.
sun = actors.spawn_actor_from_class(
    unreal.DirectionalLight.static_class(),
    unreal.Vector(0.0, 0.0, 12000.0),
    unreal.Rotator(-48.0, -28.0, 0.0),
)
sun.set_actor_label("Grand Prix Sun")
sun_component = sun.get_component_by_class(unreal.DirectionalLightComponent)
sun_component.set_editor_property("intensity", 10.0)
sun_component.set_editor_property("cast_shadows", True)

sky = actors.spawn_actor_from_class(
    unreal.SkyAtmosphere.static_class(),
    unreal.Vector(0.0, 0.0, 0.0),
    unreal.Rotator(0.0, 0.0, 0.0),
)
sky.set_actor_label("Atmosphere")

sky_light = actors.spawn_actor_from_class(
    unreal.SkyLight.static_class(),
    unreal.Vector(0.0, 0.0, 5000.0),
    unreal.Rotator(0.0, 0.0, 0.0),
)
sky_light.set_actor_label("Ambient Sky Light")
sky_light_component = sky_light.get_component_by_class(unreal.SkyLightComponent)
sky_light_component.set_editor_property("real_time_capture", True)

if not level_editor.save_current_level():
    raise RuntimeError("Unreal could not save " + MAP_PATH)

# Point the project at the generated map for the next editor/game launch.
config_path = os.path.join(unreal.Paths.project_dir(), "Config", "DefaultEngine.ini")
with open(config_path, "w", encoding="utf-8") as config_file:
    config_file.write(
        "[/Script/EngineSettings.GameMapsSettings]\\n"
        "EditorStartupMap=%s\\n"
        "GameDefaultMap=%s\\n"
        "GlobalDefaultGameMode=/Script/FormulaRacing.FormulaRacingGameMode\\n\\n"
        "[/Script/Engine.Engine]\\n"
        "bUseFixedFrameRate=False\\n" % (MAP_PATH, MAP_PATH)
    )

print("Created " + MAP_PATH)
print("Restart Unreal Editor once so the generated default-map setting is reloaded.")
print("Vehicle mesh: " + vehicle_path)
print("Track module: " + track_path)
print("Grid: 1 player + %d spline-following opponents" % len(grid))
print("Circuit actor tag RacingLine feeds the AI and live race-position system.")
