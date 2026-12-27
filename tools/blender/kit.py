"""Builds the Baghdad street-front kit in Blender: the pieces the game places on
the walls beside the circuits.

    blender -b --factory-startup --python-exit-code 1 -P tools/blender/kit.py -- kit.glb [preview.png]

Every piece is one object, 3.1 m wide at most, with its origin at the foot of the
wall in the middle of its bay. It grows out of the wall towards -Y (+Z in Godot).
Colour is stored per vertex; there are two materials, "matte" and "glass".
"""
import math
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

BAY, FLOOR = 3.1, 3.3


def linear(c):
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c)


# sRGB, the way they look on a screen
STUCCO = (0.84, 0.78, 0.66)
STONE = (0.72, 0.66, 0.54)
BRICK = (0.76, 0.58, 0.34)
BRICK_DARK = (0.64, 0.47, 0.27)
WOOD = (0.42, 0.24, 0.12)
WOOD_DARK = (0.27, 0.15, 0.08)
IRON = (0.10, 0.10, 0.11)
ALU = (0.62, 0.64, 0.66)
GLASS = (0.12, 0.17, 0.22)
CURTAIN = (0.55, 0.47, 0.38)
RED = (0.66, 0.10, 0.09)
GREEN = (0.08, 0.38, 0.24)
BLUE = (0.09, 0.26, 0.52)
CREAM = (0.90, 0.87, 0.78)
SIGN = (0.93, 0.92, 0.88)
ZINC = (0.70, 0.72, 0.74)


class Piece:
    def __init__(self, name):
        self.name = name
        self.mesh = bmesh.new()
        self.colour = self.mesh.loops.layers.float_color.new("col")

    def _paint(self, faces, colour, material):
        rgba = (*linear(colour), 1.0)
        for face in faces:
            face.material_index = material
            for loop in face.loops:
                loop[self.colour] = rgba

    def poly(self, points, colour, material=0):
        """One flat face; points are (x, out, z) seen anticlockwise from the street."""
        verts = [self.mesh.verts.new((x, -out, z)) for x, out, z in points]
        self._paint([self.mesh.faces.new(verts)], colour, material)

    def box(self, x0, x1, z0, z1, out0, out1, colour, bevel=0.0, material=0, back=False, turn=0.0):
        """A block from the wall plane. The face against the wall is left out."""
        temp = bmesh.new()
        bmesh.ops.create_cube(temp, size=1.0)
        size = Vector((x1 - x0, out1 - out0, z1 - z0))
        middle = Vector(((x0 + x1) / 2, -(out0 + out1) / 2, (z0 + z1) / 2))
        bmesh.ops.scale(temp, vec=size, verts=temp.verts)
        if bevel > 0.0:
            bmesh.ops.bevel(temp, geom=temp.edges[:], offset=bevel, segments=1, affect='EDGES', profile=0.7)
        if turn:
            bmesh.ops.rotate(temp, matrix=Matrix.Rotation(turn, 3, 'Y'), verts=temp.verts)
        bmesh.ops.translate(temp, vec=middle, verts=temp.verts)
        temp.normal_update()
        if not back and out0 <= 0.001:
            hidden = [f for f in temp.faces if f.normal.y > 0.99]
            bmesh.ops.delete(temp, geom=hidden, context='FACES_ONLY')
        made = {}
        faces = []
        for face in temp.faces:
            verts = []
            for v in face.verts:
                if v not in made:
                    made[v] = self.mesh.verts.new(v.co)
                verts.append(made[v])
            faces.append(self.mesh.faces.new(verts))
        temp.free()
        self._paint(faces, colour, material)

    def rod(self, a, b, radius, colour, sides=5):
        """A round bar between two (x, out, z) points."""
        a, b = Vector((a[0], -a[1], a[2])), Vector((b[0], -b[1], b[2]))
        along = (b - a).normalized()
        side = along.orthogonal().normalized()
        other = along.cross(side)
        rings = [[self.mesh.verts.new(p + (side * math.cos(k * math.tau / sides) + other * math.sin(k * math.tau / sides)) * radius)
                  for k in range(sides)] for p in (a, b)]
        faces = [self.mesh.faces.new((rings[0][k], rings[0][(k + 1) % sides], rings[1][(k + 1) % sides], rings[1][k]))
                 for k in range(sides)]
        faces.append(self.mesh.faces.new(rings[1]))
        faces.append(self.mesh.faces.new(list(reversed(rings[0]))))
        self._paint(faces, colour, 0)

    def prism(self, outline, out0, out1, colour, bevel=0.0, material=0):
        """An outline drawn in (x, z), given thickness from out0 to out1."""
        temp = bmesh.new()
        front = [temp.verts.new((x, -out1, z)) for x, z in outline]
        behind = [temp.verts.new((x, -out0, z)) for x, z in outline]
        n = len(outline)
        temp.faces.new(front)
        temp.faces.new(list(reversed(behind)))
        for i in range(n):
            temp.faces.new((front[i], behind[i], behind[(i + 1) % n], front[(i + 1) % n]))
        bmesh.ops.recalc_face_normals(temp, faces=temp.faces[:])
        if bevel > 0.0:
            bmesh.ops.bevel(temp, geom=temp.edges[:], offset=bevel, segments=1, affect='EDGES', profile=0.7)
        self._take(temp, colour, material)

    def ball(self, centre, radius, colour, squash=1.0):
        temp = bmesh.new()
        bmesh.ops.create_icosphere(temp, subdivisions=1, radius=radius)
        bmesh.ops.scale(temp, vec=(1.0, 1.0, squash), verts=temp.verts)
        bmesh.ops.translate(temp, vec=(centre[0], -centre[1], centre[2]), verts=temp.verts)
        self._take(temp, colour, 0)

    def _take(self, temp, colour, material):
        made, faces = {}, []
        for face in temp.faces:
            verts = []
            for v in face.verts:
                if v not in made:
                    made[v] = self.mesh.verts.new(v.co)
                verts.append(made[v])
            faces.append(self.mesh.faces.new(verts))
        temp.free()
        self._paint(faces, colour, material)

    def arch(self, cx, z, inner, outer, out, colours, stones=9):
        """A half ring of separate wedge stones standing on the line z."""
        for k in range(stones):
            a0 = math.pi * k / stones
            a1 = math.pi * (k + 1) / stones - 0.012
            p = [(cx + math.cos(a) * r, z + math.sin(a) * r) for r, a in ((inner, a0), (outer, a0), (outer, a1), (inner, a1))]
            colour = colours[k % len(colours)]
            self.poly([(x, out, h) for x, h in p], colour)
            for i in range(4):
                (x0, h0), (x1, h1) = p[i], p[(i + 1) % 4]
                self.poly([(x0, out, h0), (x0, 0.0, h0), (x1, 0.0, h1), (x1, out, h1)], colour)

    def disc(self, cx, z, radius, out, colour, material=0, parts=10):
        """A half disc: the light over an arched window or door."""
        points = [(cx + math.cos(math.pi * k / parts) * radius, out, z + math.sin(math.pi * k / parts) * radius) for k in range(parts + 1)]
        self.poly(points, colour, material)

    def finish(self, materials):
        bmesh.ops.recalc_face_normals(self.mesh, faces=self.mesh.faces[:])
        data = bpy.data.meshes.new(self.name)
        self.mesh.to_mesh(data)
        self.mesh.free()
        for m in materials:
            data.materials.append(m)
        attribute = data.color_attributes.get("col")
        data.color_attributes.active_color = attribute
        data.color_attributes.render_color_index = data.color_attributes.find("col")
        node = bpy.data.objects.new(self.name, data)
        bpy.context.scene.collection.objects.link(node)
        return node


def material(name, rough, metal):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    tree = m.node_tree
    shader = tree.nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value = rough
    shader.inputs["Metallic"].default_value = metal
    colour = tree.nodes.new("ShaderNodeVertexColor")
    colour.layer_name = "col"
    tree.links.new(colour.outputs["Color"], shader.inputs["Base Color"])
    return m


# MARK: pieces

def pane(p, x0, x1, z0, z1, out, frame, curtain=None):
    """Glass in a wooden or aluminium frame with a middle bar."""
    p.box(x0, x1, z0, z1, 0.0, out, GLASS, material=1)
    if curtain:
        p.box(x0 + 0.05, x0 + (x1 - x0) * curtain, z0 + 0.05, z1 - 0.05, out, out + 0.004, CURTAIN)
    t = 0.055
    p.box(x0, x1, z0, z0 + t, out, out + 0.035, frame)
    p.box(x0, x1, z1 - t, z1, out, out + 0.035, frame)
    p.box(x0, x0 + t, z0, z1, out, out + 0.035, frame)
    p.box(x1 - t, x1, z0, z1, out, out + 0.035, frame)
    mid = (x0 + x1) / 2
    p.box(mid - t / 2, mid + t / 2, z0, z1, out, out + 0.035, frame)


def surround(p, x0, x1, z0, z1, colour):
    """The deep frame of a window, so that the glass looks set into the wall."""
    p.box(x0 - 0.14, x0, z0, z1, 0.0, 0.13, colour, 0.015)
    p.box(x1, x1 + 0.14, z0, z1, 0.0, 0.13, colour, 0.015)
    p.box(x0 - 0.2, x1 + 0.2, z1, z1 + 0.18, 0.0, 0.16, colour, 0.02)
    p.box(x0 - 0.22, x1 + 0.22, z0 - 0.12, z0, 0.0, 0.2, colour, 0.02)


def grille(p, x0, x1, z0, z1, out):
    """The iron bars on almost every Baghdad window."""
    bars = 7
    for k in range(bars + 1):
        x = x0 + (x1 - x0) * k / bars
        p.box(x - 0.009, x + 0.009, z0, z1, out, out + 0.018, IRON)
    for z in (z0 + 0.02, (z0 + z1) / 2, z1 - 0.02):
        p.box(x0, x1, z - 0.012, z + 0.012, out + 0.016, out + 0.034, IRON)


def window():
    p = Piece("window")
    pane(p, -0.75, 0.75, 1.0, 2.55, 0.03, ALU, curtain=0.3)
    surround(p, -0.75, 0.75, 1.0, 2.55, STUCCO)
    grille(p, -0.75, 0.75, 1.0, 2.55, 0.11)
    return p


def window_wood():
    p = Piece("window_wood")
    pane(p, -0.55, 0.55, 0.95, 2.6, 0.03, WOOD_DARK)
    surround(p, -0.55, 0.55, 0.95, 2.6, STONE)
    for side in (-1, 1):  # open louvred shutters
        x0, x1 = sorted((side * 0.72, side * 1.2))
        p.box(x0, x1, 1.0, 2.55, 0.02, 0.07, WOOD, 0.008, back=True)
        for k in range(11):
            z = 1.1 + k * 0.13
            p.box(x0 + 0.05, x1 - 0.05, z, z + 0.07, 0.07, 0.095, WOOD_DARK)
    return p


def window_arch():
    p = Piece("window_arch")
    pane(p, -0.62, 0.62, 0.85, 2.3, 0.03, WOOD_DARK, curtain=0.45)
    p.disc(0.0, 2.3, 0.62, 0.03, GLASS, material=1)
    for a in (45, 90, 135):
        r = math.radians(a)
        p.rod((0, 0.045, 2.32), (math.cos(r) * 0.6, 0.045, 2.3 + math.sin(r) * 0.6), 0.018, WOOD_DARK, 4)
    p.arch(0.0, 2.3, 0.62, 0.9, 0.12, [BRICK, BRICK_DARK], 13)
    for side in (-1, 1):
        x0, x1 = sorted((side * 0.62, side * 0.86))
        for k in range(10):
            z = 0.85 + k * 0.145
            p.box(x0, x1, z, z + 0.135, 0.0, 0.1 + 0.02 * (k % 2), BRICK if k % 2 else BRICK_DARK)
    p.box(-0.95, 0.95, 0.72, 0.85, 0.0, 0.2, STONE, 0.02)
    return p


def balcony():
    p = Piece("balcony")
    pane(p, -0.6, 0.6, 0.12, 2.4, 0.03, ALU, curtain=0.4)
    surround(p, -0.6, 0.6, 0.12, 2.4, STUCCO)
    p.box(-1.35, 1.35, -0.06, 0.1, 0.0, 0.85, STONE, 0.02)
    for x in (-1.15, 1.15):
        p.box(x - 0.07, x + 0.07, -0.34, -0.06, 0.0, 0.28, STONE, 0.02)
    top = 1.08
    for k in range(19):
        x = -1.3 + k * 2.6 / 18
        p.box(x - 0.01, x + 0.01, 0.1, top, 0.8, 0.82, IRON)
    for x in (-1.3, 1.3):
        for k in range(1, 5):
            out = 0.8 * k / 5
            p.box(x - 0.01, x + 0.01, 0.1, top, out, out + 0.02, IRON)
        p.box(x - 0.025, x + 0.025, top, top + 0.05, 0.0, 0.84, IRON)
    p.box(-1.33, 1.33, top, top + 0.05, 0.78, 0.84, IRON)
    p.box(-1.33, 1.33, 0.55, 0.575, 0.8, 0.825, IRON)
    return p


def shanasheel():
    """The old city's wooden oriel: carved lattice over tinted glass."""
    p = Piece("shanasheel")
    p.box(-1.3, 1.3, 0.35, 2.95, 0.0, 0.66, WOOD, 0.02)
    for x0 in (-1.2, -0.38, 0.44):
        x1 = x0 + 0.76
        p.box(x0, x1, 1.05, 2.45, 0.66, 0.665, (0.28, 0.33, 0.30), material=1)
        for k in range(1, 6):
            x = x0 + k * 0.76 / 6
            p.poly([(x - 0.012, 0.69, 1.05), (x + 0.012, 0.69, 1.05), (x + 0.012, 0.69, 2.45), (x - 0.012, 0.69, 2.45)], WOOD_DARK)
        for k in range(1, 8):
            z = 1.05 + k * 1.4 / 8
            p.poly([(x0, 0.688, z - 0.012), (x1, 0.688, z - 0.012), (x1, 0.688, z + 0.012), (x0, 0.688, z + 0.012)], WOOD_DARK)
        for z0, z1 in ((0.98, 1.05), (2.45, 2.52)):
            p.box(x0, x1, z0, z1, 0.66, 0.7, WOOD_DARK)
        p.arch((x0 + x1) / 2, 2.52, 0.2, 0.36, 0.7, [WOOD_DARK], 7)
        p.box(x0 + 0.1, x1 - 0.1, 0.5, 0.9, 0.66, 0.69, WOOD_DARK, 0.012)
    for x in (-1.3, -0.44, 0.38, 1.2):
        p.box(x, x + 0.1, 0.35, 2.95, 0.66, 0.72, WOOD_DARK, 0.012)
    p.box(-1.45, 1.45, 2.95, 3.08, 0.0, 0.86, WOOD_DARK, 0.025)
    p.box(-1.4, 1.4, 0.24, 0.35, 0.0, 0.74, WOOD_DARK, 0.02)
    for x in (-1.15, -0.4, 0.4, 1.15):  # curved brackets, in two steps
        p.box(x - 0.05, x + 0.05, 0.02, 0.24, 0.0, 0.5, WOOD, 0.02)
        p.box(x - 0.05, x + 0.05, -0.25, 0.02, 0.0, 0.24, WOOD, 0.02)
    return p


def shop_frame(p, awning, stripes):
    for x in (-1.55, 1.43):
        p.box(x, x + 0.12, 0.0, 3.2, 0.0, 0.14, STONE, 0.015)
    p.box(-1.55, 1.55, 2.55, 3.12, 0.0, 0.16, (0.20, 0.22, 0.26), 0.015)
    p.box(-1.36, 1.36, 2.62, 3.06, 0.16, 0.175, SIGN)  # the game writes the name here
    if awning:
        n = 12
        for k in range(n):
            x0 = -1.42 + 2.84 * k / n
            x1 = -1.42 + 2.84 * (k + 1) / n
            c = awning if k % 2 == 0 or not stripes else CREAM
            p.poly([(x0, 0.16, 2.55), (x0, 1.15, 2.18), (x1, 1.15, 2.18), (x1, 0.16, 2.55)], c)
            p.poly([(x0, 1.15, 2.18), (x0, 1.15, 2.02), ((x0 + x1) / 2, 1.15, 1.96), (x1, 1.15, 2.02), (x1, 1.15, 2.18)], c)
        for x in (-1.42, 1.42):
            p.rod((x, 0.0, 1.9), (x, 1.12, 2.16), 0.016, IRON, 4)


def shop_open():
    p = Piece("shop_open")
    p.box(-1.43, 1.43, 0.0, 2.55, 0.0, 0.02, GLASS, material=1)
    for x in (-1.43, -0.5, 0.45, 1.37):
        p.box(x, x + 0.06, 0.0, 2.4, 0.02, 0.07, ALU)
    p.box(-1.43, 1.43, 2.3, 2.4, 0.02, 0.07, ALU)
    p.box(-1.43, 1.43, 0.0, 0.14, 0.02, 0.09, STONE)
    rng = random.Random(3)
    goods = [(0.75, 0.16, 0.1), (0.9, 0.62, 0.08), (0.15, 0.45, 0.2), (0.1, 0.3, 0.6), (0.85, 0.83, 0.76)]
    for x0 in (-1.3, 0.55):  # crates on the pavement
        for k in range(3):
            x = x0 + k * 0.27
            h = rng.uniform(0.2, 0.34)
            p.box(x, x + 0.24, 0.0, h, 0.3, 0.62, WOOD, 0.012, back=True)
            p.box(x + 0.02, x + 0.22, h, h + 0.1, 0.32, 0.6, rng.choice(goods), 0.04, back=True)
    shop_frame(p, RED, True)
    return p


def shop_shutter():
    p = Piece("shop_shutter")
    for k in range(17):
        z = k * 0.15
        p.box(-1.43, 1.43, z, z + 0.135, 0.0, 0.05 + 0.012 * (k % 2), (0.36, 0.46, 0.50))
    p.box(-0.09, 0.09, 0.2, 0.3, 0.06, 0.09, IRON)
    shop_frame(p, GREEN, False)
    return p


def shop_glass():
    p = Piece("shop_glass")
    pane(p, -1.43, -0.3, 0.45, 2.45, 0.03, ALU)
    pane(p, -0.3, 0.55, 0.05, 2.45, 0.03, ALU)
    pane(p, 0.55, 1.43, 0.45, 2.45, 0.03, ALU)
    p.box(-1.43, -0.3, 0.0, 0.45, 0.0, 0.08, STONE, 0.012)
    p.box(0.55, 1.43, 0.0, 0.45, 0.0, 0.08, STONE, 0.012)
    p.box(0.38, 0.42, 1.0, 1.35, 0.07, 0.11, IRON)
    shop_frame(p, BLUE, True)
    return p


def door():
    p = Piece("door")
    iron = (0.16, 0.30, 0.28)
    for side in (-1, 1):
        x0, x1 = sorted((side * 0.01, side * 0.72))
        p.box(x0, x1, 0.08, 2.3, 0.0, 0.05, iron, 0.008)
        for z0, z1 in ((0.2, 0.75), (0.86, 1.5)):
            p.box(x0 + 0.09, x1 - 0.09, z0, z1, 0.05, 0.075, (0.12, 0.23, 0.22), 0.01)
        for k in range(5):
            x = x0 + 0.1 + k * (x1 - x0 - 0.2) / 4
            p.box(x - 0.012, x + 0.012, 1.62, 2.18, 0.05, 0.072, IRON)
        p.box(side * 0.1 - 0.02, side * 0.1 + 0.02, 1.05, 1.22, 0.075, 0.11, (0.75, 0.62, 0.3))
    p.disc(0.0, 2.3, 0.72, 0.02, GLASS, material=1)
    for a in (30, 60, 90, 120, 150):
        r = math.radians(a)
        p.rod((0, 0.04, 2.3), (math.cos(r) * 0.72, 0.04, 2.3 + math.sin(r) * 0.72), 0.014, IRON, 4)
    p.arch(0.0, 2.3, 0.72, 1.0, 0.14, [STONE, STUCCO], 11)
    for x0 in (-1.0, 0.72):
        p.box(x0, x0 + 0.28, 0.0, 2.3, 0.0, 0.14, STONE, 0.02)
    p.box(-1.05, 1.05, 0.0, 0.09, 0.0, 0.42, (0.55, 0.53, 0.50), 0.015)
    return p


def cooler():
    """The evaporative cooler that stands on brackets under a Baghdad window."""
    p = Piece("cooler")
    body = (0.74, 0.75, 0.72)
    p.box(-0.45, 0.45, 0.1, 0.85, 0.08, 0.62, body, 0.035, back=True)
    for k in range(9):
        z = 0.17 + k * 0.07
        p.box(-0.37, 0.37, z, z + 0.032, 0.62, 0.64, (0.36, 0.37, 0.36))
    for x in (-0.452, 0.452):
        for k in range(7):
            z = 0.2 + k * 0.08
            p.box(x - 0.008, x + 0.008, z, z + 0.035, 0.16, 0.54, (0.36, 0.37, 0.36), back=True)
    for x in (-0.38, 0.38):
        p.box(x - 0.015, x + 0.015, 0.06, 0.1, 0.0, 0.66, IRON)
        p.rod((x, 0.0, -0.3), (x, 0.55, 0.08), 0.015, IRON, 4)
    p.rod((0.3, 0.3, 0.85), (0.3, 0.02, 1.25), 0.012, IRON, 4)
    return p


def ac():
    p = Piece("ac")
    p.box(-0.42, 0.42, 0.0, 0.58, 0.06, 0.36, (0.86, 0.87, 0.85), 0.025, back=True)
    for r in (0.09, 0.16, 0.23):
        for k in range(14):
            a0, a1 = k * math.tau / 14, (k + 1) * math.tau / 14
            p.rod((-0.1 + math.cos(a0) * r, 0.37, 0.29 + math.sin(a0) * r),
                  (-0.1 + math.cos(a1) * r, 0.37, 0.29 + math.sin(a1) * r), 0.007, (0.2, 0.2, 0.21), 3)
    for x in (-0.3, 0.3):
        p.box(x - 0.015, x + 0.015, -0.04, 0.0, 0.0, 0.4, IRON)
    p.rod((0.4, 0.18, 0.3), (0.6, 0.02, 0.9), 0.02, CREAM, 4)
    return p


def cornice():
    """Parapet moulding and the brick teeth under it; stretched to each bay."""
    p = Piece("cornice")
    p.box(-1.55, 1.55, -0.14, 0.02, 0.0, 0.22, STONE, 0.02)
    p.box(-1.55, 1.55, -0.24, -0.14, 0.0, 0.12, STUCCO)
    for k in range(12):
        x = -1.5 + k * 0.265
        p.box(x, x + 0.13, -0.36, -0.24, 0.0, 0.1, BRICK)
    return p


def band():
    """The slab edge between two floors."""
    p = Piece("band")
    p.box(-1.55, 1.55, -0.1, 0.06, 0.0, 0.07, STONE, 0.012)
    return p


def pilaster():
    """Brick pier at the corner of a house, one floor high."""
    p = Piece("pilaster")
    for k in range(15):
        z = k * FLOOR / 15
        w = 0.19 if k % 2 else 0.23
        p.box(-w, w, z, z + FLOOR / 15 - 0.012, 0.0, 0.09, BRICK if k % 2 else BRICK_DARK)
    return p


def tank():
    """Roof water tank on its stand, facing any way."""
    p = Piece("tank")
    for x in (-0.55, 0.55):
        for out in (-0.32, 0.32):
            p.box(x - 0.025, x + 0.025, 0.0, 0.62, out - 0.025, out + 0.025, IRON, back=True)
        p.box(x - 0.03, x + 0.03, 0.58, 0.64, -0.36, 0.36, IRON, back=True)
    p.rod((-0.75, 0.0, 1.05), (0.75, 0.0, 1.05), 0.43, ZINC, 12)
    for x in (-0.45, 0.0, 0.45):
        p.rod((x - 0.02, 0.0, 1.05), (x + 0.02, 0.0, 1.05), 0.445, (0.55, 0.57, 0.6), 12)
    p.rod((0.3, 0.0, 1.45), (0.3, 0.0, 1.55), 0.09, (0.2, 0.2, 0.22), 8)
    p.rod((-0.6, 0.3, 0.75), (-0.6, 0.34, 0.0), 0.02, IRON, 4)
    return p


# MARK: the street itself

TYRE = (0.045, 0.045, 0.05)
PAINTS = {"car_white": (0.87, 0.88, 0.89), "car_silver": (0.60, 0.62, 0.65), "car_black": (0.09, 0.09, 0.11),
          "car_red": (0.55, 0.07, 0.08), "car_taxi": (0.90, 0.90, 0.86)}


def saloon(name):
    """A family saloon of no particular make, parked along the kerb."""
    p = Piece(name)
    paint = PAINTS[name]
    wing = (0.93, 0.47, 0.06) if name == "car_taxi" else paint
    half = 0.86
    body = [(-2.15, 0.34), (-1.82, 0.27), (1.85, 0.27), (2.18, 0.4), (2.17, 0.7), (1.98, 0.8), (1.05, 0.93),
            (-1.35, 0.98), (-2.08, 0.94), (-2.18, 0.72)]
    p.prism(body, -half, half, paint, 0.07)
    roof = [(-1.45, 0.93), (-0.95, 1.4), (-0.6, 1.47), (0.25, 1.45), (0.55, 1.36), (1.12, 0.9)]
    p.prism(roof, -half + 0.12, half - 0.12, paint, 0.05)
    for side in (-1, 1):
        out0, out1 = sorted((side * (half - 0.125), side * (half - 0.105)))
        p.prism([(-1.24, 0.99), (-0.9, 1.34), (-0.25, 1.37), (-0.25, 0.98)], out0, out1, GLASS, material=1)
        p.prism([(-0.15, 0.98), (-0.15, 1.37), (0.4, 1.33), (0.9, 0.96)], out0, out1, GLASS, material=1)
        for x in (-1.38, 1.38):  # wheels and their dark arches
            p.rod((x, side * 0.66, 0.33), (x, side * 0.9, 0.33), 0.34, TYRE, 12)
            p.rod((x, side * 0.9, 0.33), (x, side * 0.915, 0.33), 0.2, ZINC, 8)
        if wing != paint:
            a, b = sorted((side * half, side * (half + 0.012)))
            for x0, x1 in ((-2.05, -1.8), (-0.95, 0.95), (1.8, 2.05)):
                p.box(x0, x1, 0.5, 0.74, a, b, wing, back=True)
        a, b = sorted((side * (half - 0.02), side * (half + 0.18)))
        p.box(0.95, 1.1, 0.95, 1.07, a, b, paint, 0.02, back=True)
        p.box(2.14, 2.2, 0.55, 0.69, side * 0.6 - 0.17, side * 0.6 + 0.17, (0.95, 0.94, 0.85), 0.015, back=True)
        p.box(-2.2, -2.14, 0.66, 0.82, side * 0.6 - 0.17, side * 0.6 + 0.17, (0.75, 0.05, 0.04), 0.015, back=True)
    # windscreen and rear window, a little proud of the pillars
    p.poly([(1.13, -0.68, 0.93), (1.13, 0.68, 0.93), (0.57, 0.68, 1.375), (0.57, -0.68, 1.375)], GLASS, 1)
    p.poly([(-1.47, 0.68, 0.95), (-1.47, -0.68, 0.95), (-0.98, -0.68, 1.405), (-0.98, 0.68, 1.405)], GLASS, 1)
    for x in (2.18, -2.2):
        p.box(x - 0.02, x + 0.02, 0.44, 0.54, -0.24, 0.24, CREAM, back=True)  # number plates
    if name == "car_taxi":
        p.box(-0.45, 0.1, 1.47, 1.63, -0.22, 0.22, (0.95, 0.75, 0.05), 0.03, back=True)
    return p


def generator():
    """The neighbourhood generator that keeps Baghdad's lights on."""
    p = Piece("generator")
    body = (0.20, 0.36, 0.24)
    p.box(-1.5, 1.5, 0.2, 1.75, -0.6, 0.6, body, 0.05, back=True)
    p.box(-1.6, 1.6, 0.0, 0.2, -0.65, 0.65, IRON, 0.02, back=True)
    for x0 in (-1.35, -0.45, 0.45):
        p.box(x0, x0 + 0.82, 0.35, 1.6, 0.6, 0.615, (0.17, 0.31, 0.21))
        for k in range(9):
            z = 0.5 + k * 0.11
            p.box(x0 + 0.08, x0 + 0.74, z, z + 0.04, 0.615, 0.63, (0.07, 0.12, 0.09))
    p.rod((1.15, 0.0, 1.75), (1.15, 0.0, 2.55), 0.09, (0.25, 0.2, 0.17), 8)
    p.rod((-1.7, 0.0, 0.0), (-1.7, 0.0, 0.9), 0.02, IRON, 4)
    p.rod((-2.45, 0.0, 0.55), (-1.75, 0.0, 0.55), 0.36, (0.55, 0.12, 0.08), 10)
    rng = random.Random(9)
    for k in range(9):  # the tangle of cables leaving it
        x = -1.35 + k * 0.09
        mid = (x + rng.uniform(-0.3, 0.3), 0.75, rng.uniform(1.9, 2.5))
        p.rod((x, 0.45, 1.75), mid, 0.012, IRON, 3)
        p.rod(mid, (x + rng.uniform(-0.6, 0.6), 0.0, rng.uniform(2.8, 3.6)), 0.012, IRON, 3)
    return p


def pole():
    p = Piece("pole")
    concrete = (0.63, 0.61, 0.56)
    p.box(-0.13, 0.13, 0.0, 4.6, -0.13, 0.13, concrete, 0.02, back=True)
    p.box(-0.1, 0.1, 4.6, 9.0, -0.1, 0.1, concrete, 0.015, back=True)
    for z in (8.85, 8.2, 7.5):
        p.box(-0.06, 0.06, z, z + 0.09, -0.85, 0.85, IRON, back=True)
        for out in (-0.75, -0.4, 0.4, 0.75):
            p.rod((0.0, out, z + 0.09), (0.0, out, z + 0.2), 0.035, (0.75, 0.8, 0.78), 6)
    p.box(-0.28, 0.28, 5.6, 6.5, 0.13, 0.5, (0.55, 0.57, 0.55), 0.04, back=True)
    for k in range(5):
        p.box(-0.3, 0.3, 5.7 + k * 0.14, 5.76 + k * 0.14, 0.5, 0.52, IRON)
    rng = random.Random(21)
    for k in range(7):
        a = (rng.uniform(-0.1, 0.1), 0.16, 5.6)
        p.rod(a, (rng.uniform(-0.35, 0.35), rng.uniform(0.15, 0.4), rng.uniform(4.2, 5.2)), 0.012, IRON, 3)
    return p


def wires():
    """Everything strung between two poles; stretched to the real distance."""
    p = Piece("wires")
    rng = random.Random(4)
    span = 25.0
    runs = [(out, z + 0.2) for z in (8.85, 8.2, 7.5) for out in (-0.75, -0.4, 0.4, 0.75)]
    runs += [(rng.uniform(-0.2, 0.2), rng.uniform(5.2, 6.6)) for _ in range(9)]
    for out, z in runs:
        sag = rng.uniform(0.15, 0.75)
        end = out + rng.uniform(-0.15, 0.15)
        last = (0.0, out, z)
        for k in range(1, 7):
            t = k / 6
            point = (span * t, out + (end - out) * t, z - sag * 4 * t * (1 - t))
            p.rod(last, point, 0.011, IRON, 3)
            last = point
    for _ in range(5):  # private lines drooping off towards the houses
        x, z = rng.uniform(2, 23), rng.uniform(5.0, 6.2)
        side = rng.choice((-1, 1))
        mid = (x + rng.uniform(-1, 1), side * 1.3, z - 0.8)
        p.rod((x, 0.0, z), mid, 0.01, IRON, 3)
        p.rod(mid, (x + rng.uniform(-2, 2), side * 2.8, z - 0.2), 0.01, IRON, 3)
    return p


def flag():
    """The national flag on a street pole; the game writes the words on it."""
    p = Piece("flag")
    p.rod((0.0, 0.0, 0.0), (0.0, 0.0, 5.2), 0.035, ZINC, 6)
    p.ball((0.0, 0.0, 5.25), 0.07, (0.85, 0.68, 0.2))
    n = 8
    for colour, z0 in (((0.80, 0.07, 0.10), 4.68), ((0.96, 0.96, 0.95), 4.24), ((0.05, 0.05, 0.06), 3.8)):
        for k in range(n):
            x0, x1 = 0.04 + 1.9 * k / n, 0.04 + 1.9 * (k + 1) / n
            w0, w1 = math.sin(k * 1.1) * 0.07 * k / n, math.sin((k + 1) * 1.1) * 0.07 * (k + 1) / n
            p.poly([(x0, w0, z0), (x1, w1, z0), (x1, w1, z0 + 0.44), (x0, w0, z0 + 0.44)], colour)
            p.poly([(x1, w1 - 0.002, z0), (x0, w0 - 0.002, z0), (x0, w0 - 0.002, z0 + 0.44), (x1, w1 - 0.002, z0 + 0.44)], colour)
    return p


def kiosk():
    """A street seller's stand under a tin awning."""
    p = Piece("kiosk")
    p.box(-0.9, 0.9, 0.35, 0.95, -0.4, 0.4, BLUE, 0.03, back=True)
    p.box(-0.98, 0.98, 0.95, 1.03, -0.48, 0.48, WOOD, 0.012, back=True)
    for x in (-0.6, 0.6):
        p.rod((x, -0.45, 0.26), (x, 0.45, 0.26), 0.26, TYRE, 10)
    for x in (-0.9, 0.9):
        p.box(x - 0.02, x + 0.02, 1.0, 2.15, -0.42, -0.38, IRON, back=True)
    for k in range(10):
        x0 = -1.15 + k * 0.23
        colour = RED if k % 2 else CREAM
        p.poly([(x0, -0.55, 2.3), (x0, 0.75, 2.05), (x0 + 0.23, 0.75, 2.05), (x0 + 0.23, -0.55, 2.3)], colour)
        p.poly([(x0 + 0.23, -0.55, 2.295), (x0 + 0.23, 0.75, 2.045), (x0, 0.75, 2.045), (x0, -0.55, 2.295)], colour)
    rng = random.Random(12)
    bottles = [(0.85, 0.1, 0.08), (0.1, 0.5, 0.2), (0.95, 0.6, 0.05), (0.2, 0.3, 0.7), (0.9, 0.9, 0.92)]
    for k in range(12):
        x = -0.82 + k * 0.145
        c = rng.choice(bottles)
        p.rod((x, rng.uniform(0.0, 0.2), 1.03), (x, rng.uniform(0.0, 0.2), 1.28), 0.04, c, 6)
    p.rod((-0.55, -0.2, 1.03), (-0.55, -0.2, 1.35), 0.14, (0.82, 0.68, 0.3), 10)  # the tea urn
    p.ball((-0.55, -0.2, 1.4), 0.1, (0.82, 0.68, 0.3), 0.6)
    return p


def fruit_stall():
    p = Piece("fruit_stall")
    for x in (-1.0, 0.0, 1.0):
        p.box(x - 0.46, x + 0.46, 0.0, 0.55, -0.35, 0.35, WOOD_DARK, 0.015, back=True)
        p.box(x - 0.48, x + 0.48, 0.55, 0.7, -0.4, 0.45, WOOD, 0.015, back=True)
    rng = random.Random(8)
    for x, colour, r in ((-1.0, (0.95, 0.5, 0.04), 0.085), (0.0, (0.72, 0.07, 0.06), 0.075), (1.0, (0.42, 0.62, 0.1), 0.08)):
        for row in range(4):
            for col in range(5):
                p.ball((x - 0.32 + col * 0.16 + rng.uniform(-0.02, 0.02), -0.25 + row * 0.19, 0.74 + rng.uniform(0, 0.03)), r, colour)
        for col in range(4):
            for row in range(2):
                p.ball((x - 0.24 + col * 0.16, -0.14 + row * 0.19, 0.86), r, colour)
    return p


def cafe():
    """Plastic chairs round a small table under an umbrella."""
    p = Piece("cafe")
    p.rod((0, 0, 0), (0, 0, 2.3), 0.025, ZINC, 6)
    p.rod((0, 0, 0.68), (0, 0, 0.72), 0.42, CREAM, 12)
    for k in range(10):
        a0, a1 = k * math.tau / 10, (k + 1) * math.tau / 10
        e0 = (math.cos(a0) * 1.15, math.sin(a0) * 1.15, 2.02)
        e1 = (math.cos(a1) * 1.15, math.sin(a1) * 1.15, 2.02)
        colour = GREEN if k % 2 else CREAM
        p.poly([e0, e1, (0, 0, 2.4)], colour)
        p.poly([(e1[0], e1[1], 2.015), (e0[0], e0[1], 2.015), (0, 0, 2.395)], colour)
    for k, colour in enumerate((RED, CREAM, BLUE)):
        a = k * math.tau / 3 + 0.4
        cx, co = math.cos(a) * 0.78, math.sin(a) * 0.78
        p.box(cx - 0.21, cx + 0.21, 0.42, 0.47, co - 0.21, co + 0.21, colour, 0.015, back=True)
        for dx in (-0.18, 0.18):
            for dy in (-0.18, 0.18):
                p.box(cx + dx - 0.018, cx + dx + 0.018, 0.0, 0.42, co + dy - 0.018, co + dy + 0.018, colour, back=True)
        bx, bo = cx + math.cos(a) * 0.2, co + math.sin(a) * 0.2
        p.box(bx - 0.03 - abs(math.sin(a)) * 0.16, bx + 0.03 + abs(math.sin(a)) * 0.16, 0.47, 0.92,
              bo - 0.03 - abs(math.cos(a)) * 0.16, bo + 0.03 + abs(math.cos(a)) * 0.16, colour, 0.015, back=True)
    return p


def bin_():
    p = Piece("bin")
    green = (0.06, 0.34, 0.2)
    p.prism([(-0.5, 0.18), (0.5, 0.18), (0.62, 1.1), (-0.62, 1.1)], -0.42, 0.42, green, 0.04)
    p.box(-0.66, 0.66, 1.1, 1.2, -0.47, 0.47, (0.05, 0.25, 0.15), 0.03, back=True)
    for x in (-0.42, 0.42):
        p.rod((x, -0.4, 0.12), (x, -0.3, 0.12), 0.12, TYRE, 8)
        p.rod((x, 0.3, 0.12), (x, 0.4, 0.12), 0.12, TYRE, 8)
    rng = random.Random(2)
    for _ in range(6):
        p.ball((rng.uniform(-0.9, 0.9), rng.uniform(0.35, 0.8), 0.09), rng.uniform(0.09, 0.17),
               rng.choice([(0.08, 0.08, 0.09), (0.15, 0.3, 0.55), (0.82, 0.82, 0.8)]), 0.7)
    return p


def planter():
    p = Piece("planter")
    p.prism([(-0.42, 0.0), (0.42, 0.0), (0.52, 0.55), (-0.52, 0.55)], -0.45, 0.45, (0.64, 0.6, 0.52), 0.03)
    rng = random.Random(6)
    for _ in range(16):
        p.ball((rng.uniform(-0.35, 0.35), rng.uniform(-0.3, 0.3), rng.uniform(0.65, 1.2)), rng.uniform(0.16, 0.3),
               rng.choice([(0.12, 0.33, 0.1), (0.2, 0.42, 0.12), (0.08, 0.26, 0.09)]))
    for _ in range(9):
        p.ball((rng.uniform(-0.45, 0.45), rng.uniform(-0.4, 0.4), rng.uniform(0.85, 1.35)), 0.045, (0.88, 0.1, 0.35))
    return p


def billboard():
    """A roadside board; the game writes the advertisement."""
    p = Piece("billboard")
    for x in (-1.7, 1.7):
        p.box(x - 0.07, x + 0.07, 0.0, 4.4, -0.07, 0.07, IRON, 0.01, back=True)
    p.box(-2.5, 2.5, 2.6, 4.6, 0.07, 0.17, (0.2, 0.2, 0.22), 0.02, back=True)
    p.box(-2.38, 2.38, 2.72, 4.48, 0.17, 0.18, SIGN, back=True)
    for x in (-1.6, 0.0, 1.6):
        p.rod((x, 0.17, 4.6), (x, 0.6, 4.75), 0.02, IRON, 4)
        p.box(x - 0.14, x + 0.14, 4.7, 4.78, 0.55, 0.72, IRON, back=True)
    return p


# MARK: the roofs

def dish():
    p = Piece("dish")
    p.rod((0, 0, 0), (0, 0, 0.75), 0.025, IRON, 5)
    centre = Vector((0.0, 0.1, 0.9))
    face = Vector((0.0, 0.75, 0.66)).normalized()
    side = Vector((1.0, 0.0, 0.0))
    up = face.cross(side).normalized()
    rim = [centre + (side * math.cos(k * math.tau / 12) + up * math.sin(k * math.tau / 12)) * 0.55 for k in range(12)]
    back = centre - face * 0.16
    for k in range(12):
        a, b = rim[k], rim[(k + 1) % 12]
        for tri, colour in (((a, b, back), (0.84, 0.85, 0.83)), ((b, a, back + face * 0.012), (0.7, 0.72, 0.71))):
            p.poly([(v.x, v.y, v.z) for v in tri], colour)
    tip = centre + face * 0.5
    p.rod((rim[9].x, rim[9].y, rim[9].z), (tip.x, tip.y, tip.z), 0.012, IRON, 3)
    p.ball((tip.x, tip.y, tip.z), 0.05, IRON)
    return p


def laundry():
    p = Piece("laundry")
    for x in (-1.6, 1.6):
        p.rod((x, 0, 0), (x, 0, 1.9), 0.03, IRON, 5)
    p.rod((-1.6, 0, 1.85), (1.6, 0, 1.85), 0.008, IRON, 3)
    rng = random.Random(15)
    x = -1.45
    cloths = [(0.9, 0.9, 0.92), (0.2, 0.3, 0.6), (0.7, 0.15, 0.2), (0.85, 0.7, 0.3), (0.3, 0.55, 0.45), (0.12, 0.12, 0.15)]
    while x < 1.2:
        w, h = rng.uniform(0.28, 0.6), rng.uniform(0.45, 1.0)
        c = rng.choice(cloths)
        sway = rng.uniform(-0.08, 0.08)
        p.poly([(x, sway, 1.83 - h), (x + w, sway, 1.83 - h), (x + w, 0, 1.84), (x, 0, 1.84)], c)
        p.poly([(x + w, sway - 0.004, 1.83 - h), (x, sway - 0.004, 1.83 - h), (x, -0.004, 1.84), (x + w, -0.004, 1.84)], c)
        x += w + 0.08
    return p


def stair_room():
    """The room at the head of the stairs on a flat roof."""
    p = Piece("stair_room")
    p.box(-1.1, 1.1, 0.0, 2.3, -1.0, 1.0, (0.78, 0.68, 0.5), 0.02, back=True)
    p.box(-1.2, 1.2, 2.3, 2.45, -1.1, 1.1, STONE, 0.02, back=True)
    p.box(-0.45, 0.45, 0.0, 1.95, 1.0, 1.04, (0.2, 0.3, 0.4), 0.008, back=True)
    p.box(0.6, 0.95, 1.2, 1.7, 1.0, 1.02, GLASS, material=1, back=True)
    return p


def manhole():
    p = Piece("manhole")
    for r, z, colour in ((0.42, 0.004, (0.2, 0.2, 0.2)), (0.34, 0.006, (0.12, 0.11, 0.1))):
        p.poly([(math.cos(k * math.tau / 14) * r, math.sin(k * math.tau / 14) * r, z) for k in range(14)], colour)
    for k in range(-2, 3):
        p.poly([(-0.22, k * 0.1 - 0.015, 0.008), (0.22, k * 0.1 - 0.015, 0.008), (0.22, k * 0.1 + 0.015, 0.008), (-0.22, k * 0.1 + 0.015, 0.008)], (0.28, 0.27, 0.25))
    return p


def car_white():
    return saloon("car_white")


def car_silver():
    return saloon("car_silver")


def car_black():
    return saloon("car_black")


def car_red():
    return saloon("car_red")


def car_taxi():
    return saloon("car_taxi")


STREET = [car_white, car_silver, car_black, car_red, car_taxi, generator, pole, wires, flag, kiosk, fruit_stall,
          cafe, bin_, planter, billboard, dish, laundry, stair_room, manhole]


PIECES = [window, window_wood, window_arch, balcony, shanasheel, shop_open, shop_shutter, shop_glass,
          door, cooler, ac, cornice, band, pilaster, tank] + STREET


def build():
    for node in list(bpy.data.objects):
        bpy.data.objects.remove(node, do_unlink=True)
    materials = [material("matte", 0.82, 0.0), material("glass", 0.12, 0.6)]
    nodes = {}
    for make in PIECES:
        node = make().finish(materials)
        nodes[node.name] = node
        node.data.calc_loop_triangles()
        print("PIECE", node.name, "triangles", len(node.data.loop_triangles))
    return nodes


# MARK: the picture used to judge the pieces

def preview(nodes, path):
    """A short street made of the kit, lit by a low sun."""
    scene = bpy.context.scene
    wall = Piece("wall")
    wall.box(-9.4, 9.4, 0.0, 10.4, -0.4, -0.005, BRICK, back=True)
    wall.box(-12.0, 12.0, -0.2, 0.0, -0.4, 3.5, (0.56, 0.53, 0.48), back=True)
    wall.finish([nodes["window"].data.materials[0]])

    def put(name, x, z, out=0.0):
        copy = nodes[name].copy()
        copy.location = (x, -out, z)
        scene.collection.objects.link(copy)

    xs = [-7.75, -4.65, -1.55, 1.55, 4.65, 7.75]
    ground = ["shop_open", "door", "shop_glass", "shop_shutter", "door", "shop_open"]
    first = ["window", "window_arch", "shanasheel", "balcony", "window_wood", "window"]
    second = ["window_wood", "window", "window_arch", "window", "balcony", "window_arch"]
    for k, x in enumerate(xs):
        put(ground[k], x, 0.0)
        put(first[k], x, FLOOR)
        put(second[k], x, FLOOR * 2)
        put("band", x, FLOOR)
        put("band", x, FLOOR * 2)
        put("cornice", x, 10.4)
        put("tank", x, 10.4, -0.2) if k % 3 == 0 else None
    put("cooler", -7.75, FLOOR + 0.1)
    put("ac", 7.4, FLOOR * 2 + 0.2)
    put("cooler", 1.55, FLOOR * 2 + 0.05)
    for k in range(7):
        for level in range(3):
            put("pilaster", -9.3 + k * 3.1, level * FLOOR)
    for node in nodes.values():
        node.hide_render = True

    camera = bpy.data.cameras.new("c")
    camera.lens = 40
    eye = bpy.data.objects.new("c", camera)
    scene.collection.objects.link(eye)
    eye.location = (-9.0, -19.0, 4.2)
    eye.rotation_euler = (Vector((0.4, 0.0, 5.2)) - eye.location).to_track_quat('-Z', 'Y').to_euler()
    scene.camera = eye
    sun = bpy.data.lights.new("sun", 'SUN')
    sun.energy, sun.color, sun.angle = 4.0, (1.0, 0.9, 0.76), 0.02
    lamp = bpy.data.objects.new("sun", sun)
    lamp.rotation_euler = (math.radians(48), 0, math.radians(32))
    scene.collection.objects.link(lamp)
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    back = world.node_tree.nodes.get("Background")
    back.inputs["Color"].default_value = (0.35, 0.5, 0.8, 1.0)
    back.inputs["Strength"].default_value = 0.8
    scene.world = world
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 48
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 1600, 1000
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    # the second picture: everything that stands on the pavement and the roofs
    for node in list(bpy.data.objects):
        if node.type == 'MESH' and node.name not in nodes:
            bpy.data.objects.remove(node, do_unlink=True)
    for node in nodes.values():
        node.hide_render = False
    ground = Piece("ground")
    ground.box(-16, 16, -0.2, 0.0, -14.0, 14.0, (0.42, 0.40, 0.37), back=True)
    ground.finish([nodes["window"].data.materials[0]])
    rows = [["car_white", "car_taxi", "car_black", "car_red", "car_silver"],
            ["generator", "kiosk", "fruit_stall", "cafe", "bin", "planter", "manhole"],
            ["pole", "flag", "billboard", "dish", "laundry", "stair_room"]]
    for r, row in enumerate(rows):
        for k, name in enumerate(row):
            put(name, (k - (len(row) - 1) / 2) * 5.0, 0.0, 4.0 - r * 4.5)
    put("wires", -16.0, 0.0, -5.0)
    for node in nodes.values():
        node.hide_render = True
    eye.location = (-3.0, -25.0, 13.0)
    eye.rotation_euler = (Vector((0.0, 0.0, 1.6)) - eye.location).to_track_quat('-Z', 'Y').to_euler()
    camera.lens = 38
    scene.render.filepath = path.replace(".png", "-street.png")
    bpy.ops.render.render(write_still=True)
    for node in list(bpy.data.objects):
        if node.name not in nodes:
            bpy.data.objects.remove(node, do_unlink=True)
    for node in nodes.values():
        node.hide_render = False


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    nodes = build()
    bpy.ops.export_scene.gltf(filepath=args[0], export_format='GLB', export_yup=True,
                              export_animations=False, export_apply=False)
    print("KIT written", args[0])
    if len(args) > 1:
        preview(nodes, args[1])


main()
