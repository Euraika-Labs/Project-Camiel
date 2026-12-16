"""Build the 3D props for Camiel's language world (Taalwereld).

Run with Blender 4.2 or newer, from the repository root:

    blender --background --factory-startup --python scripts/tools/build_language_props.py

Each prop is a soft, toy-like low-poly object in metres with its origin at
the bottom centre and its front toward Blender -Y (glTF +Z, toward Godot's
camera). One GLB per word is written to assets/language/models/<word>.glb.
The world scales every prop to its picture cell, so only proportions matter.
"""
from math import cos, pi, radians, sin
from pathlib import Path
import sys

import bpy

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "language" / "models"

# Picture-book colours, matched to the SVG cards in scripts/language/world/art.gd.
PALETTE = {
    "red": (0.91, 0.25, 0.24), "yellow": (1.0, 0.82, 0.25), "blue": (0.25, 0.53, 0.84),
    "white": (0.98, 0.97, 0.94), "green": (0.30, 0.69, 0.31), "leaf": (0.49, 0.75, 0.27),
    "dark_green": (0.18, 0.49, 0.20), "brown": (0.55, 0.35, 0.20), "wood": (0.79, 0.55, 0.31),
    "light_wood": (0.88, 0.69, 0.45), "crust": (0.76, 0.47, 0.21), "crumb": (0.96, 0.84, 0.60),
    "pink": (1.0, 0.56, 0.68), "banana": (1.0, 0.86, 0.30), "tip": (0.36, 0.25, 0.14),
    "black": (0.12, 0.10, 0.09), "grey": (0.75, 0.76, 0.78), "glass": (0.80, 0.92, 1.0),
    "water": (0.31, 0.70, 0.94), "sky": (0.75, 0.90, 1.0),
}


def _hex(code):
    return tuple(int(code[i:i + 2], 16) / 255 for i in (0, 2, 4))


# Animals, the doll and the body parts, from the same cards.
PALETTE.update({name: _hex(code) for name, code in {
    "tan": "d9a066", "tan_dark": "c98b4f", "ear_brown": "8a5a33", "cream": "f4dcb8", "nose": "2b1d14",
    "tongue": "ef7b8b", "orange": "f0a04b", "orange_dark": "c46f1e", "cat_cream": "fde3c0",
    "cat_eye": "8fd16f", "inner_pink": "f6b6c3", "pad": "ef9aa8", "bird": "5aa7f0", "bird_dark": "3f86d6",
    "bird_belly": "d6ecff", "beak": "f7a531", "bunny": "857b70", "bear": "a8693a", "bear_light": "e3b07e",
    "skin": "f6c9a4", "hair": "e2a23b", "dress": "ef6fa8", "shoe": "c0392b", "blanket": "7cc3f0",
    "camiel": "2b2420", "loaf": "d98f45", "loaf_dark": "8a4f1d", "cloud": "c9d6e3", "sun": "ffd23f", "iris": "a8693a",
}.items()})


def srgb_to_linear(value):
    return value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4


def material(name, alpha=1.0, roughness=0.75):
    key = f"{name}_{alpha}"
    if key in bpy.data.materials:
        return bpy.data.materials[key]
    made = bpy.data.materials.new(key)
    made.use_nodes = True
    bsdf = made.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*[srgb_to_linear(c) for c in PALETTE[name]], 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        made.surface_render_method = "BLENDED"
    return made


def finish(obj, mat, smooth=True, bevel=0.0, segments=3):
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    if bevel > 0.0:
        modifier = obj.modifiers.new("bevel", "BEVEL")
        modifier.width = bevel
        modifier.segments = segments
        modifier.limit_method = "ANGLE"
    if smooth:
        for poly in obj.data.polygons:
            poly.use_smooth = True
    return obj


def sphere(mat, at, radius, scale=(1, 1, 1), segments=32, rings=16):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, radius=radius, location=at)
    obj = bpy.context.active_object
    obj.scale = scale
    return finish(obj, mat)


def box(mat, at, size, bevel=0.03):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=at)
    obj = bpy.context.active_object
    obj.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return finish(obj, mat, smooth=False, bevel=bevel)


def cylinder(mat, at, radius, depth, rotation=(0, 0, 0), radius_top=None, vertices=32, bevel=0.0):
    if radius_top is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=at, rotation=rotation)
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=radius, radius2=radius_top, depth=depth, location=at, rotation=rotation)
    obj = bpy.context.active_object
    finish(obj, mat, smooth=False, bevel=bevel)
    for poly in obj.data.polygons:
        poly.use_smooth = abs(poly.normal.z) < 0.5
    return obj


def group(name, parts, pivot):
    """Join parts into one moving node named `name` whose origin is the hinge
    or centre it turns around in the game (a tail's root, a wing's shoulder)."""
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.convert(target="MESH")
    if len(parts) > 1:
        bpy.ops.object.join()
    joined = bpy.context.active_object
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    joined.name = name
    bpy.context.scene.cursor.location = pivot
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    bpy.context.scene.cursor.location = (0, 0, 0)
    return joined


def eyes(at_x, y, z, radius, colour="nose"):
    """A pair of eyes with a white glint each, mirrored on x."""
    out = []
    for side in (-1, 1):
        out.append(sphere(material(colour, roughness=0.3), (side * at_x, y, z), radius))
        out.append(sphere(material("white", roughness=0.2), (side * at_x + radius * 0.35, y - radius * 0.8, z + radius * 0.35),
                          radius * 0.32))
    return out


def whiskers(x, y, z, length=0.2):
    out = []
    for side in (-1, 1):
        for tilt in (-8, 8):
            out.append(cylinder(material("nose"), (side * x, y, z), 0.006, length,
                                rotation=(0, radians(90 + tilt * side), 0), vertices=6))
    return out


def text_mesh(letter, mat, at, size):
    bpy.ops.object.text_add(location=at, rotation=(radians(90), 0, 0))
    obj = bpy.context.active_object
    obj.data.body = letter
    obj.data.size = size
    obj.data.extrude = size * 0.12
    obj.data.align_x = "CENTER"
    bpy.ops.object.convert(target="MESH")
    obj = bpy.context.active_object
    return finish(obj, mat, smooth=False)


# --- props -------------------------------------------------------------------

def build_bal():
    """A beach ball: six coloured segments around the vertical axis."""
    bpy.ops.mesh.primitive_uv_sphere_add(segments=36, ring_count=18, radius=0.5, location=(0, 0, 0.5))
    ball = bpy.context.active_object
    colours = ["red", "white", "yellow", "white", "blue", "white"]
    for name in colours:
        ball.data.materials.append(material(name, roughness=0.45))
    for poly in ball.data.polygons:
        x, y = poly.center.x, poly.center.y
        angle = (Vector2Angle(x, y) + pi) / (2 * pi)
        poly.material_index = int(angle * len(colours)) % len(colours)
        poly.use_smooth = True
    # Rotate so a coloured stripe faces the camera and the poles sit sideways.
    ball.rotation_euler = (radians(-20), radians(25), 0)
    return [ball]


def Vector2Angle(x, y):
    from math import atan2
    return atan2(y, x)


def build_appel():
    body = sphere(material("red", roughness=0.4), (0, 0, 0.42), 0.45, scale=(1.0, 1.0, 0.92))
    dimple = sphere(material("red", roughness=0.4), (0, 0, 0.78), 0.12, scale=(1.0, 1.0, 0.4))
    stem = cylinder(material("brown"), (0.02, 0, 0.9), 0.035, 0.22, rotation=(0, radians(12), 0))
    leaf = sphere(material("leaf"), (0.16, -0.02, 0.92), 0.14, scale=(1.0, 0.45, 0.18))
    leaf.rotation_euler = (0, radians(-25), radians(-15))
    shine = sphere(material("white", roughness=0.2), (-0.2, -0.36, 0.6), 0.07, scale=(0.6, 0.3, 1.0))
    return [body, dimple, stem, leaf, shine]


def build_banaan():
    """A curved banana built from a bevelled Bezier curve with tapered ends."""
    curve = bpy.data.curves.new("banaan_curve", "CURVE")
    curve.dimensions = "3D"
    spline = curve.splines.new("BEZIER")
    spline.bezier_points.add(2)
    points = [(-0.55, 0, 0.55), (0, 0, 0.16), (0.55, 0, 0.55)]
    for point, co in zip(spline.bezier_points, points):
        point.co = co
        point.handle_left_type = point.handle_right_type = "AUTO"
    spline.bezier_points[0].radius = 0.25
    spline.bezier_points[1].radius = 1.0
    spline.bezier_points[2].radius = 0.35
    curve.bevel_depth = 0.16
    curve.bevel_resolution = 6
    curve.resolution_u = 24
    curve.use_fill_caps = True
    obj = bpy.data.objects.new("banaan", curve)
    bpy.context.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.convert(target="MESH")
    obj = bpy.context.active_object
    finish(obj, material("banana", roughness=0.55))
    tip_left = sphere(material("tip"), (-0.56, 0, 0.56), 0.05)
    stalk = cylinder(material("tip"), (0.62, 0, 0.64), 0.05, 0.16, rotation=(0, radians(40), 0))
    return [obj, tip_left, stalk]


def build_brood():
    """A golden tin loaf like the card: a softly rounded body under a domed
    crust with three dark diagonal cuts and a dusting of flour."""
    crust = material("loaf", roughness=0.85)
    body = box(crust, (0, 0, 0.25), (1.0, 0.62, 0.5), bevel=0.16)
    body.modifiers["bevel"].segments = 6
    for poly in body.data.polygons:
        poly.use_smooth = True
    parts = [body, sphere(crust, (0, 0, 0.47), 0.5, scale=(1.02, 0.63, 0.38))]
    for x in (-0.26, 0.0, 0.26):
        top = 0.47 + 0.19 * (1 - (x / 0.51) ** 2) ** 0.5
        cut = sphere(material("loaf_dark"), (x, -0.02, top - 0.02), 0.16, scale=(0.2, 1.0, 0.14))
        cut.rotation_euler = (0, 0, radians(32))
        parts.append(cut)
    for x, z in [(-0.3, 0.24), (0.05, 0.16), (0.3, 0.3), (-0.12, 0.36)]:
        parts.append(sphere(material("white"), (x, -0.315, z), 0.018, scale=(1.0, 0.4, 1.0)))
    return parts


def build_water():
    """A clear glass with blue water in it."""
    glass = cylinder(material("glass", alpha=0.35, roughness=0.1), (0, 0, 0.42), 0.27, 0.84, radius_top=0.33)
    water = cylinder(material("water", roughness=0.15), (0, 0, 0.3), 0.25, 0.56, radius_top=0.295)
    bottom = cylinder(material("glass", roughness=0.1), (0, 0, 0.025), 0.27, 0.05)
    drop = sphere(material("water", roughness=0.15), (0.42, -0.1, 0.92), 0.07, scale=(1.0, 1.0, 1.4))
    return [glass, water, bottom, drop]


def build_stoel():
    wood = material("wood")
    parts = [box(material("light_wood"), (0, 0, 0.48), (0.7, 0.66, 0.08), bevel=0.025)]
    for x in (-0.3, 0.3):
        for y in (-0.27, 0.27):
            parts.append(box(wood, (x, y, 0.22), (0.07, 0.07, 0.46), bevel=0.015))
        parts.append(box(wood, (x, 0.29, 0.86), (0.07, 0.07, 0.72), bevel=0.015))
    for z in (0.78, 1.04):
        parts.append(box(material("light_wood"), (0, 0.29, z), (0.62, 0.06, 0.1), bevel=0.02))
    return parts


def build_tafel():
    wood = material("wood")
    parts = [box(material("light_wood"), (0, 0, 0.7), (1.3, 0.8, 0.09), bevel=0.03)]
    for x in (-0.55, 0.55):
        for y in (-0.3, 0.3):
            parts.append(box(wood, (x, y, 0.33), (0.09, 0.09, 0.66), bevel=0.02))
    return parts


def build_boom():
    trunk = cylinder(material("brown"), (0, 0, 0.45), 0.13, 0.9, radius_top=0.09, vertices=12)
    crowns = [
        sphere(material("green"), (0, 0, 1.15), 0.45, segments=12, rings=8),
        sphere(material("leaf"), (-0.33, -0.05, 0.95), 0.32, segments=12, rings=8),
        sphere(material("dark_green"), (0.33, 0.05, 0.98), 0.33, segments=12, rings=8),
        sphere(material("leaf"), (0.05, -0.2, 1.42), 0.28, segments=12, rings=8),
    ]
    for crown in crowns:
        for poly in crown.data.polygons:
            poly.use_smooth = False
    apples = [sphere(material("red"), at, 0.06) for at in [(-0.25, -0.33, 1.0), (0.3, -0.3, 1.1), (0.05, -0.43, 1.25)]]
    return [trunk, *crowns, *apples]


def build_bloem():
    stem = cylinder(material("green"), (0, 0, 0.42), 0.035, 0.84, vertices=12)
    leaf = sphere(material("leaf"), (0.14, 0, 0.36), 0.16, scale=(1.0, 0.35, 0.45))
    leaf.rotation_euler = (0, radians(-35), 0)
    head_z = 0.92
    petals = []
    for i in range(6):
        angle = i * 2 * pi / 6
        petal = sphere(material("pink", roughness=0.6), (cos(angle) * 0.2, -0.02, head_z + sin(angle) * 0.2), 0.14,
                       scale=(1.0, 0.35, 0.75))
        petal.rotation_euler = (0, -angle + pi / 2, 0)
        petals.append(petal)
    heart = sphere(material("yellow"), (0, -0.07, head_z), 0.12, scale=(1.0, 0.6, 1.0))
    return [stem, leaf, *petals, heart]


def build_auto():
    """A red open-top car with a seat and a windscreen, so a doll sitting in
    it is plain to see."""
    red = material("red", roughness=0.4)
    parts = [
        box(red, (0, 0, 0.3), (1.2, 0.62, 0.3), bevel=0.1),
        box(material("light_wood"), (-0.22, 0, 0.5), (0.12, 0.5, 0.22), bevel=0.04),
        box(material("glass", alpha=0.35, roughness=0.1), (0.22, 0, 0.58), (0.02, 0.52, 0.22), bevel=0.0),
        box(red, (0.22, 0, 0.465), (0.05, 0.56, 0.04), bevel=0.01),
        cylinder(material("black"), (0.08, 0, 0.55), 0.09, 0.03, rotation=(0, radians(70), 0)),
        sphere(material("yellow", roughness=0.3), (0.6, -0.2, 0.33), 0.06),
        sphere(material("yellow", roughness=0.3), (0.6, 0.2, 0.33), 0.06),
    ]
    for x in (-0.36, 0.36):
        for y in (-0.31, 0.31):
            parts.append(cylinder(material("black"), (x, y, 0.17), 0.17, 0.12, rotation=(radians(90), 0, 0), bevel=0.03))
            parts.append(cylinder(material("grey"), (x, y * 1.2, 0.17), 0.07, 0.04, rotation=(radians(90), 0, 0)))
    return parts


def build_gras():
    """A tuft of grass blades, fanned out like the picture card."""
    blades = []
    shades = ["green", "leaf", "dark_green"]
    for i in range(9):
        t = i / 8.0 - 0.5
        height = 0.75 - abs(t) * 0.55 + (0.12 if i % 2 else 0.0)
        blade = cylinder(material(shades[i % 3]), (t * 0.75, (i % 3) * 0.06 - 0.06, height / 2), 0.07, height,
                         radius_top=0.004, vertices=6)
        blade.rotation_euler = (0, t * 0.9, 0)
        blades.append(blade)
    base = sphere(material("dark_green"), (0, 0, 0.0), 0.42, scale=(1.0, 0.45, 0.12))
    return [*blades, base]


def build_plas():
    """A puddle: a flat blue pool with ripples and raindrops falling in."""
    pool = cylinder(material("water", roughness=0.1), (0, 0, 0.015), 0.6, 0.03, vertices=40)
    pool.scale = (1.0, 0.62, 1.0)
    rims = []
    for radius in (0.22, 0.4):
        bpy.ops.mesh.primitive_torus_add(major_radius=radius, minor_radius=0.018, location=(0.05, 0, 0.035))
        ring = finish(bpy.context.active_object, material("sky", roughness=0.1))
        ring.scale = (1.0, 0.62, 1.0)
        rims.append(ring)
    drops = [sphere(material("water", roughness=0.15), at, 0.06, scale=(1.0, 1.0, 1.5))
             for at in [(-0.25, -0.05, 0.55), (0.1, 0.0, 0.75), (0.32, -0.05, 0.5)]]
    return [pool, *rims, *drops]


def build_deur():
    """A front door set in its frame. The blue door leaf is a separate node,
    "Leaf", hinged on its left edge so the world can swing it open onto a
    sunny outside view."""
    white = material("white")
    parts = [
        box(white, (-0.71, 0, 1.28), (0.14, 0.22, 2.56), bevel=0.02),
        box(white, (0.71, 0, 1.28), (0.14, 0.22, 2.56), bevel=0.02),
        box(white, (0, 0, 2.6), (1.56, 0.22, 0.14), bevel=0.02),
        box(material("water", roughness=0.9), (0, 0.09, 1.4), (1.3, 0.02, 2.2), bevel=0.0),
        box(material("green"), (0, 0.09, 0.15), (1.3, 0.02, 0.3), bevel=0.0),
        box(material("grey"), (0, -0.1, 0.02), (1.5, 0.26, 0.04), bevel=0.01),
    ]
    blue = material("blue", roughness=0.55)
    leaf_parts = [
        box(blue, (0, -0.03, 1.27), (1.27, 0.08, 2.48), bevel=0.03),
        box(material("water", roughness=0.55), (0, -0.075, 0.72), (0.84, 0.02, 0.8), bevel=0.03),
        cylinder(material("sky", roughness=0.1), (0, -0.075, 1.82), 0.22, 0.03, rotation=(radians(90), 0, 0)),
        cylinder(white, (0, -0.07, 1.82), 0.26, 0.02, rotation=(radians(90), 0, 0)),
        sphere(material("yellow", roughness=0.3), (0.46, -0.13, 1.18), 0.07),
    ]
    bpy.ops.object.select_all(action="DESELECT")
    for part in leaf_parts:
        part.select_set(True)
    bpy.context.view_layer.objects.active = leaf_parts[0]
    bpy.ops.object.convert(target="MESH")
    bpy.ops.object.join()
    leaf = bpy.context.active_object
    leaf.name = "Leaf"
    bpy.context.scene.cursor.location = (-0.635, -0.03, 0.0)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    bpy.context.scene.cursor.location = (0, 0, 0)
    return [*parts, leaf]


def build_raam():
    """A window with four sky panes, a white cross, a sill and pink curtains."""
    white = material("white")
    parts = [
        box(material("water", roughness=0.1), (0, 0.03, 0.78), (1.4, 0.03, 1.3), bevel=0.0),
        box(white, (0, 0, 1.47), (1.56, 0.16, 0.1), bevel=0.02),
        box(white, (0, 0, 0.09), (1.56, 0.16, 0.1), bevel=0.02),
        box(white, (-0.75, 0, 0.78), (0.1, 0.16, 1.38), bevel=0.02),
        box(white, (0.75, 0, 0.78), (0.1, 0.16, 1.38), bevel=0.02),
        box(white, (0, -0.01, 0.78), (0.06, 0.1, 1.3), bevel=0.01),
        box(white, (0, -0.01, 0.78), (1.4, 0.1, 0.06), bevel=0.01),
        box(white, (0, -0.12, 0.02), (1.84, 0.3, 0.07), bevel=0.02),
        cylinder(material("brown"), (0, -0.14, 1.66), 0.03, 2.1, rotation=(0, radians(90), 0)),
    ]
    for x in (-0.9, 0.9):
        parts.append(box(material("pink", roughness=0.8), (x, -0.13, 0.95), (0.34, 0.06, 1.42), bevel=0.04))
        parts.append(sphere(material("pink", roughness=0.8), (x, -0.17, 0.62), 0.09, scale=(1.4, 0.6, 0.6)))
    return parts


# --- animals, toys and the sleeping bed ---------------------------------------
# Moving parts are separate nodes named for how the world animates them:
# Head, Tail, WingL/WingR, EarL/EarR, ArmL/ArmR, Blanket, Zzz (see world.gd).

def build_hond():
    """The golden puppy from the card, sitting: wagging Tail, tilting Head."""
    tan, cream = material("tan"), material("cream")
    parts = [
        sphere(tan, (0, 0.06, 0.36), 0.3, scale=(0.95, 1.05, 1.2)),
        sphere(cream, (0, -0.17, 0.42), 0.17, scale=(1.0, 0.55, 1.35)),
    ]
    for side in (-1, 1):
        parts.append(cylinder(cream, (side * 0.11, -0.16, 0.17), 0.065, 0.32))
        parts.append(sphere(cream, (side * 0.11, -0.22, 0.04), 0.085, scale=(1.0, 1.3, 0.6)))
        parts.append(sphere(tan, (side * 0.22, 0.12, 0.16), 0.16, scale=(0.65, 1.15, 0.85)))
        parts.append(sphere(cream, (side * 0.23, -0.02, 0.04), 0.08, scale=(1.0, 1.5, 0.55)))
    head = [
        sphere(tan, (0, -0.08, 0.86), 0.26),
        sphere(cream, (0, -0.3, 0.79), 0.13, scale=(1.2, 0.9, 0.8)),
        sphere(material("nose", roughness=0.3), (0, -0.42, 0.83), 0.055, scale=(1.2, 0.9, 0.85)),
        sphere(material("tongue"), (0, -0.38, 0.7), 0.045, scale=(1.0, 0.6, 1.2)),
        *eyes(0.1, -0.3, 0.93, 0.042),
    ]
    for side in (-1, 1):
        ear = sphere(material("ear_brown"), (side * 0.25, -0.04, 0.8), 0.14, scale=(0.42, 0.75, 1.3))
        ear.rotation_euler = (0, side * radians(20), 0)
        head.append(ear)
    tail = sphere(material("tan_dark"), (0, 0.38, 0.42), 0.075, scale=(1.0, 1.0, 2.6))
    tail.rotation_euler = (radians(-35), 0, 0)
    return [*parts, group("Head", head, (0, -0.05, 0.64)), group("Tail", [tail], (0, 0.32, 0.26))]


def build_kat():
    """The orange cat, sitting: curled Tail and a Head that tilts."""
    orange, cream = material("orange"), material("cat_cream")
    parts = [
        sphere(orange, (0, 0.05, 0.34), 0.27, scale=(0.95, 1.05, 1.2)),
        sphere(cream, (0, -0.16, 0.36), 0.15, scale=(1.0, 0.5, 1.4)),
    ]
    for side in (-1, 1):
        parts.append(cylinder(orange, (side * 0.1, -0.15, 0.16), 0.055, 0.3))
        parts.append(sphere(cream, (side * 0.1, -0.2, 0.035), 0.07, scale=(1.0, 1.3, 0.55)))
        parts.append(sphere(orange, (side * 0.2, 0.1, 0.14), 0.14, scale=(0.65, 1.15, 0.85)))
    head = [
        sphere(orange, (0, -0.06, 0.82), 0.25, scale=(1.1, 0.95, 0.9)),
        sphere(material("tongue"), (0, -0.29, 0.8), 0.03, scale=(1.3, 0.8, 0.8)),
        *whiskers(0.17, -0.26, 0.76),
    ]
    for side in (-1, 1):
        head.append(sphere(cream, (side * 0.045, -0.27, 0.75), 0.06))
        ear = cylinder(orange, (side * 0.15, -0.04, 1.04), 0.09, 0.17, radius_top=0.006)
        ear.rotation_euler = (0, side * radians(15), 0)
        inner = cylinder(material("inner_pink"), (side * 0.15, -0.085, 1.03), 0.05, 0.12, radius_top=0.004)
        inner.rotation_euler = (0, side * radians(15), 0)
        head.append(sphere(material("cat_eye", roughness=0.3), (side * 0.1, -0.26, 0.87), 0.05, scale=(1.0, 0.5, 1.15)))
        head.append(box(material("nose"), (side * 0.1, -0.29, 0.87), (0.02, 0.012, 0.075), bevel=0.006))
        head += [ear, inner]
    for x in (-0.05, 0.0, 0.05):
        head.append(box(material("orange_dark"), (x, -0.2, 1.0), (0.022, 0.05, 0.08), bevel=0.008))
    curve = bpy.data.curves.new("kat_tail", "CURVE")
    curve.dimensions = "3D"
    spline = curve.splines.new("BEZIER")
    spline.bezier_points.add(2)
    for point, co in zip(spline.bezier_points, [(0.05, 0.28, 0.1), (0.3, 0.34, 0.28), (0.3, 0.26, 0.6)]):
        point.co = co
        point.handle_left_type = point.handle_right_type = "AUTO"
    curve.bevel_depth = 0.045
    curve.bevel_resolution = 4
    curve.use_fill_caps = True
    tail = bpy.data.objects.new("kat_tail", curve)
    bpy.context.collection.objects.link(tail)
    tail.data.materials.append(orange)
    tip = sphere(material("orange_dark"), (0.3, 0.26, 0.6), 0.05)
    return [*parts, group("Head", head, (0, -0.04, 0.62)), group("Tail", [tail, tip], (0.05, 0.28, 0.1))]


def build_vogel():
    """The blue bird: WingL and WingR flap, the Head bobs."""
    bird, dark = material("bird"), material("bird_dark")
    parts = [
        sphere(bird, (0, 0, 0.42), 0.28, scale=(0.95, 1.05, 1.0)),
        sphere(material("bird_belly"), (0, -0.13, 0.38), 0.2, scale=(1.0, 0.6, 1.0)),
        sphere(dark, (0, 0.3, 0.3), 0.12, scale=(0.9, 1.5, 0.35)),
    ]
    parts[-1].rotation_euler = (radians(-30), 0, 0)
    for side in (-1, 1):
        parts.append(cylinder(material("beak"), (side * 0.08, -0.02, 0.08), 0.018, 0.16, vertices=8))
        parts.append(box(material("beak"), (side * 0.08, -0.06, 0.012), (0.1, 0.12, 0.024), bevel=0.008))
    head = [
        sphere(bird, (0, -0.06, 0.74), 0.19),
        cylinder(material("beak", roughness=0.4), (0, -0.27, 0.73), 0.06, 0.14, rotation=(radians(90), 0, 0), radius_top=0.004),
        sphere(dark, (0, 0.0, 0.94), 0.05, scale=(0.5, 1.0, 1.6)),
        *eyes(0.08, -0.2, 0.79, 0.03),
    ]
    for side in (-1, 1):
        head.append(sphere(material("pad"), (side * 0.11, -0.19, 0.7), 0.025, scale=(1.0, 0.4, 0.8)))
    wings = []
    for side, name in ((-1, "WingL"), (1, "WingR")):
        wing = sphere(dark, (side * 0.27, 0.03, 0.44), 0.16, scale=(0.35, 0.9, 1.25))
        wing.rotation_euler = (radians(15), 0, side * radians(-8))
        wings.append(group(name, [wing], (side * 0.22, 0.0, 0.58)))
    return [*parts, group("Head", head, (0, -0.04, 0.58)), *wings]


def build_konijn():
    """The pale bunny: EarL and EarR twitch."""
    fur, white = material("bunny"), material("white")
    parts = [
        sphere(fur, (0, 0.05, 0.34), 0.29, scale=(0.95, 1.05, 1.15)),
        sphere(white, (0, -0.17, 0.36), 0.17, scale=(1.0, 0.5, 1.2)),
        sphere(white, (0, 0.33, 0.25), 0.09),
        sphere(fur, (0, -0.07, 0.78), 0.24),
        sphere(material("tongue"), (0, -0.3, 0.74), 0.028, scale=(1.3, 0.8, 0.8)),
        box(white, (0, -0.29, 0.665), (0.05, 0.02, 0.045), bevel=0.008),
        *eyes(0.09, -0.27, 0.83, 0.035),
        *whiskers(0.16, -0.27, 0.72, 0.16),
    ]
    for side in (-1, 1):
        parts.append(sphere(white, (side * 0.18, -0.12, 0.05), 0.09, scale=(1.0, 1.9, 0.55)))
        parts.append(sphere(white, (side * 0.09, -0.22, 0.12), 0.06))
        parts.append(sphere(material("dress"), (side * 0.14, -0.25, 0.72), 0.045, scale=(1.0, 0.4, 1.0)))
    ears = []
    for side, name in ((-1, "EarL"), (1, "EarR")):
        outer = sphere(fur, (side * 0.09, -0.02, 1.18), 0.08, scale=(0.75, 0.45, 2.4))
        inner = sphere(material("dress"), (side * 0.09, -0.05, 1.16), 0.05, scale=(0.7, 0.3, 2.1))
        for ear in (outer, inner):
            ear.rotation_euler = (0, side * radians(-10), 0)
        ears.append(group(name, [outer, inner], (side * 0.08, -0.03, 0.96)))
    return [*parts, *ears]


def build_beer():
    """The teddy bear, sitting: ArmR waves, the Head tilts."""
    bear, light = material("bear"), material("bear_light")
    parts = [
        sphere(bear, (0, 0.04, 0.4), 0.28, scale=(1.0, 0.95, 1.15)),
        sphere(light, (0, -0.17, 0.38), 0.16, scale=(1.0, 0.45, 1.15)),
    ]
    for side in (-1, 1):
        parts.append(cylinder(bear, (side * 0.14, -0.2, 0.12), 0.09, 0.3, rotation=(radians(90), 0, 0)))
        parts.append(sphere(light, (side * 0.14, -0.355, 0.12), 0.07, scale=(1.0, 0.3, 1.0)))
        parts.append(sphere(material("red"), (side * 0.06, -0.2, 0.65), 0.05, scale=(1.2, 0.5, 0.8)))
    head = [
        sphere(bear, (0, -0.04, 0.86), 0.24),
        sphere(light, (0, -0.24, 0.8), 0.1, scale=(1.2, 0.8, 0.85)),
        sphere(material("nose", roughness=0.3), (0, -0.32, 0.84), 0.04, scale=(1.3, 1.0, 0.9)),
        *eyes(0.085, -0.22, 0.92, 0.033),
    ]
    for side in (-1, 1):
        head.append(sphere(bear, (side * 0.19, 0.0, 1.04), 0.08, scale=(1.0, 0.5, 1.0)))
        head.append(sphere(light, (side * 0.19, -0.035, 1.04), 0.045, scale=(1.0, 0.3, 1.0)))
    arms = []
    for side, name in ((-1, "ArmL"), (1, "ArmR")):
        arm = sphere(bear, (side * 0.29, -0.02, 0.42), 0.08, scale=(1.0, 1.0, 2.0))
        arm.rotation_euler = (0, -side * radians(20), 0)
        arms.append(group(name, [arm], (side * 0.24, -0.02, 0.56)))
    return [*parts, group("Head", head, (0, -0.02, 0.64)), *arms]


def build_pop():
    """The doll in her dotted pink dress: ArmR waves, the Head tilts."""
    skin = material("skin")
    parts = [
        cylinder(material("dress"), (0, 0, 0.5), 0.26, 0.42, radius_top=0.12),
        sphere(material("dress"), (0, 0, 0.72), 0.12, scale=(1.0, 0.85, 0.6)),
        cylinder(skin, (0, 0, 0.78), 0.04, 0.08),
    ]
    for side in (-1, 1):
        parts.append(sphere(material("shoe"), (side * 0.08, -0.04, 0.04), 0.06, scale=(1.0, 1.5, 0.7)))
        parts.append(cylinder(skin, (side * 0.08, 0, 0.2), 0.04, 0.3))
    for x, z in [(-0.1, 0.4), (0.08, 0.52), (0.13, 0.36), (-0.04, 0.62), (-0.15, 0.32), (0.0, 0.42)]:
        radius = 0.26 - (z - 0.29) * 0.333
        y = -(max(radius * radius - x * x, 0.0) ** 0.5) + 0.006
        parts.append(sphere(material("white"), (x, y, z), 0.024, scale=(1.0, 0.4, 1.0)))
    head = [
        sphere(skin, (0, 0, 0.95), 0.17),
        sphere(material("hair"), (0, 0.04, 1.03), 0.17, scale=(1.05, 0.95, 0.75)),
        *eyes(0.06, -0.155, 0.96, 0.022),
        box(material("shoe"), (0, -0.165, 0.89), (0.05, 0.01, 0.014), bevel=0.004),
    ]
    for side in (-1, 1):
        head.append(sphere(material("hair"), (side * 0.2, 0.03, 0.97), 0.07))
        head.append(cylinder(material("red"), (side * 0.25, 0.02, 1.05), 0.04, 0.07, radius_top=0.005,
                             rotation=(0, side * radians(60), 0)))
        head.append(sphere(material("pad"), (side * 0.1, -0.14, 0.91), 0.025, scale=(1.0, 0.4, 0.8)))
    arms = []
    for side, name in ((-1, "ArmL"), (1, "ArmR")):
        arm = cylinder(skin, (side * 0.17, 0, 0.58), 0.035, 0.26)
        arm.rotation_euler = (0, -side * radians(25), 0)
        hand = sphere(skin, (side * 0.23, 0, 0.45), 0.045)
        arms.append(group(name, [arm, hand], (side * 0.12, 0, 0.7)))
    return [*parts, group("Head", head, (0, 0, 0.8)), *arms]


def build_slapen():
    """A little bed with the teddy asleep in it: the Blanket breathes and the
    Zzz float up."""
    wood, post = material("light_wood"), material("tan_dark")
    parts = [
        box(wood, (0, 0, 0.25), (1.5, 0.8, 0.14), bevel=0.03),
        box(post, (-0.76, 0, 0.5), (0.1, 0.84, 0.9), bevel=0.04),
        box(post, (0.76, 0, 0.36), (0.1, 0.84, 0.62), bevel=0.04),
        box(material("white"), (0, 0, 0.38), (1.42, 0.74, 0.14), bevel=0.05),
        sphere(material("white"), (-0.5, 0, 0.5), 0.2, scale=(1.0, 1.5, 0.5)),
    ]
    for x in (-0.68, 0.68):
        for y in (-0.34, 0.34):
            parts.append(box(post, (x, y, 0.09), (0.08, 0.08, 0.18), bevel=0.02))
    head = [
        sphere(material("bear"), (-0.45, -0.05, 0.64), 0.15),
        sphere(material("bear_light"), (-0.45, -0.18, 0.6), 0.065, scale=(1.2, 0.8, 0.85)),
        sphere(material("nose"), (-0.45, -0.23, 0.62), 0.025),
    ]
    for side in (-1, 1):
        head.append(sphere(material("bear"), (-0.45 + side * 0.11, -0.03, 0.76), 0.055, scale=(1.0, 0.5, 1.0)))
        head.append(box(material("nose"), (-0.45 + side * 0.055, -0.175, 0.68), (0.05, 0.01, 0.012), bevel=0.003))
    blanket = [box(material("blanket"), (0.18, 0, 0.5), (1.0, 0.82, 0.16), bevel=0.07)]
    for x, z in [(-0.12, 0.47), (0.12, 0.53), (0.36, 0.47), (0.56, 0.53)]:
        blanket.append(sphere(material("white"), (x, -0.41, z), 0.028, scale=(1.0, 0.4, 1.0)))
    zzz = [text_mesh("Z", material("bird_dark"), (-0.25 + i * 0.16, -0.05, 0.86 + i * 0.15), 0.12 + i * 0.05)
           for i in range(3)]
    return [*parts, group("Head", head, (-0.45, 0, 0.55)), group("Blanket", blanket, (0.18, 0, 0.42)),
            group("Zzz", zzz, (-0.25, -0.05, 0.86))]


# --- body parts: close-ups, like the cards ------------------------------------

def build_neus():
    """Camiel's nose: a dark Bernese face, white muzzle, a shiny Nose that sniffs."""
    parts = [
        sphere(material("camiel"), (0, 0.15, 0.45), 0.45, scale=(1.0, 0.75, 1.0)),
        sphere(material("white"), (0, -0.12, 0.74), 0.09, scale=(0.7, 0.5, 1.6)),
        sphere(material("white"), (0, -0.2, 0.33), 0.3, scale=(1.0, 0.8, 0.75)),
        cylinder(material("nose"), (0, -0.44, 0.27), 0.012, 0.1, vertices=8),
    ]
    nose = [
        sphere(material("nose", roughness=0.25), (0, -0.44, 0.45), 0.14, scale=(1.25, 0.85, 0.9)),
        sphere(material("white", roughness=0.2), (-0.05, -0.55, 0.5), 0.03, scale=(1.4, 0.5, 0.8)),
    ]
    return [*parts, group("Nose", nose, (0, -0.44, 0.45))]


def build_neus_konijn():
    """A bunny's nose: pale face, pink twitching Nose, teeth and whiskers."""
    parts = [
        sphere(material("bunny"), (0, 0.15, 0.42), 0.42, scale=(1.0, 0.75, 1.0)),
        box(material("white"), (0, -0.33, 0.2), (0.1, 0.03, 0.1), bevel=0.015),
        *whiskers(0.3, -0.32, 0.36, 0.3),
    ]
    for side in (-1, 1):
        parts.append(sphere(material("white"), (side * 0.1, -0.22, 0.32), 0.13))
        parts.append(sphere(material("dress"), (side * 0.25, -0.18, 0.5), 0.05, scale=(1.0, 0.4, 1.0)))
    nose = [sphere(material("tongue", roughness=0.4), (0, -0.33, 0.45), 0.07, scale=(1.3, 0.8, 0.9))]
    return [*parts, group("Nose", nose, (0, -0.33, 0.45))]


def build_oor():
    """A puppy's head with two big floppy ears that flap (FlopL, FlopR)."""
    parts = [
        sphere(material("tan"), (0, 0, 0.42), 0.36),
        sphere(material("cream"), (0, -0.28, 0.34), 0.15, scale=(1.2, 0.8, 0.8)),
        sphere(material("nose", roughness=0.3), (0, -0.4, 0.38), 0.05, scale=(1.2, 0.9, 0.85)),
        *eyes(0.12, -0.3, 0.5, 0.04),
    ]
    ears = []
    for side, name in ((-1, "FlopL"), (1, "FlopR")):
        ear = sphere(material("ear_brown"), (side * 0.42, -0.06, 0.36), 0.2, scale=(0.5, 0.75, 1.45))
        ear.rotation_euler = (0, side * radians(18), 0)
        ears.append(group(name, [ear], (side * 0.3, -0.06, 0.62)))
    return [*parts, *ears]


def build_oor_konijn():
    """A bunny's head with two long ears that twitch (EarL, EarR)."""
    parts = [
        sphere(material("bunny"), (0, 0, 0.36), 0.32),
        sphere(material("white"), (0, -0.24, 0.3), 0.13, scale=(1.3, 0.7, 0.8)),
        sphere(material("tongue", roughness=0.4), (0, -0.33, 0.35), 0.035, scale=(1.3, 0.8, 0.8)),
        *eyes(0.11, -0.26, 0.44, 0.035),
    ]
    ears = []
    for side, name in ((-1, "EarL"), (1, "EarR")):
        outer = sphere(material("bunny"), (side * 0.13, -0.02, 0.92), 0.12, scale=(0.75, 0.4, 2.5))
        inner = sphere(material("dress"), (side * 0.13, -0.065, 0.9), 0.075, scale=(0.7, 0.3, 2.2))
        for ear in (outer, inner):
            ear.rotation_euler = (0, side * radians(-12), 0)
        ears.append(group(name, [outer, inner], (side * 0.12, -0.03, 0.6)))
    return [*parts, *ears]


def build_oog():
    """A big friendly Eye with lashes that blinks."""
    parts = [sphere(material("tan"), (0, 0.12, 0.5), 0.5, scale=(1.2, 0.35, 0.9))]
    eye = [
        sphere(material("white", roughness=0.3), (0, -0.02, 0.5), 0.4, scale=(1.25, 0.45, 0.8)),
        cylinder(material("ear_brown"), (0, -0.19, 0.5), 0.2, 0.03, rotation=(radians(90), 0, 0)),
        cylinder(material("iris"), (0, -0.205, 0.5), 0.13, 0.02, rotation=(radians(90), 0, 0)),
        cylinder(material("nose"), (0, -0.215, 0.5), 0.09, 0.02, rotation=(radians(90), 0, 0)),
        sphere(material("white", roughness=0.2), (0.07, -0.23, 0.57), 0.04, scale=(1.0, 0.4, 1.0)),
        sphere(material("white", roughness=0.2), (-0.05, -0.23, 0.45), 0.02, scale=(1.0, 0.4, 1.0)),
    ]
    for i in range(5):
        angle = radians(-50 + i * 25)
        lash = cylinder(material("nose"), (sin(angle) * 0.46, -0.12, 0.5 + cos(angle) * 0.36), 0.014, 0.14, vertices=6)
        lash.rotation_euler = (0, angle, 0)
        eye.append(lash)
    return [*parts, group("Eye", eye, (0, 0, 0.5))]


def build_poot():
    """A white paw with pink pads that waves."""
    leg = cylinder(material("tan"), (0, 0.02, 0.12), 0.15, 0.24)
    paw = [
        cylinder(material("white"), (0, 0.02, 0.34), 0.15, 0.24),
        sphere(material("white"), (0, 0, 0.6), 0.3, scale=(1.0, 0.5, 1.05)),
        sphere(material("pad"), (0, -0.15, 0.5), 0.12, scale=(1.2, 0.3, 0.9)),
    ]
    for x, z in [(-0.18, 0.69), (-0.06, 0.79), (0.06, 0.79), (0.18, 0.69)]:
        paw.append(sphere(material("pad"), (x, -0.14, z), 0.055, scale=(1.0, 0.3, 1.25)))
    return [leg, group("Paw", paw, (0, 0, 0.22))]


def build_poot_konijn():
    """A bunny's paw: long, pale and soft, with small pink pads."""
    leg = cylinder(material("bunny"), (0, 0.02, 0.12), 0.12, 0.24)
    paw = [
        cylinder(material("bunny"), (0, 0.02, 0.34), 0.12, 0.24),
        sphere(material("bunny"), (0, 0, 0.62), 0.22, scale=(1.0, 0.55, 1.4)),
        sphere(material("dress"), (0, -0.115, 0.52), 0.08, scale=(1.1, 0.3, 0.9)),
    ]
    for x, z in [(-0.11, 0.76), (0.0, 0.82), (0.11, 0.76)]:
        paw.append(sphere(material("dress"), (x, -0.11, z), 0.04, scale=(1.0, 0.3, 1.2)))
    return [leg, group("Paw", paw, (0, 0, 0.22))]


# --- weather around a carrier (nat/droog) -------------------------------------
# Not recentred: drawn around a carrier one metre tall standing at the origin.

def build_wolk():
    """A rain cloud above the carrier, four falling Drops and a puddle."""
    cloud = material("cloud", roughness=0.9)
    parts = [sphere(cloud, at, radius, segments=16, rings=10) for at, radius in
             [((-0.27, 0.05, 1.38), 0.19), ((0.0, 0.05, 1.48), 0.26), ((0.28, 0.05, 1.4), 0.19), ((0.08, 0.05, 1.32), 0.2)]]
    pool = cylinder(material("water", roughness=0.1), (0, 0, 0.012), 0.62, 0.024, vertices=40)
    pool.scale = (1.0, 0.62, 1.0)
    parts.append(pool)
    drops = []
    for i, (x, z) in enumerate([(-0.32, 1.12), (-0.1, 0.98), (0.14, 1.16), (0.34, 1.02)]):
        drop = sphere(material("water", roughness=0.15), (x, -0.2, z), 0.05, scale=(1.0, 1.0, 1.5))
        drops.append(group(f"Drop{i + 1}", [drop], (x, -0.2, z)))
    return [*parts, *drops]


def build_zon():
    """A warm sun beside the carrier's head, with turning Rays."""
    centre = (0.62, -0.1, 1.25)
    parts = [sphere(material("sun", roughness=0.5), centre, 0.15, scale=(1.0, 0.5, 1.0))]
    rays = []
    for i in range(8):
        angle = i * 2 * pi / 8
        ray = cylinder(material("sun", roughness=0.5),
                       (centre[0] + cos(angle) * 0.25, centre[1], centre[2] + sin(angle) * 0.25),
                       0.04, 0.1, radius_top=0.004, vertices=8)
        ray.rotation_euler = (0, pi / 2 - angle, 0)
        rays.append(ray)
    return [*parts, group("Rays", rays, centre)]


PROPS = {
    "bal": build_bal, "appel": build_appel, "banaan": build_banaan, "brood": build_brood,
    "water": build_water, "stoel": build_stoel, "tafel": build_tafel, "boom": build_boom,
    "bloem": build_bloem, "auto": build_auto, "gras": build_gras, "plas": build_plas,
    "deur": build_deur, "raam": build_raam,
    "hond": build_hond, "kat": build_kat, "vogel": build_vogel, "konijn": build_konijn,
    "beer": build_beer, "pop": build_pop, "slapen": build_slapen,
    "neus": build_neus, "neus_konijn": build_neus_konijn, "oor": build_oor, "oor_konijn": build_oor_konijn,
    "oog": build_oog, "poot": build_poot, "poot_konijn": build_poot_konijn,
    "wolk": build_wolk, "zon": build_zon,
}

# Weather is placed around a carrier by the world, so it keeps its own origin.
KEEP_ORIGIN = {"wolk", "zon"}

# Parts the world animates keep their own node (and pivot) instead of being
# joined into the body. The names are matched by prefix in world.gd.
MOVING = ("Leaf", "Head", "Tail", "Wing", "Ear", "Flop", "Arm", "Eye", "Nose", "Paw", "Blanket", "Zzz", "Drop", "Rays")


def clear_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    # Free the names too, or a second "Head" would be exported as "Head.001".
    for block in (bpy.data.objects, bpy.data.meshes, bpy.data.curves):
        for item in list(block):
            block.remove(item)


def export(word, parts, recentre=True):
    """Join the parts into one mesh named after the word, origin at the bottom
    centre. Moving parts (see MOVING) stay their own child nodes."""
    moving = [part for part in parts if part.name.startswith(MOVING)]
    body = [part for part in parts if part not in moving]
    bpy.ops.object.select_all(action="DESELECT")
    for part in body:
        part.select_set(True)
    bpy.context.view_layer.objects.active = body[0]
    bpy.ops.object.convert(target="MESH")  # applies every part's bevel before joining
    bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = word
    # Bake the location too: the vertices below are shifted in world space.
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    # Origin at the bottom centre so the prop stands on the floor.
    corners = [joined.matrix_world @ v.co for v in joined.data.vertices]
    for part in moving:
        corners += [part.matrix_world @ v.co for v in part.data.vertices]
    low = min(c.z for c in corners) if recentre else 0.0
    cx = (min(c.x for c in corners) + max(c.x for c in corners)) / 2 if recentre else 0.0
    cy = (min(c.y for c in corners) + max(c.y for c in corners)) / 2 if recentre else 0.0
    for vertex in joined.data.vertices:
        vertex.co.x -= cx
        vertex.co.y -= cy
        vertex.co.z -= low
    joined.location = (0, 0, 0)
    for part in moving:
        part.location.x -= cx
        part.location.y -= cy
        part.location.z -= low
        part.parent = joined
    bpy.ops.object.select_all(action="DESELECT")
    joined.select_set(True)
    for part in moving:
        part.select_set(True)
    OUT.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(OUT / f"{word}.glb"), export_format="GLB", use_selection=True,
        export_apply=True, export_yup=True, export_texcoords=False, export_normals=True,
        export_animations=False, export_cameras=False, export_lights=False,
    )


def main():
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(PROPS)
    for word in wanted:
        clear_scene()
        export(word, PROPS[word](), recentre=word not in KEEP_ORIGIN)
        print(f"Camiel prop: {word}.glb")


main()
