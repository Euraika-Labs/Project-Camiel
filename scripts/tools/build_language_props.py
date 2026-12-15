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
    """A tin loaf: a light baked base under a domed golden crust with three cuts."""
    base = box(material("light_wood", roughness=0.85), (0, 0, 0.21), (0.86, 0.5, 0.42), bevel=0.07)
    dome = sphere(material("crust", roughness=0.8), (0, 0, 0.42), 0.5, scale=(0.98, 0.6, 0.42))
    cuts = []
    for x in (-0.24, 0.0, 0.24):
        cut = box(material("crumb"), (x, -0.1, 0.6), (0.06, 0.34, 0.04), bevel=0.012)
        cut.rotation_euler = (radians(-22), 0, radians(-30))
        cuts.append(cut)
    return [base, dome, *cuts]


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
    parts = [
        box(material("red", roughness=0.4), (0, 0, 0.3), (1.2, 0.62, 0.3), bevel=0.1),
        box(material("red", roughness=0.4), (-0.05, 0, 0.56), (0.68, 0.56, 0.3), bevel=0.1),
        box(material("sky", roughness=0.1), (-0.05, -0.285, 0.58), (0.52, 0.02, 0.2), bevel=0.04),
        box(material("sky", roughness=0.1), (0.3, 0, 0.58), (0.02, 0.46, 0.2), bevel=0.03),
        sphere(material("yellow", roughness=0.3), (0.6, -0.2, 0.33), 0.06),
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


PROPS = {
    "bal": build_bal, "appel": build_appel, "banaan": build_banaan, "brood": build_brood,
    "water": build_water, "stoel": build_stoel, "tafel": build_tafel, "boom": build_boom,
    "bloem": build_bloem, "auto": build_auto, "gras": build_gras, "plas": build_plas,
    "deur": build_deur, "raam": build_raam,
}


def clear_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    for block in (bpy.data.meshes, bpy.data.curves):
        for item in list(block):
            block.remove(item)


def export(word, parts):
    """Join the parts into one mesh named after the word, origin at the bottom
    centre. A part named "Leaf" (a moving door leaf) stays its own child node."""
    moving = [part for part in parts if part.name.startswith("Leaf")]
    body = [part for part in parts if part not in moving]
    bpy.ops.object.select_all(action="DESELECT")
    for part in body:
        part.select_set(True)
    bpy.context.view_layer.objects.active = body[0]
    bpy.ops.object.convert(target="MESH")  # applies every part's bevel before joining
    bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = word
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    # Origin at the bottom centre so the prop stands on the floor.
    corners = [joined.matrix_world @ v.co for v in joined.data.vertices]
    for part in moving:
        corners += [part.matrix_world @ v.co for v in part.data.vertices]
    low = min(c.z for c in corners)
    cx = (min(c.x for c in corners) + max(c.x for c in corners)) / 2
    cy = (min(c.y for c in corners) + max(c.y for c in corners)) / 2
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
        export(word, PROPS[word]())
        print(f"Camiel prop: {word}.glb")


main()
