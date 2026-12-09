"""Build ten distinct, low-poly emotion ghosts and export their editable Blender source and GLB.

Run from the project root with:
    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/build_emotion_spirits.py

Models are authored around the origin at the feet, with the visual front facing Blender +Y;
Blender's glTF exporter converts them to Godot's +Y-up, -Z-forward convention.
"""

from __future__ import annotations

import math
import os
import random

import bpy
from mathutils import Vector

PROJECT_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUTPUT_DIR = os.path.join(PROJECT_ROOT, "assets", "models", "enemies")
BLEND_PATH = os.path.join(OUTPUT_DIR, "emotion_spirits.blend")
PREVIEW_PATH = os.path.join(OUTPUT_DIR, "emotion_spirits_preview.png")

PALETTE = {
    "ink": (0.20, 0.15, 0.13, 1.0),
    "paper": (0.91, 0.87, 0.78, 1.0),
    "cinnabar": (0.78, 0.37, 0.28, 1.0),
    "gold": (0.90, 0.67, 0.38, 1.0),
    "celadon": (0.51, 0.58, 0.54, 1.0),
    "violet": (0.51, 0.44, 0.48, 1.0),
    "smoke": (0.72, 0.66, 0.62, 1.0),
    "copper": (0.66, 0.43, 0.29, 1.0),
}

ENEMIES = [
    {"id": "sorrow", "body": "celadon", "trim": "violet", "prop": "paper", "shape": "tear", "height": 1.9},
    {"id": "envy", "body": "violet", "trim": "celadon", "prop": "gold", "shape": "split", "height": 2.0},
    {"id": "wrath", "body": "violet", "trim": "ink", "prop": "copper", "shape": "crack", "height": 2.05},
    {"id": "fear", "body": "smoke", "trim": "paper", "prop": "gold", "shape": "ears", "height": 1.85},
    {"id": "greed", "body": "gold", "trim": "copper", "prop": "paper", "shape": "coins", "height": 1.9},
    {"id": "shame", "body": "violet", "trim": "smoke", "prop": "paper", "shape": "veil", "height": 2.0},
    {"id": "pride", "body": "paper", "trim": "gold", "prop": "paper", "shape": "crown_fan", "height": 2.15},
    {"id": "loneliness", "body": "celadon", "trim": "gold", "prop": "copper", "shape": "tassel_lantern", "height": 1.95},
    {"id": "desire", "body": "paper", "trim": "cinnabar", "prop": "cinnabar", "shape": "ribbon", "height": 2.0},
    {"id": "numbness", "body": "smoke", "trim": "paper", "prop": "celadon", "shape": "sealed", "height": 1.95},
]


def get_material(name: str, color_key: str) -> bpy.types.Material:
    """Create a matte preview material shared by the generated ghost models.

    Args:
        name: stable material name written into the GLB.
        color_key: palette key used for the Blender material viewport color.

    Returns:
        The existing or newly created Blender material.
    """
    material = bpy.data.materials.get(name)
    if material is None:
        material = bpy.data.materials.new(name)
    material.diffuse_color = PALETTE[color_key]
    principled = material.node_tree.nodes.get("Principled BSDF")
    if principled is not None:
        principled.inputs["Base Color"].default_value = PALETTE[color_key]
        principled.inputs["Roughness"].default_value = 1.0
        principled.inputs["Metallic"].default_value = 0.0
    return material


def link_mesh(name: str, vertices: list[tuple[float, float, float]], faces: list[tuple[int, ...]], material: bpy.types.Material, collection: bpy.types.Collection) -> bpy.types.Object:
    """Create and link a polygon mesh with recalculated normals.

    Args:
        name: object name used in Blender and glTF.
        vertices: mesh points in Blender coordinates (metres, Z up).
        faces: polygon indices into vertices.
        material: matte preview material assigned to the mesh.
        collection: enemy collection receiving the object.

    Returns:
        The linked mesh object.
    """
    mesh = bpy.data.meshes.new(name + "Mesh")
    mesh.from_pydata(vertices, [], faces)
    mesh.materials.append(material)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    for polygon in mesh.polygons:
        polygon.use_smooth = False
    return obj


def make_robe(name: str, height: float, material: bpy.types.Material, collection: bpy.types.Collection, seed: int) -> bpy.types.Object:
    """Build a tapered floating robe with an uneven scalloped hem.

    Args:
        name: stable mesh object name.
        height: total robe height in metres.
        material: body paper material.
        collection: enemy collection receiving the robe.
        seed: deterministic shape variation seed.

    Returns:
        The robe mesh with broad low-poly folds and an irregular hem.
    """
    rng = random.Random(seed)
    sides = 16
    levels = [(0.06, 0.34), (0.20, 0.30), (0.48, 0.25), (0.78, 0.19), (0.92, 0.12)]
    vertices: list[tuple[float, float, float]] = []
    faces: list[tuple[int, ...]] = []
    for level_index, (height_ratio, radius) in enumerate(levels):
        z = height * height_ratio
        for side in range(sides):
            angle = 2.0 * math.pi * side / sides
            fold = 1.0 + (0.10 if side % 4 == 0 else -0.02)
            radial = radius * fold * (1.0 + rng.uniform(-0.025, 0.025))
            hem_wave = math.sin(angle * 3.0 + seed) * 0.035 if level_index == 0 else 0.0
            vertices.append((math.cos(angle) * radial, math.sin(angle) * radial, z + hem_wave))
    for level_index in range(len(levels) - 1):
        for side in range(sides):
            a = level_index * sides + side
            b = level_index * sides + (side + 1) % sides
            c = (level_index + 1) * sides + (side + 1) % sides
            d = (level_index + 1) * sides + side
            faces.append((a, b, c, d))
    faces.append(tuple((len(levels) - 1) * sides + side for side in range(sides)))
    return link_mesh(name, vertices, faces, material, collection)


def make_ico(name: str, location: tuple[float, float, float], scale: tuple[float, float, float], material: bpy.types.Material, collection: bpy.types.Collection, subdivisions: int = 1) -> bpy.types.Object:
    """Create a softly irregular low-poly ellipsoid from an ico sphere.

    Args:
        name: stable mesh object name.
        location: object centre in Blender coordinates (m).
        scale: ellipsoid radii on X, Y and Z axes (m).
        material: material assigned to the surface.
        collection: enemy collection receiving the object.
        subdivisions: ico subdivision count controlling surface density.

    Returns:
        The linked ellipsoid mesh object.
    """
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=subdivisions, radius=1.0, location=location)
    obj = bpy.context.object
    obj.name = name
    for old_collection in list(obj.users_collection):
        old_collection.objects.unlink(obj)
    collection.objects.link(obj)
    obj.scale = scale
    obj.data.materials.append(material)
    for polygon in obj.data.polygons:
        polygon.use_smooth = False
    return obj


def make_cone(name: str, location: tuple[float, float, float], radius: float, depth: float, material: bpy.types.Material, collection: bpy.types.Collection, vertices: int = 7, rotation: tuple[float, float, float] = (0.0, 0.0, 0.0)) -> bpy.types.Object:
    """Create an asymmetrical paper cone used for crests, ears and robe points.

    Args:
        name: stable object name.
        location: cone centre in Blender coordinates (m).
        radius: base radius in metres.
        depth: cone height in metres.
        material: preview material assigned to the cone.
        collection: enemy collection receiving the cone.
        vertices: radial segments retained for the low-poly look.
        rotation: Euler rotation in radians.

    Returns:
        The linked cone object.
    """
    bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=radius, radius2=0.0, depth=depth, location=location, rotation=rotation)
    obj = bpy.context.object
    obj.name = name
    for old_collection in list(obj.users_collection):
        old_collection.objects.unlink(obj)
    collection.objects.link(obj)
    obj.data.materials.append(material)
    return obj


def make_torus(name: str, location: tuple[float, float, float], major_radius: float, minor_radius: float, material: bpy.types.Material, collection: bpy.types.Collection, rotation: tuple[float, float, float] = (0.0, 0.0, 0.0)) -> bpy.types.Object:
    """Add a low-segment torus as a ribbon loop or coin ring.

    Args:
        name: stable object name.
        location: torus centre in Blender coordinates (m).
        major_radius: radius around the torus centre (m).
        minor_radius: tube radius (m).
        material: preview material.
        collection: enemy collection receiving the torus.
        rotation: Euler rotation in radians.

    Returns:
        The linked torus object.
    """
    bpy.ops.mesh.primitive_torus_add(major_segments=12, minor_segments=5, location=location, major_radius=major_radius, minor_radius=minor_radius, rotation=rotation)
    obj = bpy.context.object
    obj.name = name
    for old_collection in list(obj.users_collection):
        old_collection.objects.unlink(obj)
    collection.objects.link(obj)
    obj.data.materials.append(material)
    for polygon in obj.data.polygons:
        polygon.use_smooth = False
    return obj


def make_cylinder(name: str, location: tuple[float, float, float], radius: float, depth: float, material: bpy.types.Material, collection: bpy.types.Collection, vertices: int = 10, rotation: tuple[float, float, float] = (0.0, 0.0, 0.0)) -> bpy.types.Object:
    """Create a matte cylinder for a bell, coin, basin or lantern body.

    Args:
        name: stable object name.
        location: cylinder centre in Blender coordinates (m).
        radius: cylinder radius (m).
        depth: cylinder depth in metres.
        material: preview material.
        collection: enemy collection receiving the cylinder.
        vertices: radial segment count.
        rotation: Euler rotation in radians.

    Returns:
        The linked cylinder object.
    """
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=location, rotation=rotation)
    obj = bpy.context.object
    obj.name = name
    for old_collection in list(obj.users_collection):
        old_collection.objects.unlink(obj)
    collection.objects.link(obj)
    obj.data.materials.append(material)
    return obj


def make_curve(name: str, points: list[tuple[float, float, float]], bevel: float, material: bpy.types.Material, collection: bpy.types.Collection, cyclic: bool = False) -> bpy.types.Object:
    """Create a thick low-poly curve for tassels, cracks, thread or facial folds.

    Args:
        name: stable curve object name.
        points: control points in Blender coordinates (m).
        bevel: curve radius in metres.
        material: assigned matte material.
        collection: enemy collection receiving the curve.
        cyclic: whether the spline closes into a loop.

    Returns:
        The linked curve object.
    """
    curve = bpy.data.curves.new(name + "Curve", "CURVE")
    curve.dimensions = "3D"
    curve.resolution_u = 1
    curve.bevel_depth = bevel
    curve.bevel_resolution = 1
    spline = curve.splines.new("POLY")
    spline.points.add(len(points) - 1)
    for point, coordinate in zip(spline.points, points):
        point.co = (*coordinate, 1.0)
    spline.use_cyclic_u = cyclic
    obj = bpy.data.objects.new(name, curve)
    collection.objects.link(obj)
    curve.materials.append(material)
    return obj


def make_face(name: str, collection: bpy.types.Collection, ink: bpy.types.Material, fear: bool = False) -> None:
    """Add sparse, emotion-specific face marks to the ghost head.

    Args:
        name: enemy identifier used as a name prefix.
        collection: collection receiving face marks.
        ink: warm near-black material.
        fear: use two tiny, raised eye marks for the Fear silhouette.

    Side effects:
        Adds two small meshes and a single curved mouth or sealed-face stroke.

    Returns:
        None.
    """
    if fear:
        make_ico(name + "EyeL", (-0.09, 0.245, 1.48), (0.025, 0.018, 0.035), ink, collection)
        make_ico(name + "EyeR", (0.09, 0.245, 1.48), (0.025, 0.018, 0.035), ink, collection)
    make_curve(name + "FaceFold", [(-0.10, 0.254, 1.39), (0.0, 0.258, 1.37), (0.10, 0.254, 1.39)], 0.012, ink, collection)


def add_accessory(enemy_id: str, shape: str, collection: bpy.types.Collection, trim: bpy.types.Material, prop: bpy.types.Material, ink: bpy.types.Material) -> None:
    """Build the large headwear and carried object that distinguishes one emotion.

    Args:
        enemy_id: prefix used for stable Blender object names.
        shape: named accessory recipe from ENEMIES.
        collection: variant collection receiving the accessory objects.
        trim: emotion's main accent material.
        prop: secondary object material.
        ink: outline-dark matte material.

    Side effects:
        Adds a recognisable asymmetric hat or veil and one carried symbolic prop.

    Returns:
        None.
    """
    name = enemy_id.title()
    if shape == "tear":
        make_ico(name + "DroopHood", (-0.20, 0.0, 1.76), (0.20, 0.19, 0.24), trim, collection)
        make_ico(name + "TearDrop", (0.50, 0.0, 1.00), (0.10, 0.08, 0.15), prop, collection)
        make_curve(name + "TearTrail", [(0.50, -0.03, 0.91), (0.54, -0.04, 0.75), (0.48, -0.04, 0.63)], 0.022, trim, collection)
        make_cylinder(name + "TearBasin", (0.49, 0.0, 0.52), 0.14, 0.10, ink, collection, 9)
        make_cylinder(name + "BasinWater", (0.49, 0.0, 0.575), 0.12, 0.018, prop, collection, 9)
    elif shape == "split":
        make_cone(name + "CrestL", (-0.18, 0.0, 1.94), 0.16, 0.43, trim, collection, 5, (0.0, -0.16, 0.0))
        make_cone(name + "CrestR", (0.18, 0.0, 1.97), 0.15, 0.48, trim, collection, 5, (0.0, 0.14, 0.0))
        make_ico(name + "JadeEye", (0.50, 0.0, 1.14), (0.16, 0.07, 0.14), trim, collection, 2)
        make_ico(name + "EyeCore", (0.50, -0.064, 1.14), (0.055, 0.02, 0.055), prop, collection)
    elif shape == "crack":
        make_cone(name + "BrokenBrowL", (-0.18, 0.0, 1.94), 0.16, 0.38, trim, collection, 5, (0.0, -0.24, 0.0))
        make_cone(name + "BrokenBrowR", (0.18, 0.0, 1.91), 0.14, 0.32, trim, collection, 5, (0.0, 0.25, 0.0))
        make_cylinder(name + "CenserBody", (0.50, 0.0, 0.84), 0.15, 0.23, prop, collection, 8)
        make_ico(name + "CenserFoot", (0.50, 0.0, 0.70), (0.18, 0.17, 0.05), ink, collection)
        cinnabar_material = get_material("enemy_rare_cinnabar", "cinnabar")
        make_curve(name + "CenserCrack", [(0.47, -0.13, 0.96), (0.53, -0.13, 0.88), (0.47, -0.13, 0.82)], 0.015, cinnabar_material, collection)
    elif shape == "ears":
        make_cone(name + "PaperEarL", (-0.28, 0.0, 1.91), 0.14, 0.48, trim, collection, 4, (0.0, -0.45, 0.0))
        make_cone(name + "PaperEarR", (0.28, 0.0, 1.91), 0.14, 0.48, trim, collection, 4, (0.0, 0.45, 0.0))
        make_cylinder(name + "HollowBell", (0.50, 0.0, 0.88), 0.14, 0.22, prop, collection, 8)
        make_ico(name + "BellLip", (0.50, 0.0, 0.75), (0.18, 0.16, 0.035), ink, collection)
        make_curve(name + "BellHandle", [(0.50, 0.0, 1.00), (0.50, 0.0, 1.13), (0.50, 0.0, 1.20)], 0.025, ink, collection)
    elif shape == "coins":
        make_torus(name + "CoinCrown", (0.0, 0.0, 1.91), 0.19, 0.055, trim, collection)
        for index, point in enumerate([(-0.45, -0.01, 1.08), (0.50, 0.0, 1.13), (0.50, -0.02, 0.82)]):
            make_cylinder(name + "Coin" + str(index), point, 0.095, 0.045, prop, collection, 8, (math.pi / 2.0, 0.0, 0.0))
        make_curve(name + "CoinCord", [(-0.45, 0.0, 1.08), (-0.05, -0.05, 0.98), (0.50, 0.0, 1.13), (0.50, 0.0, 0.82)], 0.018, ink, collection)
    elif shape == "veil":
        make_ico(name + "FoldedVeil", (0.0, 0.08, 1.63), (0.35, 0.11, 0.38), trim, collection, 2)
        make_curve(name + "VeilEdgeL", [(-0.29, -0.04, 1.69), (-0.25, -0.05, 1.23), (-0.05, -0.06, 1.12)], 0.018, ink, collection)
        make_curve(name + "VeilEdgeR", [(0.29, -0.04, 1.69), (0.25, -0.05, 1.23), (0.05, -0.06, 1.12)], 0.018, ink, collection)
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.49, 0.0, 0.94), rotation=(0.0, 0.0, 0.3))
        mirror = bpy.context.object
        mirror.name = name + "PaperMirror"
        for old_collection in list(mirror.users_collection):
            old_collection.objects.unlink(mirror)
        collection.objects.link(mirror)
        mirror.scale = (0.23, 0.08, 0.31)
        mirror.data.materials.append(prop)
        make_curve(name + "MirrorCrack", [(0.40, -0.05, 1.14), (0.54, -0.06, 0.97), (0.46, -0.06, 0.78)], 0.012, trim, collection)
    elif shape == "crown_fan":
        make_cylinder(name + "CrownBase", (0.0, 0.0, 1.91), 0.24, 0.10, trim, collection, 8)
        make_cone(name + "CrownSpire", (0.0, 0.0, 2.06), 0.11, 0.28, prop, collection, 5)
        make_curve(name + "FanRibL", [(0.44, 0.0, 0.76), (0.44, 0.0, 1.14), (0.44, 0.0, 1.48)], 0.035, ink, collection)
        make_curve(name + "FanRibR", [(0.44, 0.0, 0.76), (0.65, 0.0, 1.08), (0.73, 0.0, 1.38)], 0.035, ink, collection)
        make_curve(name + "FanCloth", [(0.44, 0.0, 1.48), (0.58, 0.0, 1.43), (0.73, 0.0, 1.38), (0.68, 0.0, 1.08), (0.44, 0.0, 0.76)], 0.025, prop, collection)
    elif shape == "tassel_lantern":
        make_curve(name + "SingleTassel", [(0.14, 0.0, 1.88), (0.37, 0.0, 1.70), (0.26, 0.0, 1.52)], 0.028, trim, collection)
        make_ico(name + "TasselWeight", (0.26, 0.0, 1.49), (0.06, 0.06, 0.10), prop, collection)
        make_curve(name + "LanternHandle", [(0.49, 0.0, 1.12), (0.49, 0.0, 0.98), (0.49, 0.0, 0.89)], 0.022, ink, collection)
        make_ico(name + "EmptyLantern", (0.49, 0.0, 0.73), (0.16, 0.13, 0.23), prop, collection)
        make_curve(name + "TetherLine", [(0.58, 0.0, 0.77), (0.78, 0.0, 0.68), (0.87, 0.0, 0.59)], 0.014, trim, collection)
    elif shape == "ribbon":
        make_curve(name + "OpenRibbonCrown", [(-0.31, 0.0, 1.80), (-0.22, 0.0, 1.98), (0.0, 0.0, 2.02), (0.23, 0.0, 1.92), (0.34, 0.0, 1.79)], 0.045, trim, collection)
        make_curve(name + "CinnabarThread", [(0.50, -0.01, 1.22), (0.66, -0.01, 1.06), (0.46, -0.01, 0.94), (0.63, -0.01, 0.81), (0.49, -0.01, 0.67)], 0.025, prop, collection)
        make_torus(name + "ThreadKnot", (0.55, -0.02, 0.99), 0.085, 0.028, prop, collection, (math.pi / 2.0, 0.0, 0.0))
    elif shape == "sealed":
        make_ico(name + "SealedCap", (0.0, 0.03, 1.82), (0.31, 0.27, 0.14), trim, collection)
        make_curve(name + "SealBand", [(-0.24, -0.12, 1.75), (0.0, -0.20, 1.73), (0.24, -0.12, 1.75)], 0.022, ink, collection)
        make_ico(name + "PorcelainWeight", (0.51, 0.0, 0.86), (0.19, 0.16, 0.20), prop, collection, 2)
        make_curve(name + "WeightSeam", [(0.37, -0.11, 0.85), (0.51, -0.16, 0.93), (0.65, -0.11, 0.85)], 0.015, ink, collection)


def build_enemy(enemy: dict, index: int, root_collection: bpy.types.Collection) -> bpy.types.Object:
    """Build one named ghost variant as a separate collection under the library root.

    Args:
        enemy: palette and silhouette recipe from ENEMIES.
        index: stable per-enemy variation index.
        root_collection: parent collection for all ten variants.

    Returns:
        The empty root object used as this enemy's model origin and scene node name.

    Side effects:
        Creates the body, head, face, floating hem points and emotion-specific accessories.
    """
    name = enemy["id"].title()
    collection = bpy.data.collections.new(name)
    root_collection.children.link(collection)
    root = bpy.data.objects.new(name, None)
    collection.objects.link(root)
    root.empty_display_type = "CIRCLE"
    root.empty_display_size = 0.25
    body_material = get_material("enemy_" + enemy["body"], enemy["body"])
    trim_material = get_material("enemy_" + enemy["trim"], enemy["trim"])
    prop_material = get_material("enemy_" + enemy["prop"], enemy["prop"])
    ink_material = get_material("enemy_ink", "ink")
    robe = make_robe(name + "Robe", enemy["height"], body_material, collection, index + 1)
    head = make_ico(name + "Head", (0.0, 0.0, 1.58), (0.32, 0.29, 0.30), trim_material, collection, 2)
    face_material = get_material("enemy_ink", "ink")
    make_face(name, collection, face_material, enemy["id"] == "fear")
    hem_material = get_material("enemy_" + enemy["body"], enemy["body"])
    for side in range(3):
        x = (side - 1) * 0.18
        make_cone(name + "HemTongue" + str(side), (x, -0.02, 0.10 + 0.025 * (side % 2)), 0.11, 0.32, hem_material, collection, 5, (0.0, math.pi, 0.0))
    add_accessory(enemy["id"], enemy["shape"], collection, trim_material, prop_material, ink_material)
    for obj in collection.objects:
        if obj != root:
            obj.parent = root
    robe["emotion_id"] = enemy["id"]
    head["emotion_id"] = enemy["id"]
    return root


def add_preview_stage(scene: bpy.types.Scene) -> None:
    """Create a hidden render stage for generating an art-review lineup image.

    Args:
        scene: Blender scene receiving the preview camera, light and floor.

    Side effects:
        Adds a camera, area light and matte ground plane; these are excluded from GLB export.

    Returns:
        None.
    """
    stage_collection = bpy.data.collections.new("PreviewStage_NotExported")
    scene.collection.children.link(stage_collection)
    bpy.ops.mesh.primitive_plane_add(size=28.0, location=(0.0, 0.0, -0.06))
    ground = bpy.context.object
    ground.name = "PreviewGround"
    for old_collection in list(ground.users_collection):
        old_collection.objects.unlink(ground)
    stage_collection.objects.link(ground)
    ground.data.materials.append(get_material("preview_ground", "ink"))
    camera_location = Vector((0.0, -17.0, 8.5))
    bpy.ops.object.camera_add(location=camera_location)
    camera = bpy.context.object
    camera.name = "PreviewCamera"
    for old_collection in list(camera.users_collection):
        old_collection.objects.unlink(camera)
    stage_collection.objects.link(camera)
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 25.5
    camera.rotation_euler = (Vector((0.0, 0.0, 1.0)) - camera_location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = camera
    bpy.ops.object.light_add(type="AREA", location=(0.0, -4.0, 9.0))
    light = bpy.context.object
    light.name = "PreviewKey"
    for old_collection in list(light.users_collection):
        old_collection.objects.unlink(light)
    stage_collection.objects.link(light)
    light.data.energy = 1800.0
    light.data.size = 8.0


def main() -> None:
    """Create the editable Blender file, ten enemy GLBs, and a review render.

    Side effects:
        Resets Blender to an empty scene, saves a .blend source, exports one GLB per enemy,
        and renders the lineup preview. No project scripts or existing models are changed.

    Returns:
        None.
    """
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 900
    scene.render.resolution_percentage = 100
    bpy.context.preferences.filepaths.save_version = 0
    library = bpy.data.collections.new("EmotionSpirits")
    scene.collection.children.link(library)
    roots = [build_enemy(enemy, index, library) for index, enemy in enumerate(ENEMIES)]
    for index, root in enumerate(roots):
        root.location.x = (index - 4.5) * 2.55
    add_preview_stage(scene)
    os.makedirs(OUTPUT_DIR, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)
    for enemy, root in zip(ENEMIES, roots):
        lineup_x: float = root.location.x
        root.location = Vector((0.0, 0.0, 0.0))
        bpy.ops.object.select_all(action="DESELECT")
        export_objects = list(root.users_collection[0].objects)
        for obj in export_objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = root
        bpy.ops.export_scene.gltf(
            filepath=os.path.join(OUTPUT_DIR, enemy["id"] + ".glb"),
            export_format="GLB",
            export_yup=True,
            export_apply=True,
            export_materials="EXPORT",
            export_animations=False,
            use_selection=True,
            export_cameras=False,
            export_lights=False,
            export_extras=True,
        )
        root.location.x = lineup_x
    scene.render.filepath = PREVIEW_PATH
    bpy.ops.render.render(write_still=True)
    print("EMOTION_SPIRITS_BUILD roots=%s objects=%d" % ([root.name for root in roots], len(scene.objects)))


if __name__ == "__main__":
    main()
