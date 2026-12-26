"""Run on GitHub Actions only: a real Blender in the sandbox must export a model."""
import os
import sys
import tempfile

sys.path.insert(0, os.getcwd())
from agent import blender          # noqa: E402
from agent.sandbox import Sandbox  # noqa: E402

SCRIPT = """import os, socket, bpy
assert not [k for k in os.environ if k.endswith(("_KEY", "TOKEN"))]
try:
    socket.create_connection(("1.1.1.1", 443), 3)
    raise SystemExit("the network is reachable")
except OSError:
    pass
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.mesh.primitive_cube_add()
out = os.environ["OUT_DIR"]
bpy.ops.export_scene.gltf(filepath=os.path.join(out, "cube.glb"), export_format="GLB")
camera = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
bpy.context.scene.collection.objects.link(camera)
camera.location = (6, -6, 4)
camera.rotation_euler = (1.1, 0, 0.785)
bpy.context.scene.camera = camera
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.samples = 4
scene.render.resolution_x, scene.render.resolution_y = 160, 90
scene.render.filepath = os.path.join(out, "preview.png")
bpy.ops.render.render(write_still=True)
"""

os.environ["SMOKE_API_KEY"] = "must-not-reach-blender"
tree = tempfile.mkdtemp()
os.chmod(tree, 0o755)
os.makedirs(os.path.join(tree, "game", "blender"))
with open(os.path.join(tree, "game", "blender", "cube.py"), "w") as fh:
    fh.write(SCRIPT)
output, files = blender.run(Sandbox(backend="unshare"), tree, "game/blender/cube.py",
                            os.environ["BLENDER_BIN"])
print(output[-3000:])
assert files.get("cube.glb", b"").startswith(b"glTF"), "no model exported"
assert files.get("preview.png", b"").startswith(b"\x89PNG"), "no preview rendered"
print("BLENDER SMOKE OK")
