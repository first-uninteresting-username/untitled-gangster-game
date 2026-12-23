"""Builds every character and weapon model as glTF: `just models`.

Art: only Claude Opus 5.6 may change this (SPEC.md section 2). Blender's +Y is the game's forward,
and one unit is one meter. Each object is one joint, with its origin where it turns.
"""

import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

OUT = sys.argv[sys.argv.index("--") + 1]

COLORS = {
    "navy": (0.055, 0.13, 0.42),
    "navy_dark": (0.02, 0.04, 0.13),
    "black": (0.012, 0.013, 0.02),
    "skin": (0.78, 0.42, 0.26),
    "skin_dark": (0.28, 0.12, 0.06),
    "nose": (0.85, 0.25, 0.17),
    "white": (0.85, 0.87, 0.9),
    "gold": (1.0, 0.56, 0.08),
    "hivis": (0.75, 0.95, 0.05),
    "red": (0.8, 0.04, 0.03),
    "steel": (0.16, 0.18, 0.24),
    "steel_light": (0.42, 0.46, 0.55),
    "wood": (0.34, 0.11, 0.035),
    "wood_light": (0.55, 0.22, 0.07),
    "glove": (0.05, 0.05, 0.06),
    "sleeve": (0.62, 0.07, 0.05),
    "hair": (0.12, 0.05, 0.02),
}
METALS = {"steel", "steel_light", "gold"}


def material(name):
    found = bpy.data.materials.get(name)
    if found:
        return found
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    shader = next(n for n in made.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    shader.inputs["Base Color"].default_value = (*COLORS[name], 1.0)
    shader.inputs["Roughness"].default_value = 0.38 if name in METALS else 0.8
    shader.inputs["Metallic"].default_value = 0.55 if name in METALS else 0.0
    return made


class Joint:
    """One object, made of simple solids given in model space."""

    def __init__(self, name, pivot=(0, 0, 0), parent=None):
        self.pivot = Vector(pivot)
        self.mesh = bpy.data.meshes.new(name)
        self.object = bpy.data.objects.new(name, self.mesh)
        bpy.context.collection.objects.link(self.object)
        self.object.location = self.pivot
        if parent:
            self.object.parent = parent.object
            self.object.location = self.pivot - parent.pivot
        self.solid = bmesh.new()

    def _take(self, part, color, at, turn, bevel):
        if bevel:
            bmesh.ops.bevel(
                part, geom=part.edges[:], offset=bevel, segments=1, affect="EDGES", profile=0.5
            )
        rotation = Matrix.Rotation(math.radians(turn[2]), 4, "Z")
        rotation @= Matrix.Rotation(math.radians(turn[1]), 4, "Y")
        rotation @= Matrix.Rotation(math.radians(turn[0]), 4, "X")
        part.transform(Matrix.Translation(Vector(at) - self.pivot) @ rotation)
        if color not in self.mesh.materials:
            self.mesh.materials.append(material(color))
        index = self.mesh.materials.find(color)
        for face in part.faces:
            face.material_index = index
        scratch = bpy.data.meshes.new("scratch")
        part.to_mesh(scratch)
        part.free()
        self.solid.from_mesh(scratch)
        bpy.data.meshes.remove(scratch)
        return self

    def box(self, color, size, at, turn=(0, 0, 0), taper=(1, 1), bevel=None):
        """`taper` scales the top."""
        part = bmesh.new()
        bmesh.ops.create_cube(part, size=1.0)
        for vertex in part.verts:
            top = vertex.co.z > 0
            vertex.co.x *= size[0] * (taper[0] if top else 1)
            vertex.co.y *= size[1] * (taper[1] if top else 1)
            vertex.co.z *= size[2]
        return self._take(part, color, at, turn, min(size) * 0.16 if bevel is None else bevel)

    def tube(self, color, radius, length, at, turn=(0, 0, 0), sides=10, end=None):
        """Along Z before turning."""
        part = bmesh.new()
        bmesh.ops.create_cone(
            part,
            cap_ends=True,
            segments=sides,
            radius1=radius,
            radius2=radius if end is None else end,
            depth=length,
        )
        return self._take(part, color, at, turn, 0)

    def limb(self, color, start, end, radius, end_radius):
        """A tube from one point to another."""
        start, end = Vector(start), Vector(end)
        part = bmesh.new()
        bmesh.ops.create_cone(
            part,
            cap_ends=True,
            segments=8,
            radius1=radius,
            radius2=end_radius,
            depth=(end - start).length,
        )
        part.transform((end - start).to_track_quat("Z", "Y").to_matrix().to_4x4())
        return self._take(part, color, (start + end) / 2, (0, 0, 0), 0)

    def ball(self, color, size, at, detail=1):
        part = bmesh.new()
        bmesh.ops.create_icosphere(part, subdivisions=detail, radius=0.5)
        bmesh.ops.scale(part, vec=size, verts=part.verts)
        return self._take(part, color, at, (0, 0, 0), 0)

    def done(self):
        bmesh.ops.recalc_face_normals(self.solid, faces=self.solid.faces)
        self.solid.to_mesh(self.mesh)
        self.solid.free()
        return self


def marker(name, at, parent=None):
    made = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(made)
    made.location = at
    if parent:
        made.parent = parent.object
        made.location = Vector(at) - parent.pivot


def export(name):
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True)
    for each in list(bpy.data.objects):
        bpy.data.objects.remove(each)
    for each in list(bpy.data.meshes):
        bpy.data.meshes.remove(each)


ALONG = (-90, 0, 0)


def fist(joint, at, turn=(0, 0, 0)):
    x, y, z = at
    joint.box("glove", (0.095, 0.1, 0.115), at, turn, bevel=0.022)
    joint.box("glove", (0.035, 0.085, 0.035), (x - 0.045, y + 0.035, z + 0.05), turn)
    for i in range(3):
        joint.box("glove", (0.1, 0.03, 0.03), (x, y + 0.055, z + 0.03 - i * 0.034), turn, bevel=0.008)


def pistol():
    """A comically large revolver."""
    body = Joint("Body")
    body.box("steel", (0.062, 0.2, 0.05), (0, 0.075, 0.115))
    body.box("steel", (0.058, 0.06, 0.13), (0, -0.0, 0.075))
    body.box("steel", (0.05, 0.13, 0.022), (0, 0.075, 0.035))
    body.tube("steel_light", 0.031, 0.3, (0, 0.31, 0.105), ALONG, 8)
    body.box("steel", (0.03, 0.3, 0.03), (0, 0.31, 0.142), bevel=0.006)
    body.box("steel", (0.036, 0.22, 0.034), (0, 0.27, 0.068), bevel=0.008)
    body.tube("black", 0.019, 0.012, (0, 0.459, 0.105), ALONG, 8)
    body.box("red", (0.014, 0.035, 0.03), (0, 0.43, 0.168), bevel=0.003)
    body.box("wood_light", (0.058, 0.085, 0.17), (0, -0.045, -0.015), (22, 0, 0), (0.85, 0.75))
    body.box("steel", (0.014, 0.1, 0.012), (0, 0.055, -0.02), bevel=0)
    body.box("gold", (0.012, 0.018, 0.045), (0, 0.045, 0.012), (-15, 0, 0), bevel=0.002)
    body.done()
    drum = Joint("Cylinder", (0, 0.095, 0.078), body)
    drum.tube("steel_light", 0.054, 0.095, (0, 0.095, 0.078), ALONG, 6)
    for i in range(6):
        angle = math.tau * i / 6
        spot = (0.034 * math.cos(angle), 0.046, 0.078 + 0.034 * math.sin(angle))
        drum.tube("gold", 0.012, 0.012, spot, ALONG, 6)
    drum.done()
    hammer = Joint("Hammer", (0, -0.025, 0.12), body)
    hammer.box("steel_light", (0.018, 0.028, 0.06), (0, -0.035, 0.145), (28, 0, 0), bevel=0.004)
    hammer.done()
    arm = Joint("ArmR", (0, -0.05, -0.02), body)
    fist(arm, (0, -0.045, -0.015))
    arm.limb("white", (0.0, -0.08, -0.03), (0.01, -0.13, -0.055), 0.054, 0.056)
    arm.limb("sleeve", (0.01, -0.12, -0.05), (0.14, -0.52, -0.26), 0.05, 0.085)
    arm.done()
    marker("Muzzle", (0, 0.48, 0.105), body)
    marker("Eject", (0.05, 0.05, 0.12), body)
    export("pistol")


def shotgun():
    """Short, fat and double-barreled, with a pump anyway."""
    body = Joint("Body")
    for x in (-0.03, 0.03):
        body.tube("steel_light", 0.032, 0.52, (x, 0.4, 0.105), ALONG, 8)
        body.tube("black", 0.022, 0.012, (x, 0.658, 0.105), ALONG, 8)
    body.box("steel", (0.135, 0.035, 0.08), (0, 0.63, 0.105), bevel=0.01)
    body.box("steel", (0.1, 0.27, 0.13), (0, 0.045, 0.075), bevel=0.02)
    body.box("gold", (0.104, 0.09, 0.05), (0, 0.06, 0.085), bevel=0.008)
    body.tube("steel", 0.024, 0.42, (0, 0.38, 0.045), ALONG, 8)
    body.box("red", (0.014, 0.03, 0.028), (0, 0.63, 0.158), bevel=0.003)
    body.box("wood", (0.07, 0.1, 0.15), (0, -0.115, 0.01), (42, 0, 0))
    body.box("wood", (0.068, 0.27, 0.12), (0, -0.27, 0.0), (12, 0, 0), (1, 0.9))
    body.box("black", (0.072, 0.03, 0.14), (0, -0.405, -0.03), (12, 0, 0))
    body.box("steel", (0.016, 0.09, 0.012), (0, -0.035, -0.02), bevel=0)
    body.done()
    pump = Joint("Pump", (0, 0.4, 0.04), body)
    pump.box("wood_light", (0.105, 0.19, 0.085), (0, 0.4, 0.035), bevel=0.02)
    for i in range(4):
        pump.box("wood", (0.11, 0.014, 0.07), (0, 0.34 + i * 0.04, 0.032), bevel=0)
    pump.done()
    left = Joint("ArmL", (0, 0.4, 0.0), pump)
    fist(left, (-0.01, 0.39, -0.02))
    left.limb("white", (-0.03, 0.35, -0.045), (-0.055, 0.31, -0.065), 0.054, 0.056)
    left.limb("sleeve", (-0.05, 0.32, -0.06), (-0.3, -0.1, -0.3), 0.05, 0.085)
    left.done()
    right = Joint("ArmR", (0, -0.1, 0), body)
    fist(right, (0, -0.1, 0.0))
    right.limb("white", (0.0, -0.14, -0.02), (0.015, -0.19, -0.04), 0.054, 0.056)
    right.limb("sleeve", (0.01, -0.18, -0.035), (0.17, -0.55, -0.22), 0.05, 0.085)
    right.done()
    marker("Muzzle", (0, 0.68, 0.105), body)
    marker("Eject", (0.06, 0.06, 0.1), body)
    export("shotgun")


def tommy_gun():
    """The gangster classic: a round drum, a fat barrel with cooling fins and a foregrip."""
    body = Joint("Body")
    body.box("steel", (0.066, 0.34, 0.085), (0, 0.08, 0.09), bevel=0.012)
    body.box("steel_light", (0.03, 0.05, 0.03), (0, 0.06, 0.145), bevel=0.006)
    body.tube("steel_light", 0.021, 0.34, (0, 0.41, 0.1), ALONG, 8)
    for i in range(6):
        body.tube("steel", 0.031, 0.014, (0, 0.28 + i * 0.033, 0.1), ALONG, 8)
    body.box("steel", (0.05, 0.075, 0.055), (0, 0.555, 0.1), bevel=0.012)
    body.tube("black", 0.016, 0.012, (0, 0.594, 0.1), ALONG, 8)
    body.box("red", (0.012, 0.03, 0.03), (0, 0.54, 0.14), bevel=0.003)
    body.box("wood", (0.055, 0.075, 0.15), (0, -0.06, -0.015), (22, 0, 0), (0.9, 0.8))
    body.box("wood", (0.055, 0.26, 0.1), (0, -0.24, 0.045), (14, 0, 0), (1, 0.9))
    body.box("black", (0.058, 0.025, 0.125), (0, -0.37, 0.01), (14, 0, 0))
    body.tube("steel", 0.105, 0.062, (0, 0.13, -0.045), (0, 90, 90), 12)
    body.tube("gold", 0.045, 0.07, (0, 0.13, -0.045), (0, 90, 90), 8)
    body.box("wood_light", (0.05, 0.055, 0.13), (0, 0.33, 0.01), (-12, 0, 0), (1, 1.1))
    body.done()
    left = Joint("ArmL", (0, 0.33, 0.0), body)
    fist(left, (-0.005, 0.325, 0.0))
    left.limb("white", (-0.03, 0.285, -0.04), (-0.055, 0.245, -0.06), 0.054, 0.056)
    left.limb("sleeve", (-0.05, 0.255, -0.055), (-0.3, -0.16, -0.3), 0.05, 0.085)
    left.done()
    right = Joint("ArmR", (0, -0.06, 0), body)
    fist(right, (0, -0.06, -0.015))
    right.limb("white", (0.0, -0.1, -0.035), (0.015, -0.15, -0.055), 0.054, 0.056)
    right.limb("sleeve", (0.01, -0.14, -0.05), (0.17, -0.52, -0.24), 0.05, 0.085)
    right.done()
    marker("Muzzle", (0, 0.61, 0.1), body)
    marker("Eject", (0.04, 0.08, 0.12), body)
    export("tommy_gun")


def person(torso, shoulder, belly, legs="navy_dark", radio=True):
    """Joints shared by all people: big head and hands, short legs. 1.8 m with the hat."""
    hips = Joint("Hips", (0, 0, 0.6))
    hips.box(legs, (belly[0] * 0.92, belly[1] * 0.9, 0.18), (0, 0, 0.62), bevel=0.04)
    hips.box("black", (belly[0] * 0.98, belly[1] * 0.97, 0.06), (0, 0, 0.7), bevel=0.012)
    hips.box("gold", (0.09, 0.03, 0.06), (0, belly[1] * 0.49, 0.7), bevel=0.01)
    hips.done()
    for side, x in (("L", -1), ("R", 1)):
        leg = Joint("Leg" + side, (x * 0.13, 0, 0.6), hips)
        leg.box(legs, (0.2, 0.22, 0.5), (x * 0.13, 0, 0.36), taper=(1.12, 1.12), bevel=0.03)
        leg.box("black", (0.21, 0.34, 0.13), (x * 0.135, 0.055, 0.065), taper=(0.9, 0.75), bevel=0.03)
        leg.done()
    chest = Joint("Torso", (0, 0, 0.66), hips)
    chest.box(torso, (belly[0], belly[1], 0.34), (0, 0.015, 0.86), taper=(1.0, 0.85), bevel=0.07)
    chest.box(torso, (shoulder, belly[1] * 0.78, 0.3), (0, 0, 1.08), taper=(0.8, 0.8), bevel=0.07)
    if radio:
        chest.box("black", (0.05, 0.05, 0.13), (-0.2, belly[1] * 0.38, 1.12), bevel=0.01)
        chest.tube("black", 0.008, 0.12, (-0.2, belly[1] * 0.38, 1.24), sides=5)
    return hips, chest


def arm(side, parent, sleeve, skin, shoulder):
    x = (-1 if side == "L" else 1) * (shoulder * 0.5 + 0.035)
    made = Joint("Arm" + side, (x, 0, 1.14), parent)
    made.box(sleeve, (0.17, 0.19, 0.27), (x, 0, 1.04), taper=(0.85, 0.85), bevel=0.04)
    made.box(skin, (0.115, 0.125, 0.22), (x, 0, 0.83), bevel=0.02)
    made.box(skin, (0.15, 0.16, 0.15), (x, 0, 0.67), bevel=0.03)
    return made, x


def face(head, skin, shades):
    head.tube(skin, 0.1, 0.16, (0, -0.01, 1.25), sides=8)
    head.box(skin, (0.36, 0.34, 0.33), (0, 0, 1.43), taper=(0.92, 0.92), bevel=0.06)
    head.box(skin, (0.4, 0.07, 0.09), (0, 0, 1.42), bevel=0.02)
    head.ball("nose" if skin == "skin" else skin, (0.1, 0.13, 0.1), (0, 0.2, 1.42))
    if shades:
        for x in (-0.085, 0.085):
            head.box("black", (0.15, 0.04, 0.09), (x, 0.17, 1.49), taper=(1.1, 1), bevel=0.012)
        head.box("black", (0.35, 0.03, 0.025), (0, 0.17, 1.52), bevel=0)
    else:
        for x in (-0.085, 0.085):
            head.ball("white", (0.12, 0.06, 0.13), (x, 0.165, 1.49))
            head.ball("black", (0.045, 0.04, 0.05), (x, 0.195, 1.485))


def cop():
    """The pistol cop: a big belly, a moustache and mirror shades."""
    hips, chest = person("navy", 0.6, (0.62, 0.52))
    chest.box("navy_dark", (0.075, 0.025, 0.3), (0, 0.225, 0.99), (8, 0, 0), (0.6, 1), 0.006)
    chest.box("gold", (0.1, 0.03, 0.12), (0.16, 0.2, 1.1), (6, 0, 0), (1.2, 1), 0.012)
    chest.done()
    head = Joint("Head", (0, 0, 1.26), chest)
    face(head, "skin", True)
    head.box("hair", (0.24, 0.07, 0.07), (0, 0.185, 1.355), taper=(0.6, 0.8), bevel=0.018)
    head.tube("navy", 0.2, 0.08, (0, -0.005, 1.61), sides=10, end=0.21)
    head.tube("navy", 0.2, 0.1, (0, -0.005, 1.69), sides=10, end=0.28)
    head.tube("navy", 0.28, 0.03, (0, -0.005, 1.755), sides=10, end=0.22)
    head.box("black", (0.32, 0.17, 0.025), (0, 0.22, 1.585), (-14, 0, 0), (0.85, 0.9), 0.008)
    head.box("gold", (0.09, 0.03, 0.1), (0, 0.225, 1.68), (-20, 0, 0), bevel=0.01)
    head.done()
    left, _ = arm("L", chest, "navy", "skin", 0.6)
    left.done()
    right, x = arm("R", chest, "navy", "skin", 0.6)
    right.box("steel", (0.065, 0.1, 0.36), (x, 0.045, 0.49), bevel=0.012)
    right.box("black", (0.05, 0.15, 0.08), (x, -0.02, 0.64), bevel=0.01)
    right.done()
    marker("Muzzle", (x, 0.045, 0.29), right)
    export("cop")


def baton_cop():
    """The one that runs at you: thin, wide-eyed, in a helmet and a bright vest."""
    hips, chest = person("hivis", 0.56, (0.44, 0.34))
    chest.box("white", (0.455, 0.355, 0.05), (0, 0.012, 0.88), bevel=0.004)
    chest.box("white", (0.445, 0.32, 0.05), (0, 0.006, 1.0), bevel=0.004)
    chest.done()
    head = Joint("Head", (0, 0, 1.26), chest)
    face(head, "skin_dark", False)
    head.box("white", (0.2, 0.04, 0.05), (0, 0.165, 1.33), bevel=0.01)
    head.ball("white", (0.5, 0.52, 0.42), (0, -0.02, 1.6), 2)
    head.box("navy", (0.09, 0.5, 0.05), (0, -0.02, 1.795), bevel=0.012)
    head.box("black", (0.34, 0.12, 0.03), (0, 0.24, 1.6), (-10, 0, 0), bevel=0.008)
    head.done()
    left, _ = arm("L", chest, "navy", "skin_dark", 0.56)
    left.done()
    right, x = arm("R", chest, "navy", "skin_dark", 0.56)
    right.tube("black", 0.035, 0.75, (x, 0.3, 0.66), ALONG, 7, 0.045)
    right.tube("red", 0.05, 0.05, (x, 0.66, 0.66), ALONG, 7)
    right.done()
    marker("Muzzle", (x, 0.7, 0.66), right)
    export("baton_cop")


def gangster():
    """The player: a red tracksuit, a gold chain and a flat cap."""
    hips, chest = person("sleeve", 0.6, (0.48, 0.36), "sleeve", radio=False)
    chest.box("white", (0.03, 0.02, 0.42), (0, 0.19, 0.95), (3, 0, 0), bevel=0)
    chest.box("gold", (0.2, 0.03, 0.035), (0, 0.17, 1.15), bevel=0.008)
    chest.box("gold", (0.09, 0.03, 0.09), (0, 0.2, 1.07), (0, 45, 0), bevel=0.012)
    chest.done()
    head = Joint("Head", (0, 0, 1.26), chest)
    face(head, "skin", False)
    head.box("hair", (0.375, 0.2, 0.2), (0, -0.09, 1.5), bevel=0.04)
    head.box("hair", (0.3, 0.05, 0.035), (0, 0.18, 1.575), bevel=0.008)
    head.box("navy_dark", (0.42, 0.44, 0.13), (0, -0.01, 1.66), taper=(0.85, 0.8), bevel=0.04)
    head.box("navy_dark", (0.36, 0.18, 0.035), (0, 0.23, 1.62), (-10, 0, 0), bevel=0.01)
    head.done()
    for side in ("L", "R"):
        made, x = arm(side, chest, "sleeve", "sleeve", 0.6)
        made.box("white", (0.176, 0.05, 0.27), (x, 0, 1.04), taper=(0.85, 1), bevel=0)
        made.box("glove", (0.155, 0.165, 0.155), (x, 0, 0.67), bevel=0.03)
        made.done()
    export("gangster")


def gas_barrel():
    """Red means that it explodes. Centered, like all props."""
    body = Joint("Body")
    body.tube("red", 0.29, 0.86, (0, 0, 0), sides=12)
    for z in (-0.43, 0.0, 0.43):
        body.tube("steel", 0.305, 0.045, (0, 0, z), sides=12)
    body.tube("gold", 0.294, 0.14, (0, 0, 0.21), sides=12)
    body.tube("steel_light", 0.05, 0.04, (0.12, 0, 0.45), sides=8)
    body.done()
    export("gas_barrel")


for each in list(bpy.data.objects):
    bpy.data.objects.remove(each)
for build in (pistol, tommy_gun, shotgun, cop, baton_cop, gangster, gas_barrel):
    build()
