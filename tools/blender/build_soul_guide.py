"""Builds the Soul Guide protagonist (meshes, skeleton, weights, clips) and exports a .glb.

Run from the project root:
    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/build_soul_guide.py

Outputs (overwritten on every run):
    assets/models/soul_guide/soul_guide.blend   editable source
    assets/models/soul_guide/soul_guide.glb     game asset (+Y up, scale 1, origin at the feet)

Design reference: docs/soul_guide_rig_and_actions.md. Proportions come from the Phase 0
greybox scene, so every position below is written in Godot coordinates (x right, y up,
-z forward) and converted with g() into Blender coordinates (x right, y forward, z up).
"""

import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import soul_guide_clips  # noqa: E402  (clip data lives next to this script)

# PROJECT_ROOT: the Godot project folder (two levels above this script).
PROJECT_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_DIR = os.path.join(PROJECT_ROOT, "assets", "models", "soul_guide")
# FPS: clips are authored at 60 fps so one frame equals one default physics tick.
FPS = 60

# Preview colours for Blender only; Godot replaces these with materials/<name>.tres.
MATERIAL_COLORS = {
    "char_robe": (0.91, 0.867, 0.78),
    "char_wrap": (0.80, 0.74, 0.66),
    "char_face": (0.93, 0.88, 0.80),
    "char_ink": (0.20, 0.153, 0.137),
    "char_copper": (0.75, 0.52, 0.33),
    "char_cinnabar": (0.784, 0.369, 0.275),
    "char_lantern": (0.90, 0.67, 0.38),
    "char_wood": (0.42, 0.30, 0.22),
}


def g(x, y, z):
    """Converts a Godot-space point into Blender space.

    Args:
        x, y, z: Godot coordinates in metres (y up, -z is the model's front).

    Returns:
        Vector: the same point in Blender coordinates (z up, +y is the model's front).
    """
    return Vector((x, -z, y))


def g_rot(x_deg, y_deg, z_deg):
    """Converts a Godot rotation_degrees triple (YXZ order) into a Blender rotation matrix.

    Args:
        x_deg, y_deg, z_deg: Godot Euler angles in degrees, as stored in the greybox .tscn.

    Returns:
        Matrix: 3x3 rotation in Blender space. Godot X stays X, Godot Y becomes Blender Z,
        and Godot Z becomes Blender -Y.
    """
    rx = Matrix.Rotation(math.radians(x_deg), 3, "X")
    ry = Matrix.Rotation(math.radians(y_deg), 3, "Z")
    rz = Matrix.Rotation(math.radians(-z_deg), 3, "Y")
    return ry @ rx @ rz


def _noise(seed, i, j):
    """Deterministic pseudo-random value used to make shapes slightly hand-made.

    Args:
        seed: per-primitive integer so different parts get different patterns.
        i, j: ring and segment indices of the vertex.

    Returns:
        float in [-1, 1].
    """
    v = math.sin(seed * 12.9898 + i * 78.233 + j * 37.719) * 43758.5453
    return (v - math.floor(v)) * 2.0 - 1.0


# ---------------------------------------------------------------------------
# Mesh building
# ---------------------------------------------------------------------------


class Part:
    """One exported mesh object (Body, Hood, Lantern, ...), assembled from primitives.

    Attributes:
        name: object and Godot node name.
        bm: bmesh that collects the primitives.
        materials: material names in slot order.
        vertex_bones: list parallel to bm.verts; each entry is a list of
            (bone_name, bias) pairs the vertex may be weighted to.
    """

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.materials = []
        self.vertex_bones = []

    def material_index(self, material_name):
        """Returns the slot index for a material, adding the slot when it is new."""
        if material_name not in self.materials:
            self.materials.append(material_name)
        return self.materials.index(material_name)


def lathe(part, profile, segments, matrix, material, bones, seed=0, wobble=0.0, flat=(1.0, 1.0)):
    """Adds a surface of revolution to a part.

    The profile is revolved around the local +Z axis, then transformed by matrix.

    Args:
        part: Part that receives the geometry.
        profile: list of (radius, z) pairs from top to bottom, in metres. A radius of 0
            closes the shape at that end with a single pole vertex; a non-zero end is capped.
        segments: number of radial segments.
        matrix: 4x4 Matrix placing the local shape in Blender space.
        material: material name for every face.
        bones: list of (bone_name, bias) the vertices may follow (see assign_weights).
        seed: noise seed for the hand-made irregularity.
        wobble: relative radial noise amplitude (0.03 = +-3 %).
        flat: (x_scale, y_scale) applied to every ring before transforming, for flattened shapes.

    Side effects:
        appends vertices and faces to part.bm and part.vertex_bones.
    """
    bm = part.bm
    mat_index = part.material_index(material)
    # rings: list of vertex lists, one per profile entry (a single vertex for poles).
    rings = []
    for i, (radius, z) in enumerate(profile):
        if radius <= 1e-6:
            v = bm.verts.new(matrix @ Vector((0.0, 0.0, z)))
            part.vertex_bones.append(bones)
            rings.append([v])
            continue
        ring = []
        for j in range(segments):
            angle = 2.0 * math.pi * j / segments
            r = radius * (1.0 + wobble * _noise(seed, i, j))
            local = Vector((math.cos(angle) * r * flat[0], math.sin(angle) * r * flat[1], z))
            ring.append(bm.verts.new(matrix @ local))
            part.vertex_bones.append(bones)
        rings.append(ring)

    def face(verts):
        f = bm.faces.new(verts)
        f.material_index = mat_index
        f.smooth = True

    for a, b in zip(rings[:-1], rings[1:]):
        if len(a) == 1 and len(b) == 1:
            continue
        if len(a) == 1:
            for j in range(segments):
                face([a[0], b[(j + 1) % segments], b[j]])
        elif len(b) == 1:
            for j in range(segments):
                face([a[j], a[(j + 1) % segments], b[0]])
        else:
            for j in range(segments):
                face([a[j], a[(j + 1) % segments], b[(j + 1) % segments], b[j]])
    if len(rings[0]) > 1:
        face(list(reversed(rings[0])))
    if len(rings[-1]) > 1:
        face(rings[-1])


def sphere_profile(radius, height, rings):
    """Returns a lathe profile for an ellipsoid.

    Args:
        radius: horizontal radius (m).
        height: total height (m).
        rings: number of latitude steps (>= 2).

    Returns:
        list of (radius, z) from the top pole to the bottom pole.
    """
    out = []
    for i in range(rings + 1):
        t = math.pi * i / rings
        out.append((radius * math.sin(t), 0.5 * height * math.cos(t)))
    return out


def capsule_profile(radius, length, cap_rings=3, body_rings=2):
    """Returns a lathe profile for a capsule whose total length includes both caps.

    Args:
        radius: capsule radius (m).
        length: total length from tip to tip (m); at least 2 * radius.
        cap_rings: latitude steps per hemispherical cap.
        body_rings: extra rings along the straight part (edge loops for bending).

    Returns:
        list of (radius, z) from +length/2 to -length/2.
    """
    half = max(length * 0.5 - radius, 0.0)
    out = []
    for i in range(cap_rings + 1):
        t = 0.5 * math.pi * i / cap_rings
        out.append((radius * math.sin(t), half + radius * math.cos(t)))
    for i in range(1, body_rings + 1):
        z = half - 2.0 * half * i / (body_rings + 1)
        out.append((radius, z))
    for i in range(cap_rings + 1):
        t = 0.5 * math.pi + 0.5 * math.pi * i / cap_rings
        out.append((radius * math.sin(t), -half + radius * math.cos(t)))
    return out


def frame_between(p0, p1):
    """Builds a matrix whose local +Z runs from p1 to p0 and whose origin is their midpoint.

    Args:
        p0: Blender-space point at local +Z (profile top).
        p1: Blender-space point at local -Z (profile bottom).

    Returns:
        Matrix: 4x4 transform for lathe().
    """
    direction = (p0 - p1).normalized()
    rot = Vector((0.0, 0.0, 1.0)).rotation_difference(direction).to_matrix().to_4x4()
    return Matrix.Translation((p0 + p1) * 0.5) @ rot


def place(position, rotation=None, scale=(1.0, 1.0, 1.0)):
    """Builds a placement matrix from a Blender-space position, rotation and scale.

    Args:
        position: Vector in Blender space.
        rotation: optional 3x3 Matrix (e.g. from g_rot).
        scale: per-axis scale in Blender axes.

    Returns:
        Matrix: 4x4 transform T @ R @ S.
    """
    rot = rotation.to_4x4() if rotation is not None else Matrix.Identity(4)
    sc = Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
    return Matrix.Translation(position) @ rot @ sc


def torus(part, major, minor, segments, sides, matrix, material, bones):
    """Adds a torus lying in the local XY plane.

    Args:
        part: Part that receives the geometry.
        major: distance from the centre to the tube centre (m).
        minor: tube radius (m).
        segments: steps around the ring; sides: steps around the tube.
        matrix: 4x4 placement transform.
        material: material name.
        bones: allowed (bone_name, bias) pairs.

    Side effects:
        appends geometry to part.
    """
    bm = part.bm
    mat_index = part.material_index(material)
    grid = []
    for i in range(segments):
        a = 2.0 * math.pi * i / segments
        row = []
        for j in range(sides):
            b = 2.0 * math.pi * j / sides
            r = major + minor * math.cos(b)
            local = Vector((math.cos(a) * r, math.sin(a) * r, minor * math.sin(b)))
            row.append(bm.verts.new(matrix @ local))
            part.vertex_bones.append(bones)
        grid.append(row)
    for i in range(segments):
        for j in range(sides):
            f = bm.faces.new([grid[i][j], grid[(i + 1) % segments][j],
                              grid[(i + 1) % segments][(j + 1) % sides], grid[i][(j + 1) % sides]])
            f.material_index = mat_index
            f.smooth = True


# ---------------------------------------------------------------------------
# Skeleton
# ---------------------------------------------------------------------------

# BONES: (name, parent, head, tail) with head/tail in Godot coordinates (m).
# Joint heights: hip 0.40, knee 0.23, ankle 0.07, shoulders 0.67, neck 0.80, head 0.88.
BONES = [
    ("root", None, (0.0, 0.0, 0.0), (0.0, 0.12, 0.0)),
    ("pelvis", "root", (0.0, 0.40, 0.0), (0.0, 0.50, 0.0)),
    ("spine", "pelvis", (0.0, 0.50, 0.0), (0.0, 0.62, 0.0)),
    ("chest", "spine", (0.0, 0.62, 0.0), (0.0, 0.80, 0.0)),
    ("neck", "chest", (0.0, 0.80, 0.0), (0.0, 0.88, 0.0)),
    ("head", "neck", (0.0, 0.88, 0.0), (0.0, 1.18, 0.0)),
    ("hood_tail", "head", (0.08, 0.97, 0.24), (0.06, 0.76, 0.37)),
    ("hood_edge", "head", (0.0, 1.10, -0.18), (0.0, 1.02, -0.27)),
    ("wrap_flap", "chest", (-0.19, 0.70, 0.12), (-0.19, 0.38, 0.16)),
    ("upper_arm.R", "chest", (0.19, 0.67, 0.01), (0.26, 0.53, -0.05)),
    ("lower_arm.R", "upper_arm.R", (0.26, 0.53, -0.05), (0.30, 0.44, -0.13)),
    ("hand.R", "lower_arm.R", (0.30, 0.44, -0.13), (0.31, 0.40, -0.19)),
    ("lantern_pole", "hand.R", (0.30, 0.42, -0.15), (0.30, 0.88, -0.536)),
    ("lantern", "lantern_pole", (0.30, 0.88, -0.536), (0.30, 0.51, -0.536)),
    ("lantern_tassel", "lantern", (0.30, 0.51, -0.536), (0.30, 0.38, -0.536)),
    ("upper_arm.L", "chest", (-0.19, 0.67, 0.0), (-0.24, 0.52, 0.0)),
    ("lower_arm.L", "upper_arm.L", (-0.24, 0.52, 0.0), (-0.28, 0.39, 0.0)),
    ("hand.L", "lower_arm.L", (-0.28, 0.39, 0.0), (-0.29, 0.31, 0.0)),
    ("thread", "lower_arm.L", (-0.34, 0.41, -0.01), (-0.37, 0.27, 0.0)),
    ("thigh.L", "pelvis", (-0.08, 0.40, 0.0), (-0.09, 0.23, -0.01)),
    ("shin.L", "thigh.L", (-0.09, 0.23, -0.01), (-0.09, 0.07, 0.0)),
    ("foot.L", "shin.L", (-0.09, 0.07, 0.0), (-0.09, 0.03, -0.15)),
    ("thigh.R", "pelvis", (0.08, 0.40, 0.0), (0.09, 0.23, -0.01)),
    ("shin.R", "thigh.R", (0.09, 0.23, -0.01), (0.09, 0.07, 0.0)),
    ("foot.R", "shin.R", (0.09, 0.07, 0.0), (0.09, 0.03, -0.15)),
    ("hem_front", "pelvis", (0.0, 0.36, -0.12), (0.0, 0.07, -0.30)),
    ("hem_back", "pelvis", (0.0, 0.36, 0.12), (0.0, 0.07, 0.30)),
    ("hem_L", "pelvis", (-0.12, 0.36, 0.0), (-0.32, 0.07, 0.0)),
    ("hem_R", "pelvis", (0.12, 0.36, 0.0), (0.32, 0.07, 0.0)),
    ("pot_cord", "pelvis", (-0.16, 0.58, 0.15), (-0.20, 0.545, 0.20)),
    ("pot", "pot_cord", (-0.20, 0.545, 0.20), (-0.20, 0.32, 0.20)),
]


def build_armature():
    """Creates the armature object from BONES.

    Returns:
        bpy.types.Object: the armature, named "Armature", at the world origin.

    Side effects:
        adds the armature to the scene and leaves it in object mode.
    """
    data = bpy.data.armatures.new("SoulGuideSkeleton")
    arm = bpy.data.objects.new("Armature", data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for name, parent, head, tail in BONES:
        eb = data.edit_bones.new(name)
        eb.head = g(*head)
        eb.tail = g(*tail)
        eb.roll = 0.0
        eb.use_deform = True
        if parent is not None:
            eb.parent = data.edit_bones[parent]
            eb.use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in arm.pose.bones:
        pb.rotation_mode = "XYZ"
    return arm


def bone_segments(arm):
    """Returns the rest head/tail of every bone in armature space.

    Args:
        arm: armature object.

    Returns:
        dict name -> (head Vector, tail Vector).
    """
    return {b.name: (b.head_local.copy(), b.tail_local.copy()) for b in arm.data.bones}


def _segment_distance(p, a, b):
    """Distance from point p to the segment a-b (all Vectors, metres)."""
    ab = b - a
    t = 0.0 if ab.length_squared < 1e-12 else max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
    return (p - (a + ab * t)).length


def assign_weights(obj, part, segments):
    """Creates vertex groups and inverse-distance skin weights for one part.

    Each vertex uses the two closest bones from its own allowed list:
    w = bias / (distance + 0.02)^4, normalised. A single allowed bone gives a rigid bind.

    Args:
        obj: mesh object created from part.
        part: Part with vertex_bones parallel to the mesh vertices.
        segments: output of bone_segments().

    Side effects:
        adds vertex groups named after bones to obj.
    """
    groups = {}
    for v, allowed in zip(obj.data.vertices, part.vertex_bones):
        scored = []
        for bone, bias in allowed:
            head, tail = segments[bone]
            d = _segment_distance(v.co, head, tail)
            scored.append((bias / (d + 0.02) ** 4, bone))
        scored.sort(reverse=True)
        best = scored[:2]
        total = sum(w for w, _ in best)
        for w, bone in best:
            if w / total < 0.02:
                continue
            if bone not in groups:
                groups[bone] = obj.vertex_groups.new(name=bone)
            groups[bone].add([v.index], w / total, "REPLACE")


# ---------------------------------------------------------------------------
# Model parts (Godot greybox measurements, see docs/soul_guide_rig_and_actions.md §1)
# ---------------------------------------------------------------------------

# Allowed-bone lists shared by several primitives. Bias > 1 pulls weight toward a bone.
ROBE_BONES = [("pelvis", 1.0), ("spine", 1.0), ("chest", 0.5), ("thigh.L", 0.5), ("thigh.R", 0.5),
              ("hem_front", 1.0), ("hem_back", 1.0), ("hem_L", 1.0), ("hem_R", 1.0)]
HEM_BONES = [("hem_front", 1.0), ("hem_back", 1.0), ("hem_L", 1.0), ("hem_R", 1.0),
             ("shin.L", 0.3), ("shin.R", 0.3)]


def build_body():
    """Robe, hem fold, sash, legs and feet.

    Returns:
        Part: the "Body" mesh part.
    """
    part = Part("Body")
    robe_profile = [(0.165, 0.31), (0.19, 0.21), (0.212, 0.11), (0.24, 0.0), (0.275, -0.12),
                    (0.305, -0.22), (0.33, -0.31)]
    lathe(part, robe_profile, 24, place(g(0.0, 0.37, 0.0), g_rot(0, 0, 1.5)), "char_robe", ROBE_BONES,
          seed=1, wobble=0.03, flat=(1.05, 0.92))
    hem_profile = [(0.24, 0.09), (0.30, 0.0), (0.35, -0.09)]
    lathe(part, hem_profile, 24, place(g(0.01, 0.14, 0.01), g_rot(3, 0, -5)), "char_robe", HEM_BONES,
          seed=2, wobble=0.04, flat=(1.04, 0.94))
    sash_profile = [(0.22, 0.025), (0.23, -0.025)]
    lathe(part, sash_profile, 24, place(g(0.0, 0.53, 0.0), g_rot(0, 0, -6)), "char_ink",
          [("pelvis", 1.0), ("spine", 1.0)], seed=3, wobble=0.02, flat=(1.05, 0.92))
    for side, sx in (("L", -1.0), ("R", 1.0)):
        hip, knee, ankle = g(0.08 * sx, 0.40, 0.0), g(0.09 * sx, 0.23, -0.01), g(0.09 * sx, 0.07, 0.0)
        lathe(part, capsule_profile(0.055, (hip - knee).length + 0.11), 10, frame_between(hip, knee),
              "char_ink", [("thigh." + side, 1.0), ("shin." + side, 0.4), ("pelvis", 0.3)], seed=4)
        lathe(part, capsule_profile(0.048, (knee - ankle).length + 0.096), 10, frame_between(knee, ankle),
              "char_ink", [("shin." + side, 1.0), ("thigh." + side, 0.4)], seed=5)
        lathe(part, sphere_profile(0.07, 0.1, 6), 12, place(g(0.09 * sx, 0.04, -0.07), None, (1.0, 1.4, 0.7)),
              "char_ink", [("foot." + side, 1.0)], seed=6)
    return part


def build_head():
    """Face and eyes (rigid on the head bone).

    Returns:
        Part: the "Head" mesh part.
    """
    part = Part("Head")
    lathe(part, sphere_profile(0.18, 0.32, 10), 20, place(g(0.0, 0.91, -0.17), None, (1.0, 0.8, 1.0)),
          "char_face", [("head", 1.0)], seed=7, wobble=0.01)
    for sx in (-1.0, 1.0):
        lathe(part, capsule_profile(0.016, 0.055, 2, 1), 8, place(g(0.06 * sx, 0.92, -0.305)),
              "char_ink", [("head", 1.0)])
    return part


def build_hood():
    """Hood shell and its asymmetric tail.

    Returns:
        Part: the "Hood" mesh part.
    """
    part = Part("Hood")
    lathe(part, sphere_profile(0.26, 0.5, 12), 24, place(g(0.0, 0.96, 0.05), None, (1.0, 1.05, 1.0)),
          "char_wrap", [("head", 1.0), ("hood_edge", 0.15)], seed=8, wobble=0.025)
    base, tip = g(0.08, 0.97, 0.24), g(0.05, 0.73, 0.39)
    tail_profile = [(0.0, 0.0), (0.05, -0.08), (0.085, -0.17), (0.1, -0.27)]
    tail_matrix = frame_between(tip, base) @ Matrix.Translation((0.0, 0.0, (tip - base).length * 0.5))
    lathe(part, tail_profile, 12, tail_matrix, "char_wrap", [("hood_tail", 1.0), ("head", 0.4)],
          seed=9, wobble=0.04, flat=(1.0, 0.6))
    return part


def build_wrap():
    """Asymmetric shoulder wrap and its hanging flap.

    Returns:
        Part: the "Wrap" mesh part.
    """
    part = Part("Wrap")
    lathe(part, sphere_profile(0.27, 0.3, 10), 24, place(g(-0.015, 0.68, 0.0), g_rot(0, 0, 7), (1.1, 1.0, 0.75)),
          "char_wrap", [("chest", 1.0), ("upper_arm.L", 0.25), ("upper_arm.R", 0.25), ("spine", 0.3)],
          seed=10, wobble=0.03)
    flap_profile = [(0.07, 0.17), (0.08, 0.06), (0.075, -0.08), (0.055, -0.17)]
    lathe(part, flap_profile, 8, place(g(-0.19, 0.54, 0.15), g_rot(14, 10, 8)), "char_wrap",
          [("wrap_flap", 1.0), ("chest", 0.2)], seed=11, wobble=0.05, flat=(1.0, 0.27))
    return part


def build_arm(side):
    """Sleeve and hand for one side.

    Args:
        side: "L" or "R".

    Returns:
        Part: the "ArmL" or "ArmR" mesh part.
    """
    part = Part("Arm" + side)
    if side == "R":
        shoulder, elbow, wrist = g(0.19, 0.67, 0.01), g(0.26, 0.53, -0.05), g(0.30, 0.44, -0.13)
        hand = g(0.30, 0.42, -0.15)
    else:
        shoulder, elbow, wrist = g(-0.19, 0.67, 0.0), g(-0.24, 0.52, 0.0), g(-0.28, 0.39, 0.0)
        hand = g(-0.29, 0.35, 0.0)
    upper, lower, hand_bone = "upper_arm." + side, "lower_arm." + side, "hand." + side
    lathe(part, capsule_profile(0.066, (shoulder - elbow).length + 0.12), 12, frame_between(shoulder, elbow),
          "char_robe", [(upper, 1.0), (lower, 0.4), ("chest", 0.25)], seed=12, wobble=0.03)
    lathe(part, capsule_profile(0.058, (elbow - wrist).length + 0.1), 12, frame_between(elbow, wrist),
          "char_robe", [(lower, 1.0), (upper, 0.4), (hand_bone, 0.2)], seed=13, wobble=0.03)
    lathe(part, sphere_profile(0.05, 0.1, 6), 12, place(hand), "char_face", [(hand_bone, 1.0)], seed=14)
    return part


def build_lantern():
    """Lantern pole, cord, caps, paper body and tassel.

    Returns:
        Part: the "Lantern" mesh part.
    """
    part = Part("Lantern")
    grip, tip = g(0.30, 0.42, -0.15), g(0.30, 0.88, -0.536)
    pole_dir = (tip - grip).normalized()
    lathe(part, [(0.014, 0.0), (0.014, -0.001), (0.016, -0.64), (0.0, -0.645)], 6,
          frame_between(tip + pole_dir * 0.01, grip - pole_dir * 0.04) @ Matrix.Translation((0, 0, 0.32)),
          "char_wood", [("lantern_pole", 1.0)])
    top = Vector(tip)

    def at(dy, profile, material, bone, seg=12, wobble=0.0, seed=0):
        lathe(part, profile, seg, Matrix.Translation(top + Vector((0.0, 0.0, -dy))), material,
              [(bone, 1.0)], seed=seed, wobble=wobble)

    at(0.05, [(0.006, 0.05), (0.006, -0.05)], "char_ink", "lantern", seg=6)
    at(0.11, [(0.045, 0.015), (0.07, -0.015)], "char_wood", "lantern")
    at(0.24, [(0.07, 0.11), (0.095, 0.07), (0.106, 0.0), (0.095, -0.07), (0.07, -0.11)], "char_lantern",
       "lantern", seg=16, wobble=0.02, seed=15)
    at(0.37, [(0.07, 0.015), (0.05, -0.015)], "char_wood", "lantern")
    at(0.43, [(0.01, 0.05), (0.018, -0.05), (0.0, -0.055)], "char_ink", "lantern_tassel", seg=6)
    return part


def build_pot():
    """Copper pot (holding the unfinished soup), neck, lid and hip cord.

    Returns:
        Part: the "Pot" mesh part.
    """
    part = Part("Pot")
    centre = g(-0.20, 0.40, 0.20)
    body_profile = [(0.035, 0.085), (0.07, 0.07), (0.1, 0.02), (0.1, -0.03), (0.07, -0.075), (0.0, -0.085)]
    lathe(part, body_profile, 16, Matrix.Translation(centre), "char_copper", [("pot", 1.0)], seed=16, wobble=0.02)
    lathe(part, [(0.045, 0.03), (0.035, -0.03)], 12, Matrix.Translation(centre + Vector((0, 0, 0.1))),
          "char_copper", [("pot", 1.0)])
    lathe(part, sphere_profile(0.026, 0.04, 4), 10, Matrix.Translation(centre + Vector((0, 0, 0.14))),
          "char_copper", [("pot", 1.0)])
    cord_top, cord_bottom = g(-0.16, 0.58, 0.15), g(-0.20, 0.53, 0.20)
    lathe(part, capsule_profile(0.011, (cord_top - cord_bottom).length + 0.022, 2, 1), 6,
          frame_between(cord_top, cord_bottom), "char_ink", [("pot_cord", 1.0)])
    return part


def build_thread():
    """Cinnabar wrist ring, knot and loose thread end on the left wrist.

    Returns:
        Part: the "Thread" mesh part.
    """
    part = Part("Thread")
    ring = g(-0.285, 0.41, 0.0)
    torus(part, 0.0625, 0.0125, 16, 8, place(ring, g_rot(0, 0, -14)), "char_cinnabar", [("lower_arm.L", 1.0)])
    lathe(part, sphere_profile(0.032, 0.064, 5), 10, Matrix.Translation(ring + g(-0.065, 0.01, -0.01)),
          "char_cinnabar", [("lower_arm.L", 1.0)])
    end_top, end_bottom = ring + g(-0.055, 0.0, 0.0), ring + g(-0.105, -0.15, 0.0)
    lathe(part, capsule_profile(0.011, (end_top - end_bottom).length, 2, 2), 6, frame_between(end_top, end_bottom),
          "char_cinnabar", [("thread", 1.0), ("lower_arm.L", 0.2)])
    return part


def make_object(part, arm, segments):
    """Turns a Part into a skinned mesh object under the armature.

    Args:
        part: assembled Part.
        arm: armature object (parent and Armature modifier target).
        segments: bone rest segments for weighting.

    Returns:
        bpy.types.Object: the mesh object.

    Side effects:
        links the object to the scene and frees part.bm.
    """
    mesh = bpy.data.meshes.new(part.name)
    # Every primitive is a closed shell, so outward normals can be recomputed per shell.
    bmesh.ops.recalc_face_normals(part.bm, faces=part.bm.faces[:])
    part.bm.normal_update()
    part.bm.to_mesh(mesh)
    part.bm.free()
    for name in part.materials:
        mesh.materials.append(get_material(name))
    obj = bpy.data.objects.new(part.name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = arm
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    assign_weights(obj, part, segments)
    return obj


def get_material(name):
    """Returns (creating once) a preview material with the project material's name.

    Args:
        name: project material name, e.g. "char_robe".

    Returns:
        bpy.types.Material.
    """
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name)
        mat.diffuse_color = (*MATERIAL_COLORS[name], 1.0)
    return mat


# ---------------------------------------------------------------------------
# Clip authoring
# ---------------------------------------------------------------------------


def _arm_rotation(spec):
    """Converts an (x, y, z) degree triple in armature axes into a 3x3 rotation.

    Axes: X = character right, Y = character front, Z = up. Angles follow the right-hand
    rule, applied X first, then Y, then Z.
    """
    return Euler([math.radians(a) for a in spec], "XYZ").to_matrix()


def _split_spec(spec):
    """Returns (rotation_triple, location_triple) from a pose entry (tuple or dict)."""
    if isinstance(spec, dict):
        return spec.get("r", (0.0, 0.0, 0.0)), spec.get("l", (0.0, 0.0, 0.0))
    return spec, (0.0, 0.0, 0.0)


def pose_to_bones(arm, pose, previous):
    """Applies one pose dictionary to the armature's pose bones.

    Args:
        arm: armature object.
        pose: dict bone_name -> (x, y, z) or {"r": (...), "l": (...)}. Rotations are degrees in
            armature axes carried by the posed parent; locations are metres in armature axes.
            Special entries: "_pivot" = {"z": height, "offset": (x, y, z)} places the pelvis so the
            point pelvis_head + R*offset stays at (0, 0, height) (rolling around the tucked body);
            "_attach" = {bone: (target_bone, direction, aim_bone)} moves bone's head to target_bone's
            posed tail and turns it so aim_bone's rest direction points along direction (armature axes);
            "_aim" = {bone: direction} keeps bone's posed head and points it along direction
            (body axes: armature axes turned by the posed pelvis, e.g. the lantern pole in a strike).
        previous: dict bone_name -> Euler from the previous key, for Euler continuity.

    Side effects:
        sets rotation_euler/location on every pose bone and updates `previous`.
    """
    for pb in arm.pose.bones:
        rot, loc = _split_spec(pose.get(pb.name, (0.0, 0.0, 0.0)))
        rest = pb.bone.matrix_local.to_3x3()
        local = rest.inverted() @ _arm_rotation(rot) @ rest
        pb.rotation_euler = local.to_euler("XYZ", previous.get(pb.name, Euler((0, 0, 0), "XYZ")))
        pb.location = rest.inverted() @ Vector(loc)
        pb.scale = (1.0, 1.0, 1.0)
    pivot = pose.get("_pivot")
    if pivot is not None:
        pelvis = arm.pose.bones["pelvis"]
        rot, _ = _split_spec(pose.get("pelvis", (0.0, 0.0, 0.0)))
        # centre: tuck centre kept fixed in armature space; head: pelvis rest head.
        centre = Vector((0.0, pivot.get("y", 0.0), pivot["z"]))
        head = pelvis.bone.head_local
        offset = centre - _arm_rotation(rot) @ Vector(pivot["offset"]) - head
        pelvis.location = pelvis.bone.matrix_local.to_3x3().inverted() @ offset
    bpy.context.view_layer.update()
    for bone_name, (target, direction, aim_bone) in pose.get("_attach", {}).items():
        pb = arm.pose.bones[bone_name]
        rest = pb.bone.matrix_local.to_3x3()
        # rest_dir: rest direction of aim_bone (a child, e.g. the pot under its cord) to point along `direction`.
        rest_dir = arm.data.bones[aim_bone].matrix_local.to_3x3().col[1].normalized()
        aim = rest_dir.rotation_difference(Vector(direction).normalized()).to_matrix() @ rest
        pb.matrix = Matrix.Translation(arm.pose.bones[target].tail) @ aim.to_4x4()
        bpy.context.view_layer.update()
        pb.rotation_euler = pb.rotation_euler.to_matrix().to_euler(
            "XYZ", previous.get(bone_name, Euler((0, 0, 0), "XYZ")))
    # body: posed pelvis rotation relative to its rest, so "_aim" directions turn with the body.
    pelvis = arm.pose.bones["pelvis"]
    body = pelvis.matrix.to_3x3().normalized() @ pelvis.bone.matrix_local.to_3x3().inverted()
    for bone_name, direction in pose.get("_aim", {}).items():
        pb = arm.pose.bones[bone_name]
        rest = pb.bone.matrix_local.to_3x3()
        wanted = (body @ Vector(direction)).normalized()
        aim = rest.col[1].normalized().rotation_difference(wanted).to_matrix() @ rest
        pb.matrix = Matrix.Translation(pb.head.copy()) @ aim.to_4x4()
        bpy.context.view_layer.update()
        pb.rotation_euler = pb.rotation_euler.to_matrix().to_euler(
            "XYZ", previous.get(bone_name, Euler((0, 0, 0), "XYZ")))
    for pb in arm.pose.bones:
        previous[pb.name] = pb.rotation_euler.copy()


def author_clip(arm, name, clip):
    """Creates one action from a clip description and stores it on its own NLA track.

    Args:
        arm: armature object.
        name: clip name (snake_case; becomes the Godot animation name).
        clip: dict with "length" (frames at 60 fps), "loop" (bool) and "keys"
            (list of (frame, pose_dict)).

    Side effects:
        creates the action (fake user), keys every pose bone at every key frame,
        and leaves the armature with no active action.
    """
    action = bpy.data.actions.new(name)
    action.use_fake_user = True
    arm.animation_data_create()
    arm.animation_data.action = action
    previous = {}
    for frame, pose in sorted(clip["keys"], key=lambda k: k[0]):
        pose_to_bones(arm, pose, previous)
        for pb in arm.pose.bones:
            pb.keyframe_insert("rotation_euler", frame=frame, group=pb.name)
            pb.keyframe_insert("location", frame=frame, group=pb.name)
    action.use_frame_range = True
    action.frame_start = 0
    action.frame_end = clip["length"]
    action.use_cyclic = bool(clip.get("loop", False))
    track = arm.animation_data.nla_tracks.new()
    track.name = name
    track.strips.new(name, 0, action)
    track.mute = True
    arm.animation_data.action = None


def reset_pose(arm):
    """Returns every pose bone to the rest pose."""
    for pb in arm.pose.bones:
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.location = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)


# ---------------------------------------------------------------------------
# Entry point
# ---------------------------------------------------------------------------


def main():
    """Rebuilds the scene from scratch, then saves the .blend and exports the .glb.

    Side effects:
        clears the open Blender file and writes both outputs into OUT_DIR.
    """
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = FPS
    scene.render.fps_base = 1.0
    arm = build_armature()
    segments = bone_segments(arm)
    for builder in (build_body, build_head, build_hood, build_wrap, lambda: build_arm("L"),
                    lambda: build_arm("R"), build_lantern, build_pot, build_thread):
        make_object(builder(), arm, segments)
    for name, clip in soul_guide_clips.CLIPS.items():
        author_clip(arm, name, clip)
    reset_pose(arm)
    scene.frame_start = 0
    scene.frame_end = 96
    os.makedirs(OUT_DIR, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DIR, "soul_guide.blend"))
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(OUT_DIR, "soul_guide.glb"),
        export_format="GLB",
        export_yup=True,
        export_apply=False,
        export_materials="EXPORT",
        export_animations=True,
        export_animation_mode="ACTIONS",
        export_force_sampling=True,
        export_frame_step=1,
        export_optimize_animation_size=False,
        export_anim_slide_to_zero=False,
        export_reset_pose_bones=True,
        export_skins=True,
        export_def_bones=False,
    )
    counts = {o.name: len(o.data.vertices) for o in scene.objects if o.type == "MESH"}
    print("SOUL_GUIDE_BUILD parts=%s bones=%d clips=%d" % (counts, len(arm.data.bones), len(soul_guide_clips.CLIPS)))


if __name__ == "__main__":
    main()
