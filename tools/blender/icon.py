"""Renders the app icon and the launch picture in Blender from the game's car.

    blender -b --factory-startup --python-exit-code 1 -P tools/blender/icon.py -- car.glb icon.png splash.png [samples]

The design is our own: the game's car at night on wet tarmac in front of a tall
slanted "1". No marks of any real championship or team.
"""
import math
import sys

import bpy
from mathutils import Vector

PAINT = {"paint_primary": (0.36, 0.002, 0.004), "paint_secondary": (0.006, 0.006, 0.008), "paint_accent": (0.83, 0.39, 0.012)}


def plain(name, colour, rough=0.5, metal=0.0, glow=None, strength=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    shader = m.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*colour, 1.0)
    shader.inputs["Roughness"].default_value = rough
    shader.inputs["Metallic"].default_value = metal
    if glow:
        shader.inputs["Emission Color"].default_value = (*glow, 1.0)
        shader.inputs["Emission Strength"].default_value = strength
    return m


def slab(name, points, depth, material, y=0.0, bevel=0.0):
    """Extrudes an outline drawn in the XZ plane."""
    n = len(points)
    verts = [(x, y, z) for x, z in points] + [(x, y + depth, z) for x, z in points]
    faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
    faces += [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    mesh.materials.append(material)
    node = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(node)
    if bevel:
        mod = node.modifiers.new("bevel", 'BEVEL')
        mod.width, mod.segments = bevel, 3
    return node


def area(position, target, colour, energy, size, size_y=None):
    light = bpy.data.lights.new("a", 'AREA')
    light.color, light.energy, light.size = colour, energy, size
    if size_y:
        light.shape, light.size_y = 'RECTANGLE', size_y
    node = bpy.data.objects.new("a", light)
    node.location = position
    node.rotation_euler = (Vector(target) - Vector(position)).to_track_quat('-Z', 'Y').to_euler()
    bpy.context.scene.collection.objects.link(node)


def car(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    parts = [o for o in bpy.data.objects if o not in before]
    for node in parts:
        if node.type != 'MESH':
            continue
        wheel, parent = False, node
        while parent:
            wheel = wheel or parent.name.startswith("wheel_")
            parent = parent.parent
        for slot in node.material_slots:
            m = slot.material
            if m is None or not m.use_nodes:
                continue
            shader = next((n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None)
            if shader is None:
                continue
            base = shader.inputs["Base Color"]
            key = next((k for k in PAINT if m.name.startswith(k)), None)
            if key:
                for link in list(base.links):
                    m.node_tree.links.remove(link)
                base.default_value = (*PAINT[key], 1.0)
                shader.inputs["Metallic"].default_value = 0.45
                shader.inputs["Roughness"].default_value = 0.24
                shader.inputs["Coat Weight"].default_value = 1.0
                shader.inputs["Coat Roughness"].default_value = 0.03
            elif wheel and not base.links and shader.inputs["Metallic"].default_value < 0.5 and max(base.default_value[:3]) < 0.27:
                base.default_value = (0.006, 0.006, 0.007, 1.0)
                shader.inputs["Roughness"].default_value = 0.75
    bpy.context.view_layer.update()
    corners = [node.matrix_world @ Vector(c) for node in parts if node.type == 'MESH' for c in node.bound_box]
    low = Vector(min(c[i] for c in corners) for i in range(3))
    high = Vector(max(c[i] for c in corners) for i in range(3))
    print("CAR bounds", tuple(round(v, 2) for v in low), tuple(round(v, 2) for v in high))
    # stand it on the floor, centred
    shift = Vector((-(low.x + high.x) / 2, -(low.y + high.y) / 2, -low.z))
    for node in parts:
        if node.parent is None:
            node.location += shift


def stage():
    scene = bpy.context.scene
    # wet tarmac
    floor = slab("floor", [(-60, -0.2), (60, -0.2), (60, -0.002), (-60, -0.002)], 120, plain("floor", (0.008, 0.009, 0.012), 0.14), y=-60)
    floor.visible_shadow = False
    # the "1", slanted as if at speed, with a gold edge behind it
    outline = [(-0.95, 0.0), (0.45, 0.0), (0.45, 4.6), (-0.3, 4.6), (-1.65, 3.45), (-1.65, 2.45), (-0.95, 2.85)]
    slanted = [(x + z * 0.2 - 0.6, z) for x, z in outline]
    slab("one", slanted, 0.35, plain("red", (0.45, 0.004, 0.008), 0.3, 0.3, (0.6, 0.004, 0.006), 0.7), y=4.2, bevel=0.05)
    slab("edge", [(x + 0.2, z) for x, z in slanted], 0.2, plain("gold", (0.8, 0.45, 0.05), 0.28, 1.0, (0.8, 0.42, 0.03), 0.35), y=4.65, bevel=0.03)
    # streaks of light behind
    glow = {c: plain("streak", c, 1.0, 0.0, c, s) for c, s in (((1.0, 0.03, 0.02), 6.0), ((0.0, 0.35, 1.0), 6.0), ((1.0, 0.5, 0.08), 5.0))}
    colours = list(glow)
    for k in range(22):
        z = 0.25 + (k * 0.618 % 1.0) * 4.6
        x = -9.0 + (k * 0.383 % 1.0) * 14.0
        length = 1.0 + (k * 0.771 % 1.0) * 3.0
        t = 0.008 + 0.012 * (k % 3)
        slab("s", [(x, z), (x + length, z), (x + length, z + t), (x, z + t)], 0.01, glow[colours[k % 3]], y=7.0 + (k % 4))

    area((-6, -1, 2.2), (0, 0, 0.5), (0.1, 0.55, 1.0), 450, 1.0, 4.0)
    area((6, 1, 2.0), (0, 0, 0.5), (1.0, 0.08, 0.05), 420, 1.0, 4.0)
    area((2.0, -6, 5.0), (0, 0, 0.3), (1.0, 0.93, 0.84), 420, 3.0)
    area((0, 2.5, 4.5), (0, -0.5, 0.5), (0.7, 0.8, 1.0), 260, 4.0, 1.0)
    world = bpy.data.worlds.new("night")
    world.use_nodes = True
    back = world.node_tree.nodes.get("Background")
    back.inputs["Color"].default_value = (0.004, 0.006, 0.016, 1.0)
    scene.world = world

    scene.render.engine = 'CYCLES'
    scene.cycles.use_denoising = True
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.look = 'AgX - Medium High Contrast'
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGB'


def shoot(path, width, height, eye, target, lens):
    scene = bpy.context.scene
    camera = bpy.data.cameras.new("c")
    camera.lens = lens
    node = bpy.data.objects.new("c", camera)
    node.location = eye
    node.rotation_euler = (Vector(target) - Vector(eye)).to_track_quat('-Z', 'Y').to_euler()
    scene.collection.objects.link(node)
    scene.camera = node
    scene.render.resolution_x, scene.render.resolution_y = width, height
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    for node in list(bpy.data.objects):
        bpy.data.objects.remove(node, do_unlink=True)
    car(args[0])
    stage()
    bpy.context.scene.cycles.samples = int(args[3]) if len(args) > 3 else 96
    shoot(args[1], 1024, 1024, (3.2, -8.5, 2.0), (0.0, -0.35, 1.5), 64)
    bpy.context.scene.cycles.samples = 64
    shoot(args[2], 2688, 1242, (5.4, -8.8, 1.7), (-0.1, 0.0, 1.2), 46)


main()
