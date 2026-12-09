"""Key poses for every Soul Guide clip (60 fps). Used by build_soul_guide.py.

Pose entries are degrees in armature axes (X = character right, Y = front, Z = up),
carried by the posed parent bone. Sign guide:
    spine / chest / neck / head (point up): x < 0 bends forward, z > 0 turns left.
    arms and legs (point down): x > 0 swings forward/up; right arm out = y < 0, left arm out = y > 0.
    lantern_pole (points forward-up): x < 0 lowers the tip, x > 0 raises it.
    feet (point forward): x > 0 lifts the toe.
Locations ("l") are metres in armature axes. Contact frames match the table in
docs/soul_guide_rig_and_actions.md §5 and SoulGuideClipLibrary.CLIPS in Godot.
"""

import math


def merge(*poses):
    """Combines pose dicts left to right; later entries for the same bone win.

    Returns:
        dict: a new pose.
    """
    out = {}
    for p in poses:
        out.update(p)
    return out


def crouch(drop, front=None, back=None):
    """Leg and pelvis pose that lowers the pelvis by `drop` metres with the feet kept planted.

    Args:
        drop: pelvis drop (m), 0..0.14. Legs bend with thigh a, shin -2a, foot a,
            where 0.33 m * (1 - cos a) = drop (thigh 0.17 m + shin 0.16 m).
        front / back: optional "L" or "R" to put one foot forward (extra 12 deg) and one back.

    Returns:
        dict: pose entries for pelvis location and both legs.
    """
    a = math.degrees(math.acos(max(-1.0, 1.0 - drop / 0.33)))
    pose = {"pelvis": {"l": (0.0, 0.0, -drop)}}
    for side in ("L", "R"):
        extra = 12.0 if side == front else (-12.0 if side == back else 0.0)
        pose["thigh." + side] = (a + extra, 0.0, 0.0)
        pose["shin." + side] = (-2.0 * a, 0.0, 0.0)
        pose["foot." + side] = (a - extra, 0.0, 0.0)
    return pose


def with_pelvis(pose, rotation, location=None):
    """Returns a copy of pose with a pelvis rotation (and optional location) set.

    Args:
        pose: base pose dict.
        rotation: (x, y, z) degrees.
        location: optional (x, y, z) metres; defaults to the base pose's pelvis location.
    """
    out = dict(pose)
    base = out.get("pelvis", {})
    loc = location if location is not None else (base.get("l", (0.0, 0.0, 0.0)) if isinstance(base, dict) else (0, 0, 0))
    out["pelvis"] = {"r": rotation, "l": loc}
    return out


REST = {}

# ----------------------------------------------------------------- locomotion
IDLE_A = {"pelvis": {"r": (0.0, 1.5, 0.0), "l": (-0.008, 0.0, 0.0)}, "spine": (0.0, -1.5, 0.0),
          "chest": (-2.0, 0.0, 0.0), "head": (-5.0, 0.0, 0.0), "upper_arm.L": (3.0, 0.0, 0.0)}
IDLE_B = {"pelvis": {"r": (0.0, 1.5, 0.0), "l": (-0.008, 0.0, 0.004)}, "spine": (0.0, -1.5, 0.0),
          "chest": (1.5, 0.0, 0.0), "head": (-3.0, 0.0, 0.0), "upper_arm.L": (5.0, 0.0, 0.0),
          "upper_arm.R": (3.0, 0.0, 0.0)}


def walk_contact(lead):
    """Walk key with the `lead` foot ("L"/"R") planted in front and the other pushing off."""
    trail = "L" if lead == "R" else "R"
    turn = 5.0 if lead == "R" else -5.0
    return {"pelvis": {"r": (0.0, 0.0, turn), "l": (0.0, 0.0, 0.0)},
            "spine": (-4.0, 0.0, 0.0), "chest": (-4.0, 0.0, -turn * 1.2), "head": (6.0, 0.0, 0.0),
            "thigh." + lead: (28.0, 0.0, 0.0), "shin." + lead: (-8.0, 0.0, 0.0), "foot." + lead: (-15.0, 0.0, 0.0),
            "thigh." + trail: (-22.0, 0.0, 0.0), "shin." + trail: (-25.0, 0.0, 0.0), "foot." + trail: (27.0, 0.0, 0.0),
            "upper_arm.L": (14.0 if lead == "R" else -10.0, 0.0, 0.0),
            "upper_arm.R": (-4.0 if lead == "R" else 4.0, 0.0, 0.0),
            "hem_front": (6.0, 0.0, 0.0), "hem_back": (-4.0, 0.0, 0.0)}


def walk_passing(swing):
    """Walk key at mid-stride: body at its highest, the `swing` leg passing forward."""
    stance = "L" if swing == "R" else "R"
    return {"pelvis": {"l": (0.0, 0.0, 0.03)}, "spine": (-4.0, 0.0, 0.0), "chest": (-4.0, 0.0, 0.0),
            "head": (6.0, 0.0, 0.0),
            "thigh." + swing: (12.0, 0.0, 0.0), "shin." + swing: (-42.0, 0.0, 0.0), "foot." + swing: (14.0, 0.0, 0.0),
            "thigh." + stance: (-4.0, 0.0, 0.0), "shin." + stance: (0.0, 0.0, 0.0), "foot." + stance: (4.0, 0.0, 0.0),
            "hem_front": (3.0, 0.0, 0.0)}


JUMP_RISE = {"pelvis": {"l": (0.0, 0.0, 0.0)}, "spine": (-4.0, 0.0, 0.0), "chest": (-4.0, 0.0, 0.0),
             "thigh.L": (55.0, 0.0, 0.0), "shin.L": (-85.0, 0.0, 0.0), "foot.L": (20.0, 0.0, 0.0),
             "thigh.R": (40.0, 0.0, 0.0), "shin.R": (-75.0, 0.0, 0.0), "foot.R": (25.0, 0.0, 0.0),
             "upper_arm.L": (20.0, 25.0, 0.0), "lower_arm.L": (20.0, 0.0, 0.0),
             "upper_arm.R": (25.0, 0.0, 0.0), "hem_front": (14.0, 0.0, 0.0), "hem_back": (-8.0, 0.0, 0.0),
             "hood_tail": (10.0, 0.0, 0.0)}
JUMP_RISE_B = merge(JUMP_RISE, {"upper_arm.L": (24.0, 28.0, 0.0), "upper_arm.R": (28.0, 0.0, 0.0)})
JUMP_FALL = {"spine": (2.0, 0.0, 0.0), "chest": (3.0, 0.0, 0.0), "head": (-8.0, 0.0, 0.0),
             "thigh.L": (18.0, 0.0, 0.0), "shin.L": (-25.0, 0.0, 0.0), "foot.L": (-10.0, 0.0, 0.0),
             "thigh.R": (6.0, 0.0, 0.0), "shin.R": (-14.0, 0.0, 0.0), "foot.R": (-12.0, 0.0, 0.0),
             "upper_arm.L": (10.0, 32.0, 0.0), "upper_arm.R": (10.0, -14.0, 0.0),
             "hem_front": (-6.0, 0.0, 0.0), "hem_back": (8.0, 0.0, 0.0), "hem_L": (0.0, 6.0, 0.0),
             "hem_R": (0.0, -6.0, 0.0)}
JUMP_FALL_B = merge(JUMP_FALL, {"upper_arm.L": (12.0, 35.0, 0.0), "hem_L": (0.0, 9.0, 0.0), "hem_R": (0.0, -9.0, 0.0)})

LAND_IMPACT = merge(crouch(0.09), {"spine": (-10.0, 0.0, 0.0), "chest": (-6.0, 0.0, 0.0), "head": (6.0, 0.0, 0.0),
                                   "upper_arm.L": (8.0, 20.0, 0.0), "upper_arm.R": (12.0, -8.0, 0.0)})
LAND_SETTLE = merge(crouch(0.03), {"spine": (-4.0, 0.0, 0.0), "chest": (-3.0, 0.0, 0.0)})

# ----------------------------------------------------------------- roll and blink
TUCK = {"_aim": {"lantern_pole": (1.0, 0.1, 0.0)}, "spine": (-30.0, 0.0, 0.0), "chest": (-28.0, 0.0, 0.0), "neck": (-18.0, 0.0, 0.0), "head": (-15.0, 0.0, 0.0),
        "thigh.L": (110.0, 0.0, 0.0), "shin.L": (-130.0, 0.0, 0.0), "foot.L": (20.0, 0.0, 0.0),
        "thigh.R": (105.0, 0.0, 0.0), "shin.R": (-125.0, 0.0, 0.0), "foot.R": (20.0, 0.0, 0.0),
        "upper_arm.L": (50.0, 0.0, -10.0), "lower_arm.L": (80.0, 0.0, 0.0),
        "upper_arm.R": (40.0, 0.0, 10.0), "lower_arm.R": (40.0, 0.0, 0.0), "lantern_pole": (-15.0, 0.0, 0.0),
        "hem_front": (-30.0, 0.0, 0.0), "hem_back": (30.0, 0.0, 0.0), "hem_L": (0.0, -25.0, 0.0),
        "hem_R": (0.0, 25.0, 0.0), "hood_tail": (25.0, 0.0, 0.0)}
# ROLL_PIVOT: tucked-body centre kept at 0.44 m while the pelvis turns (offset from the pelvis head, m).
ROLL_PIVOT = {"z": 0.44, "offset": (0.0, 0.08, 0.12)}
ROLL_ENTRY = merge(crouch(0.07), {"spine": (-18.0, 0.0, 0.0), "chest": (-16.0, 0.0, 0.0), "head": (-8.0, 0.0, 0.0),
                                  "upper_arm.L": (35.0, 0.0, -8.0), "lower_arm.L": (50.0, 0.0, 0.0),
                                  "upper_arm.R": (25.0, 0.0, 6.0), "lower_arm.R": (25.0, 0.0, 0.0)})
ROLL_EXIT = merge(crouch(0.06), {"spine": (-14.0, 0.0, 0.0), "chest": (-10.0, 0.0, 0.0), "head": (4.0, 0.0, 0.0),
                                 "upper_arm.L": (20.0, 15.0, 0.0), "upper_arm.R": (15.0, -6.0, 0.0)})
ROLL_EXIT["pelvis"] = {"r": (-360.0, 0.0, 0.0), "l": (0.0, 0.0, -0.06)}


def roll_key(angle, untuck=0.0):
    """Tucked roll key at pelvis pitch `angle` (deg, negative = forward); untuck 0..1 opens the legs."""
    pose = merge(TUCK, {"_pivot": ROLL_PIVOT})
    if untuck > 0.0:
        for side in ("L", "R"):
            pose["thigh." + side] = (110.0 - 55.0 * untuck, 0.0, 0.0)
            pose["shin." + side] = (-130.0 + 30.0 * untuck, 0.0, 0.0)
    pose["pelvis"] = {"r": (angle, 0.0, 0.0)}
    return pose


BLINK_FOLD = merge(crouch(0.06), {"spine": (-14.0, 0.0, 0.0), "chest": (-18.0, 0.0, 0.0), "head": (-16.0, 0.0, 0.0),
                                  "upper_arm.L": (40.0, 0.0, -30.0), "lower_arm.L": (95.0, 0.0, 0.0),
                                  "upper_arm.R": (20.0, 0.0, 20.0), "lower_arm.R": (55.0, 0.0, 0.0),
                                  "lantern_pole": (25.0, 0.0, 0.0), "hood_tail": (-10.0, 0.0, 0.0)})
BLINK_OPEN = {"pelvis": {"l": (0.0, 0.0, 0.01)}, "chest": (5.0, 0.0, 0.0), "head": (3.0, 0.0, 0.0),
              "upper_arm.L": (10.0, 18.0, 0.0), "upper_arm.R": (10.0, -10.0, 0.0), "hood_tail": (15.0, 0.0, 0.0)}

# ----------------------------------------------------------------- upper-body strikes and casts
FLICK_LOAD = {"chest": (0.0, 0.0, 15.0), "upper_arm.L": (50.0, 10.0, 0.0), "lower_arm.L": (45.0, 0.0, 0.0),
              "thread": (-20.0, 0.0, 0.0), "upper_arm.R": (-3.0, 0.0, 0.0)}
FLICK_HIT = {"chest": (-3.0, 0.0, -20.0), "head": (-3.0, 0.0, 8.0), "upper_arm.L": (78.0, 4.0, -8.0),
             "lower_arm.L": (5.0, 0.0, 0.0), "hand.L": (-25.0, 0.0, 0.0), "thread": (55.0, 0.0, 0.0),
             "upper_arm.R": (-6.0, 0.0, 0.0)}
FLICK_HOLD = merge(FLICK_HIT, {"upper_arm.L": (72.0, 4.0, -6.0), "hand.L": (-10.0, 0.0, 0.0), "thread": (20.0, 0.0, 0.0)})

STRIKE_HIGH = {"_aim": {"lantern_pole": (0.3, -0.2, 1.0)}, "spine": (2.0, 0.0, 0.0), "chest": (4.0, 0.0, 22.0), "upper_arm.R": (125.0, -20.0, 0.0),
               "lower_arm.R": (25.0, 0.0, 0.0), "lantern_pole": (30.0, 0.0, 0.0), "upper_arm.L": (20.0, 20.0, 0.0)}
STRIKE_HIT = {"_aim": {"lantern_pole": (-0.25, 1.0, 0.0)}, "spine": (-10.0, 0.0, 0.0), "chest": (-6.0, 0.0, -22.0), "head": (0.0, 0.0, 10.0),
              "upper_arm.R": (58.0, 0.0, 22.0), "lower_arm.R": (0.0, 0.0, 0.0), "lantern_pole": (-45.0, 0.0, 0.0),
              "upper_arm.L": (-15.0, 15.0, 0.0)}
STRIKE_FOLLOW = merge(STRIKE_HIT, {"_aim": {"lantern_pole": (-0.45, 1.0, -0.05)}, "chest": (-6.0, 0.0, -27.0), "upper_arm.R": (45.0, 0.0, 32.0),
                                   "lantern_pole": (-55.0, 0.0, 0.0)})

SWEEP_COIL = {"_aim": {"lantern_pole": (0.9, 0.4, 0.0)}, "spine": (-12.0, 0.0, -10.0), "chest": (-6.0, 0.0, -35.0), "head": (6.0, 0.0, 25.0),
              "upper_arm.R": (40.0, -45.0, 0.0), "lower_arm.R": (10.0, 0.0, 0.0), "lantern_pole": (-55.0, 0.0, 0.0),
              "upper_arm.L": (30.0, 0.0, -25.0)}
SWEEP_HIT = {"_aim": {"lantern_pole": (0.0, 1.0, 0.0)}, "spine": (-14.0, 0.0, 5.0), "chest": (-8.0, 0.0, 15.0), "head": (6.0, 0.0, -8.0),
             "upper_arm.R": (60.0, -5.0, 0.0), "lower_arm.R": (0.0, 0.0, 0.0), "lantern_pole": (-62.0, 0.0, 0.0),
             "upper_arm.L": (10.0, 25.0, 0.0)}
SWEEP_FOLLOW = merge(SWEEP_HIT, {"_aim": {"lantern_pole": (-0.8, 0.6, 0.0)}, "chest": (-8.0, 0.0, 40.0), "upper_arm.R": (52.0, 0.0, 38.0)})

CAST_BOLT_DRAW = {"_aim": {"lantern_pole": (0.1, 0.4, 1.0)}, "chest": (2.0, 0.0, 8.0), "upper_arm.R": (55.0, 0.0, 0.0), "lower_arm.R": (45.0, 0.0, 0.0),
                  "lantern_pole": (20.0, 0.0, 0.0), "upper_arm.L": (50.0, 0.0, -25.0), "lower_arm.L": (60.0, 0.0, 0.0)}
CAST_BOLT_RELEASE = {"_aim": {"lantern_pole": (0.0, 1.0, 0.15)}, "spine": (-5.0, 0.0, 0.0), "chest": (-4.0, 0.0, -10.0), "upper_arm.R": (80.0, 0.0, 0.0),
                     "lower_arm.R": (0.0, 0.0, 0.0), "lantern_pole": (-35.0, 0.0, 0.0),
                     "upper_arm.L": (65.0, 0.0, -18.0), "lower_arm.L": (30.0, 0.0, 0.0), "hand.L": (-25.0, 0.0, 0.0),
                     "thread": (25.0, 0.0, 0.0)}

CAST_WARD_RAISE = {"_aim": {"lantern_pole": (0.05, 0.1, 1.0)}, "chest": (5.0, 0.0, 0.0), "head": (10.0, 0.0, 0.0), "upper_arm.R": (145.0, -10.0, 0.0),
                   "lower_arm.R": (10.0, 0.0, 0.0), "lantern_pole": (40.0, 0.0, 0.0),
                   "upper_arm.L": (-12.0, 22.0, 0.0), "lower_arm.L": (45.0, 0.0, 0.0), "hand.L": (-30.0, 0.0, 0.0),
                   "pot_cord": (0.0, 0.0, 0.0), "pot": (12.0, 0.0, 0.0)}
CAST_WARD_HOLD = merge(CAST_WARD_RAISE, {"upper_arm.R": (148.0, -10.0, 0.0), "head": (12.0, 0.0, 0.0),
                                         "pot": (16.0, 0.0, 0.0)})

# ----------------------------------------------------------------- full-body attacks
WHIRL_COIL = merge(crouch(0.06), {"_aim": {"lantern_pole": (0.6, -0.8, 0.05)}, "spine": (-8.0, 0.0, -15.0), "chest": (-4.0, 0.0, -40.0), "head": (0.0, 0.0, 30.0),
                                  "upper_arm.R": (60.0, -60.0, 0.0), "lower_arm.R": (5.0, 0.0, 0.0),
                                  "lantern_pole": (-40.0, 0.0, 0.0), "upper_arm.L": (45.0, 0.0, -35.0),
                                  "lower_arm.L": (60.0, 0.0, 0.0), "wrap_flap": (10.0, 0.0, 0.0)})
WHIRL_SPIN = merge(crouch(0.07), {"_aim": {"lantern_pole": (1.0, 0.2, 0.05)}, "spine": (-8.0, 0.0, 0.0), "chest": (-4.0, 0.0, 0.0), "head": (0.0, 0.0, -10.0),
                                  "upper_arm.R": (70.0, -75.0, 0.0), "lower_arm.R": (0.0, 0.0, 0.0),
                                  "lantern_pole": (-35.0, 0.0, 0.0), "upper_arm.L": (20.0, 35.0, 0.0),
                                  "hem_L": (0.0, 14.0, 0.0), "hem_R": (0.0, -14.0, 0.0), "hem_back": (-12.0, 0.0, 0.0),
                                  "hood_tail": (-25.0, 0.0, 0.0), "wrap_flap": (-20.0, 0.0, 0.0)})


def whirl(yaw, pose=WHIRL_SPIN):
    """Whirl key: `pose` with the whole body turned `yaw` degrees to the left."""
    return with_pelvis(pose, (0.0, 0.0, yaw))


POT_REACH = merge(crouch(0.03), {"chest": (-6.0, 0.0, 12.0), "upper_arm.L": (-25.0, 15.0, 0.0),
                                 "lower_arm.L": (20.0, 0.0, 0.0)})
POT_GRAB = merge(POT_REACH, {"_attach": {"pot_cord": ("hand.L", (0.0, -0.3, -1.0), "pot")}})
POT_OVERHEAD = {"_aim": {"lantern_pole": (0.3, -0.3, 1.0)}, "spine": (6.0, 0.0, 0.0), "chest": (12.0, 0.0, 0.0), "head": (8.0, 0.0, 0.0),
                "upper_arm.L": (165.0, 10.0, 0.0), "lower_arm.L": (10.0, 0.0, 0.0),
                "upper_arm.R": (110.0, -15.0, 0.0), "lantern_pole": (20.0, 0.0, 0.0),
                "_attach": {"pot_cord": ("hand.L", (0.0, -0.6, 1.0), "pot")}}
POT_HIT = merge(crouch(0.09, front="L"), {"_aim": {"lantern_pole": (0.5, 0.8, 0.3)}, "spine": (-18.0, 0.0, 0.0), "chest": (-25.0, 0.0, 0.0), "head": (10.0, 0.0, 0.0),
                                          "upper_arm.L": (55.0, 0.0, -10.0), "upper_arm.R": (40.0, -20.0, 0.0),
                                          "lantern_pole": (-20.0, 0.0, 0.0), "hem_front": (12.0, 0.0, 0.0),
                                          "_attach": {"pot_cord": ("hand.L", (0.0, 0.8, -0.6), "pot")}})
POT_HOLD = merge(POT_HIT, crouch(0.1, front="L"))
POT_RECOVER = merge(crouch(0.04), {"spine": (-6.0, 0.0, 0.0), "chest": (-6.0, 0.0, 0.0),
                                   "upper_arm.L": (20.0, 5.0, 0.0),
                                   "_attach": {"pot_cord": ("hand.L", (0.0, 0.0, -1.0), "pot")}})

LUNGE_SET = {"_aim": {"lantern_pole": (0.0, 1.0, 0.05)}, "pelvis": {"l": (0.0, 0.0, -0.05)}, "spine": (-18.0, 0.0, 0.0), "chest": (-12.0, 0.0, 0.0),
             "head": (12.0, 0.0, 0.0), "thigh.R": (38.0, 0.0, 0.0), "shin.R": (-40.0, 0.0, 0.0), "foot.R": (2.0, 0.0, 0.0),
             "thigh.L": (-30.0, 0.0, 0.0), "shin.L": (-15.0, 0.0, 0.0), "foot.L": (45.0, 0.0, 0.0),
             "upper_arm.R": (70.0, 0.0, 10.0), "lower_arm.R": (20.0, 0.0, 0.0), "lantern_pole": (-30.0, 0.0, 0.0),
             "upper_arm.L": (-30.0, 15.0, 0.0), "hood_tail": (-30.0, 0.0, 0.0), "hem_back": (-15.0, 0.0, 0.0),
             "wrap_flap": (-25.0, 0.0, 0.0)}
LUNGE_HIT = {"_aim": {"lantern_pole": (0.0, 1.0, 0.0)}, "pelvis": {"l": (0.0, 0.0, -0.06)}, "spine": (-24.0, 0.0, 0.0), "chest": (-14.0, 0.0, 0.0),
             "head": (16.0, 0.0, 0.0), "thigh.R": (52.0, 0.0, 0.0), "shin.R": (-55.0, 0.0, 0.0), "foot.R": (3.0, 0.0, 0.0),
             "thigh.L": (-42.0, 0.0, 0.0), "shin.L": (-10.0, 0.0, 0.0), "foot.L": (52.0, 0.0, 0.0),
             "upper_arm.R": (88.0, 0.0, 12.0), "lower_arm.R": (0.0, 0.0, 0.0), "lantern_pole": (-42.0, 0.0, 0.0),
             "upper_arm.L": (-40.0, 20.0, 0.0), "hood_tail": (-40.0, 0.0, 0.0), "hem_back": (-25.0, 0.0, 0.0),
             "wrap_flap": (-30.0, 0.0, 0.0)}

# ----------------------------------------------------------------- airborne actions
JET_COMPRESS = merge(crouch(0.08), {"_aim": {"lantern_pole": (0.1, 0.6, 0.6)}, "spine": (-8.0, 0.0, 0.0), "chest": (-15.0, 0.0, 0.0),
                                    "upper_arm.L": (-25.0, 10.0, 0.0), "upper_arm.R": (-5.0, 0.0, 0.0),
                                    "lantern_pole": (10.0, 0.0, 0.0)})
JET_STRETCH = {"_aim": {"lantern_pole": (0.05, 0.2, 1.0)}, "thigh.L": (-8.0, 0.0, 0.0), "thigh.R": (-4.0, 0.0, 0.0), "shin.L": (-4.0, 0.0, 0.0),
               "foot.L": (-35.0, 0.0, 0.0), "foot.R": (-30.0, 0.0, 0.0), "chest": (8.0, 0.0, 0.0), "head": (8.0, 0.0, 0.0),
               "upper_arm.R": (150.0, -8.0, 0.0), "lower_arm.R": (5.0, 0.0, 0.0), "lantern_pole": (30.0, 0.0, 0.0),
               "upper_arm.L": (40.0, 30.0, 0.0), "hood_tail": (-20.0, 0.0, 0.0), "hem_front": (-8.0, 0.0, 0.0),
               "hem_back": (8.0, 0.0, 0.0)}

ARC_RAISE = {"_aim": {"lantern_pole": (0.1, -0.5, 1.0)}, "spine": (4.0, 0.0, 0.0), "chest": (10.0, 0.0, 0.0), "thigh.L": (70.0, 0.0, 0.0), "shin.L": (-100.0, 0.0, 0.0),
             "thigh.R": (62.0, 0.0, 0.0), "shin.R": (-95.0, 0.0, 0.0), "foot.L": (20.0, 0.0, 0.0), "foot.R": (20.0, 0.0, 0.0),
             "upper_arm.R": (160.0, -10.0, 0.0), "lower_arm.R": (15.0, 0.0, 0.0), "lantern_pole": (40.0, 0.0, 0.0),
             "upper_arm.L": (30.0, 30.0, 0.0), "hem_front": (20.0, 0.0, 0.0)}
ARC_HIT = {"_aim": {"lantern_pole": (0.0, 1.0, -0.5)}, "spine": (-15.0, 0.0, 0.0), "chest": (-35.0, 0.0, 0.0), "head": (15.0, 0.0, 0.0),
           "thigh.L": (40.0, 0.0, 0.0), "shin.L": (-60.0, 0.0, 0.0), "thigh.R": (35.0, 0.0, 0.0), "shin.R": (-55.0, 0.0, 0.0),
           "upper_arm.R": (40.0, 0.0, 10.0), "lower_arm.R": (0.0, 0.0, 0.0), "lantern_pole": (-60.0, 0.0, 0.0),
           "upper_arm.L": (-20.0, 25.0, 0.0), "hem_front": (10.0, 0.0, 0.0), "hood_tail": (-20.0, 0.0, 0.0)}
ARC_HOLD = merge(ARC_HIT, {"_aim": {"lantern_pole": (0.0, 1.0, -0.6)}, "chest": (-32.0, 0.0, 0.0), "lantern_pole": (-62.0, 0.0, 0.0)})

HOP_SET = merge(crouch(0.05), {"spine": (-8.0, 0.0, 0.0), "upper_arm.R": (40.0, 0.0, 0.0)})
HOP_UP = {"_aim": {"lantern_pole": (0.1, -0.5, 1.0)}, "thigh.L": (60.0, 0.0, 0.0), "shin.L": (-90.0, 0.0, 0.0), "thigh.R": (55.0, 0.0, 0.0), "shin.R": (-85.0, 0.0, 0.0),
          "foot.L": (20.0, 0.0, 0.0), "foot.R": (20.0, 0.0, 0.0), "chest": (8.0, 0.0, 0.0),
          "upper_arm.R": (140.0, -10.0, 0.0), "lantern_pole": (40.0, 0.0, 0.0), "upper_arm.L": (20.0, 30.0, 0.0)}
DIVE_POSE = {"_aim": {"lantern_pole": (0.0, 1.0, -0.9)}, "spine": (-15.0, 0.0, 0.0), "chest": (-30.0, 0.0, 0.0), "head": (25.0, 0.0, 0.0),
             "upper_arm.R": (60.0, 0.0, 8.0), "lower_arm.R": (0.0, 0.0, 0.0), "lantern_pole": (-70.0, 0.0, 0.0),
             "thigh.L": (-20.0, 0.0, 0.0), "thigh.R": (-14.0, 0.0, 0.0), "shin.L": (-25.0, 0.0, 0.0),
             "shin.R": (-30.0, 0.0, 0.0), "foot.L": (-20.0, 0.0, 0.0), "foot.R": (-20.0, 0.0, 0.0),
             "upper_arm.L": (-10.0, 30.0, 0.0), "hood_tail": (-30.0, 0.0, 0.0), "hem_front": (15.0, 0.0, 0.0),
             "hem_back": (-15.0, 0.0, 0.0)}
DIVE_POSE_B = merge(DIVE_POSE, {"_aim": {"lantern_pole": (0.0, 1.0, -0.8)}, "lantern_pole": (-66.0, 0.0, 0.0), "upper_arm.L": (-8.0, 34.0, 0.0),
                                "hood_tail": (-36.0, 0.0, 0.0)})
DIVE_IMPACT = merge(crouch(0.12, front="R"), {"_aim": {"lantern_pole": (0.1, 1.0, 0.25)}, "spine": (-25.0, 0.0, 0.0), "chest": (-18.0, 0.0, 0.0), "head": (18.0, 0.0, 0.0),
                                              "upper_arm.R": (62.0, 0.0, 10.0), "lantern_pole": (-38.0, 0.0, 0.0),
                                              "upper_arm.L": (20.0, 35.0, 0.0), "hem_L": (0.0, 10.0, 0.0),
                                              "hem_R": (0.0, -10.0, 0.0)})
DIVE_SETTLE = merge(DIVE_IMPACT, crouch(0.11, front="R"))
DIVE_RISE = merge(crouch(0.04), {"_aim": {"lantern_pole": (0.0, 1.0, 0.6)}, "spine": (-8.0, 0.0, 0.0), "chest": (-5.0, 0.0, 0.0), "upper_arm.R": (15.0, 0.0, 0.0),
                                 "lantern_pole": (-20.0, 0.0, 0.0)})

# ----------------------------------------------------------------- clip table
# CLIPS: name -> {"length": frames, "loop": bool, "keys": [(frame, pose)]}. Key frames named
# in the doc's "contact" column are where the gameplay event lands.
CLIPS = {
    "idle": {"length": 96, "loop": True, "keys": [(0, IDLE_A), (48, IDLE_B), (96, IDLE_A)]},
    "walk": {"length": 36, "loop": True, "keys": [(0, walk_contact("R")), (9, walk_passing("L")),
                                                  (18, walk_contact("L")), (27, walk_passing("R")),
                                                  (36, walk_contact("R"))]},
    "jump_rise": {"length": 24, "loop": True, "keys": [(0, JUMP_RISE), (12, JUMP_RISE_B), (24, JUMP_RISE)]},
    "jump_fall": {"length": 24, "loop": True, "keys": [(0, JUMP_FALL), (12, JUMP_FALL_B), (24, JUMP_FALL)]},
    "land": {"length": 14, "keys": [(0, LAND_IMPACT), (2, merge(LAND_IMPACT, crouch(0.1))), (8, LAND_SETTLE), (14, REST)]},
    "thread_flick": {"length": 24, "keys": [(0, FLICK_LOAD), (5, FLICK_HIT), (10, FLICK_HOLD), (16, FLICK_HOLD),
                                            (24, REST)]},
    "pole_strike": {"length": 36, "keys": [(0, STRIKE_HIGH), (8, STRIKE_HIT), (14, STRIKE_FOLLOW), (22, STRIKE_FOLLOW),
                                           (36, REST)]},
    "pole_sweep": {"length": 40, "keys": [(0, SWEEP_COIL), (11, SWEEP_HIT), (18, SWEEP_FOLLOW), (26, SWEEP_FOLLOW),
                                          (40, REST)]},
    "lantern_whirl": {"length": 66, "keys": [(0, REST), (12, whirl(-20.0, WHIRL_COIL)), (30, whirl(-24.0, WHIRL_COIL)),
                                             (34, whirl(-20.0)), (38, whirl(60.0)), (42, whirl(160.0)),
                                             (46, whirl(270.0)), (48, whirl(330.0)), (54, whirl(360.0)),
                                             (66, with_pelvis(REST, (0.0, 0.0, 360.0)))]},
    "pot_slam": {"length": 40, "keys": [(0, POT_REACH), (4, POT_GRAB), (8, POT_OVERHEAD), (12, POT_HIT), (20, POT_HOLD),
                                        (30, POT_RECOVER), (40, REST)]},
    "cast_bolt": {"length": 30, "keys": [(0, CAST_BOLT_DRAW), (6, CAST_BOLT_RELEASE), (12, CAST_BOLT_RELEASE),
                                         (20, merge(CAST_BOLT_RELEASE, {"upper_arm.R": (70.0, 0.0, 0.0)})), (30, REST)]},
    "cast_ward": {"length": 36, "keys": [(0, REST), (10, CAST_WARD_RAISE), (20, CAST_WARD_HOLD), (36, REST)]},
    "roll": {"length": 27, "keys": [(0, ROLL_ENTRY), (4, roll_key(-60.0)), (10, roll_key(-150.0)),
                                    (15, roll_key(-230.0)), (20, roll_key(-300.0)), (24, roll_key(-345.0, 0.6)),
                                    (27, ROLL_EXIT)]},
    "blink": {"length": 16, "keys": [(0, REST), (4, BLINK_FOLD), (8, BLINK_OPEN), (16, REST)]},
    "pole_lunge": {"length": 30, "keys": [(0, LUNGE_SET), (14, LUNGE_HIT), (20, LUNGE_HIT), (30, REST)]},
    "jet_jump": {"length": 24, "keys": [(0, JET_COMPRESS), (10, JET_STRETCH), (24, JUMP_RISE)]},
    "aerial_arc": {"length": 30, "keys": [(0, ARC_RAISE), (11, ARC_HIT), (18, ARC_HOLD), (30, JUMP_FALL)]},
    "dive_hop": {"length": 10, "keys": [(0, HOP_SET), (10, HOP_UP)]},
    "dive_fall": {"length": 12, "loop": True, "keys": [(0, DIVE_POSE), (6, DIVE_POSE_B), (12, DIVE_POSE)]},
    "dive_land": {"length": 36, "keys": [(0, DIVE_IMPACT), (6, DIVE_IMPACT), (14, DIVE_SETTLE), (26, DIVE_RISE),
                                         (36, REST)]},
}
