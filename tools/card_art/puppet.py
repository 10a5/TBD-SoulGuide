"""Shadow-puppet silhouette of the Soul Guide, posed per card.

The figure is built in Python from jointed parts (like a leather shadow puppet)
so every card uses the same character: asymmetric hood with a tail, shoulder
wrap with a back flap, flared travel robe, wide sleeves, a lantern on a pole
behind the shoulder, a copper pot at the hip and a cinnabar wrist knot.

Local units: the standing figure is about 100 units tall, feet at y = 0,
facing +x (screen right). SVG y points down, so "up" is negative y.
Carved openings (eye, robe lace, sash gap) are drawn through an SVG mask, so
the lit screen shows through them like light through carved leather.
"""

import math
from svg_kit import (INK, GOLD, PAPER, CINNABAR, Xf, el, mix, rot, scl, smooth_d, tr, f)

# Default joint angles in degrees. Arm/leg angle 0 = hanging straight down,
# positive = swung forward (toward +x). Elbow/knee values bend the lower segment
# relative to the upper one (positive = further forward).
DEFAULT_POSE = {
    "x": 0.0, "y": 0.0,        # placement of the feet origin in card space
    "scale": 1.0,              # figure scale (1 = ~100 units tall)
    "mirror": False,           # True faces the figure left
    "body_rot": 0.0,           # whole-figure rotation about the hip (rolls, dives)
    "hip_drop": 0.0,           # lowers the hip (crouch), in units
    "lean": 4.0,               # torso rotation, positive = leaning forward
    "head": -3.0,              # head tilt relative to the torso
    "arm_f": 10.0, "elbow_f": 20.0,   # near arm (drawn in front)
    "arm_b": -8.0, "elbow_b": 15.0,   # far arm (drawn behind)
    "leg_f": 6.0, "knee_f": -6.0,     # near leg
    "leg_b": -6.0, "knee_b": -4.0,    # far leg
    "robe_swing": 0.0,         # hem rotation, negative = trailing backward
    "robe_flare": 1.0,         # hem width factor
    "tail_swing": 0.0,         # hood tail rotation, negative = streaming back
    "sleeve_swing": 0.0,       # extra trailing of sleeve cloth (degrees)
    "pole_angle": -52.0,       # lantern pole angle from vertical, negative = leaning back
    "lantern_swing": 0.0,      # lantern hang angle from vertical (gravity = 0)
    "lantern": True,           # False hides the pole and lantern (tucked away in a tumble)
    "ink": INK,                # silhouette colour
}

# Segment lengths and widths (local units).
LEG_HIP_Y = -40.0      # hip height above the feet
THIGH, SHIN = 20.0, 19.0
TORSO = 24.0           # hip to neck
UPPER_ARM, FOREARM = 14.0, 13.0
HEAD_UP = 15.0         # neck to head centre


def _dir(deg):
    """
    Returns: unit vector for a limb angle (0 = down, positive = toward +x).
    """
    r = math.radians(deg)
    return (math.sin(r), math.cos(r))


def _capsule(a, b, wa, wb, n=6):
    """
    Outline points of a tapered limb segment with rounded ends.

    Args:
        a, b: segment end points.
        wa, wb: half-widths at a and b.
        n: points per rounded end cap.

    Returns:
        list: closed outline points.
    """
    dx, dy = b[0] - a[0], b[1] - a[1]
    ang = math.atan2(dy, dx)
    pts = []
    for i in range(n + 1):
        t = ang + math.pi / 2 + math.pi * i / n
        pts.append((a[0] + math.cos(t) * wa, a[1] + math.sin(t) * wa))
    for i in range(n + 1):
        t = ang - math.pi / 2 + math.pi * i / n
        pts.append((b[0] + math.cos(t) * wb, b[1] + math.sin(t) * wb))
    return pts


class Puppet:
    """
    A posed puppet. After construction, the joint positions in card space are
    available for effect placement.

    Members:
        pose: the merged pose dictionary.
        world: Xf from local puppet space to card space.
        hand_f / hand_b: near/far hand centres in card space.
        foot_f / foot_b: near/far foot centres in card space.
        head_c: head centre in card space.
        hip: hip point in card space.
        lantern: lantern centre in card space.
        facing: +1 when facing right, -1 when mirrored.
    """

    def __init__(self, **pose):
        """
        Builds the joint chain for a pose.

        Args:
            **pose: overrides for DEFAULT_POSE keys.
        """
        p = dict(DEFAULT_POSE)
        p.update(pose)
        self.pose = p
        self.facing = -1 if p["mirror"] else 1
        mirror = scl(-1.0, 1.0) if p["mirror"] else Xf()
        hip_local = (0.0, LEG_HIP_Y + p["hip_drop"])
        # world: card placement * scale * mirror, then rotation about the hip.
        self.world = (tr(p["x"], p["y"]) * scl(p["scale"]) * mirror
                      * tr(*hip_local) * rot(p["body_rot"]) * tr(-hip_local[0], -hip_local[1]))
        self.hip_x = tr(*hip_local)
        self.torso_x = self.hip_x * rot(p["lean"])
        self.neck = self.torso_x.pt((0.0, -TORSO))
        self.head_x = self.torso_x * tr(0.0, -TORSO) * rot(p["head"]) * tr(0.0, -HEAD_UP) * scl(0.92)
        self.local = {}
        for side, sx in (("f", 2.5), ("b", -2.5)):
            shoulder = self.torso_x.pt((sx * 0.6, -TORSO + 4.0))
            # The arms hang from the torso, so the torso lean (a clockwise rotation,
            # which tips the shoulders forward) rotates them back by the same angle.
            d1 = _dir(p["arm_" + side] - p["lean"])
            elbow = (shoulder[0] + d1[0] * UPPER_ARM, shoulder[1] + d1[1] * UPPER_ARM)
            d2 = _dir(p["arm_" + side] + p["elbow_" + side] - p["lean"])
            hand = (elbow[0] + d2[0] * FOREARM, elbow[1] + d2[1] * FOREARM)
            self.local["arm_" + side] = (shoulder, elbow, hand, d2)
            hip = (sx * 1.2, hip_local[1])
            d3 = _dir(p["leg_" + side])
            knee = (hip[0] + d3[0] * THIGH, hip[1] + d3[1] * THIGH)
            d4 = _dir(p["leg_" + side] + p["knee_" + side])
            foot = (knee[0] + d4[0] * SHIN, knee[1] + d4[1] * SHIN)
            self.local["leg_" + side] = (hip, knee, foot, d4)
        W = self.world
        self.hand_f = W.pt(self.local["arm_f"][2])
        self.hand_b = W.pt(self.local["arm_b"][2])
        self.foot_f = W.pt(self.local["leg_f"][2])
        self.foot_b = W.pt(self.local["leg_b"][2])
        self.head_c = W.pt(self.head_x.pt((0.0, 0.0)))
        self.hip = W.pt(hip_local)
        self._pole()

    def _pole(self):
        """
        Computes the lantern pole (behind the far shoulder) and the hanging lantern.

        Side effects: sets pole_base, pole_tip and lantern (card-space points).
        """
        p = self.pose
        base_local = self.torso_x.pt((-6.0, -TORSO + 9.0))
        # The pole is strapped to the back, so it follows the torso lean.
        d = _dir(180.0 - p["pole_angle"] - p["lean"])
        tip_local = (base_local[0] + d[0] * 40.0, base_local[1] + d[1] * 40.0)
        self.pole_base = self.world.pt(base_local)
        self.pole_tip = self.world.pt(tip_local)
        # The lantern hangs in card space (true gravity), whatever the body rotation.
        s = p["scale"]
        hang = math.radians(p["lantern_swing"])
        # drop: pole tip to lantern centre (cord plus the lantern's upper half).
        drop = 17.0 * s
        self.lantern = (self.pole_tip[0] + math.sin(hang) * drop, self.pole_tip[1] + math.cos(hang) * drop)

    # ------------------------------------------------------------------
    # Drawing
    # ------------------------------------------------------------------

    def _path(self, pts_local, xf=None, tension=1.0):
        """
        Converts local outline points to smooth card-space path data.

        Args:
            pts_local: outline points in the given frame.
            xf: frame-to-local transform (None = puppet local space).
            tension: Catmull-Rom tension passed to smooth_d.

        Returns:
            str: SVG path data in card space.
        """
        full = self.world * xf if xf is not None else self.world
        return smooth_d(full.pts(pts_local), tension=tension)

    def _limb(self, key, sleeve):
        """
        Path data for one arm (with sleeve and hand) or one leg (with foot).

        Args:
            key: "arm_f", "arm_b", "leg_f" or "leg_b".
            sleeve: True for arms (wide hanging sleeve), False for legs.

        Returns:
            list: path data strings in card space.
        """
        a, b, c, d2 = self.local[key]
        out = []
        if sleeve:
            out.append(self._path(_capsule(a, b, 5.2, 4.4)))
            # Forearm sleeve widens toward the wrist and droops with gravity.
            out.append(self._path(_capsule(b, c, 4.4, 5.6)))
            sw = self.pose["sleeve_swing"]
            # g: screen-down expressed in puppet local space (undoing body_rot), so the
            # sleeve hangs with gravity even when the figure rotates; sw trails it back.
            g = _dir(self.pose["body_rot"] - sw)
            mid = ((b[0] + c[0]) / 2, (b[1] + c[1]) / 2)
            drape = [
                (b[0], b[1]),
                (c[0] - d2[0] * 1.5, c[1] - d2[1] * 1.5),
                (c[0] + g[0] * 7.5 - d2[0] * 2.5, c[1] + g[1] * 7.5 - d2[1] * 2.5),
                (mid[0] + g[0] * 9.0, mid[1] + g[1] * 9.0),
                (b[0] + g[0] * 4.0, b[1] + g[1] * 4.0),
            ]
            out.append(self._path(drape, tension=0.8))
            hand = (c[0] + d2[0] * 3.2, c[1] + d2[1] * 3.2)
            out.append(self._path([(hand[0] + math.cos(t) * 3.4, hand[1] + math.sin(t) * 3.1)
                                   for t in [i * math.tau / 8 for i in range(8)]]))
        else:
            out.append(self._path(_capsule(a, b, 5.4, 4.2)))
            out.append(self._path(_capsule(b, c, 4.2, 3.2)))
            # Foot: a soft slipper pointing forward along the facing direction.
            fx, fy = c
            perp = (d2[1], -d2[0]) if d2[1] > 0.3 else (1.0, 0.0)
            out.append(self._path([(fx - 2.5, fy - 1.5), (fx + 4.5 * perp[0] + 1.0, fy - 1.0 + 4.5 * perp[1]),
                                   (fx + 6.5 * perp[0], fy + 1.6 + 6.5 * perp[1]), (fx - 1.5, fy + 2.2),
                                   (fx - 3.5, fy + 0.6)], tension=0.9))
        return out

    def _robe(self):
        """
        Path data for the robe: waist to a flared, slightly asymmetric hem.

        Returns:
            str: SVG path data in card space.
        """
        p = self.pose
        fl = p["robe_flare"]
        # The robe hangs from the waist; its upper part follows the torso, the
        # hem follows robe_swing (cloth trailing behind fast motion).
        top = self.torso_x
        hem = self.hip_x * rot(p["robe_swing"] * -1)
        pts = (top.pts([(-8.5, -14.0), (8.0, -14.0)])
               + hem.pts([(12.0 * fl, 12.0), (19.0 * fl, 27.0), (14.0 * fl, 31.5), (4.0, 30.0),
                          (-8.0 * fl, 33.5), (-20.0 * fl, 28.5), (-13.0 * fl, 11.0)]))
        return smooth_d(self.world.pts(pts), tension=0.85)

    # Face outline in head space (profile facing +x): brow, nose, lips, chin.
    FACE = [(5.0, -6.0), (11.0, -5.5), (14.2, -1.5), (12.6, 0.8), (13.6, 3.0), (12.2, 4.6),
            (12.8, 6.0), (9.5, 9.5), (4.0, 10.0), (1.5, 2.0)]

    def _hood_and_head(self):
        """
        Path data for the face, the asymmetric hood and the hood tail.

        The hood overhangs the brow at the front and rises to a soft peak at the
        back of the crown that flows into the tail, giving a silhouette that
        differs between the front and the back.

        Returns:
            list: path data strings in card space.
        """
        p = self.pose
        H = self.head_x
        hood = H.pts([(13.5, -5.0), (10.0, -13.5), (1.0, -18.5), (-9.0, -19.0), (-15.5, -12.5),
                      (-17.0, -2.0), (-14.0, 8.0), (-7.0, 12.5), (0.5, 11.0), (2.5, 2.0), (6.0, -4.0)])
        tail_root = H * tr(-12.0, -15.0) * rot(p["tail_swing"] * -1)
        tail = tail_root.pts([(3.0, -2.5), (-7.0, -3.5), (-15.0, 1.0), (-21.0, 9.0), (-23.0, 17.0),
                              (-19.5, 15.5), (-14.0, 8.5), (-6.0, 5.0), (1.0, 5.0)])
        return [smooth_d(self.world.pts(tail), tension=0.9),
                smooth_d(self.world.pts(hood), tension=0.85),
                smooth_d(self.world.pts(H.pts(self.FACE)), tension=0.7)]

    def _face_cut(self):
        """
        Path data of the carved-out face: the face outline shrunk toward its
        centre, so only a thin ink profile line remains (hollow-face puppet style).

        Returns:
            str: SVG path data in card space.
        """
        cx = sum(x for x, _ in self.FACE) / len(self.FACE)
        cy = sum(y for _, y in self.FACE) / len(self.FACE)
        # inset: keep about 1.4 local units of ink around the profile.
        inset = [(cx + (x - cx) * 0.8 + 0.2, cy + (y - cy) * 0.8) for x, y in self.FACE]
        return smooth_d(self.world.pts(self.head_x.pts(inset)), tension=0.7)

    def _wrap(self):
        """
        Path data for the shoulder wrap and its asymmetric back flap.

        Returns:
            list: path data strings in card space.
        """
        T = self.torso_x
        wrap = T.pts([(-12.5, -16.0), (-10.0, -24.5), (0.0, -27.5), (10.5, -24.0), (12.0, -15.0),
                      (4.0, -11.5), (-6.0, -12.0)])
        flap = (T * tr(-9.0, -18.0) * rot(-self.pose["tail_swing"] * 0.5)).pts(
            [(0.0, -3.0), (-6.0, 2.0), (-8.0, 13.0), (-3.0, 15.0), (1.5, 6.0)])
        torso = T.pts([(-8.5, -24.0), (8.0, -24.0), (9.0, -12.0), (8.5, -1.0), (-9.0, -1.0), (-10.0, -12.0)])
        return [smooth_d(self.world.pts(torso), tension=0.8),
                smooth_d(self.world.pts(wrap), tension=0.9),
                smooth_d(self.world.pts(flap), tension=0.9)]

    def _cutouts(self):
        """
        Black (cut-away) mask shapes: eye slit, sash gap and lace on the robe hem.

        Returns:
            str: SVG markup of mask shapes in card space.
        """
        W = self.world
        H = self.head_x
        out = []
        out.append(el("path", d=self._face_cut(), fill="#000"))
        # Hood rim: a thin carved line following the hood opening.
        rim = W.pts(H.pts([(9.5, -10.0), (3.0, -14.5), (-5.0, -15.5)]))
        out.append(el("path", d=smooth_d(rim, closed=False), fill="none", stroke="#000",
                      stroke_width=float(1.1 * self.pose["scale"]), stroke_linecap="round"))
        # Sash: a carved band across the waist.
        T = self.torso_x
        sash = W.pts(T.pts([(-9.5, -6.0), (9.0, -6.0)]))
        out.append(el("path", d=smooth_d(sash, closed=False), fill="none", stroke="#000",
                      stroke_width=float(1.4 * self.pose["scale"]), stroke_linecap="round",
                      stroke_dasharray="%s %s" % (f(4.0 * self.pose["scale"]), f(1.6 * self.pose["scale"]))))
        # Hem lace: a row of small carved cloud dots above the hem.
        fl = self.pose["robe_flare"]
        hem = self.hip_x * rot(-self.pose["robe_swing"])
        for i in range(6):
            t = i / 5
            x = -14.0 * fl + 27.0 * fl * t
            y = 25.5 - 2.5 * math.sin(t * math.pi)
            c = W.pt(hem.pt((x, y)))
            out.append(el("circle", cx=float(c[0]), cy=float(c[1]), r=float(1.15 * self.pose["scale"]), fill="#000"))
        # A carved cloud scroll on the robe front.
        sc = self.pose["scale"]
        c = W.pt(hem.pt((2.0, 14.0)))
        out.append(el("path", d="M%s,%s a%s,%s 0 1,1 %s,0" % (f(c[0] - 3 * sc), f(c[1]), f(3 * sc), f(3 * sc), f(6 * sc)),
                      fill="none", stroke="#000", stroke_width=float(1.0 * sc), stroke_linecap="round"))
        return "".join(out)

    def draw(self, uid, glow=True):
        """
        Renders the full puppet.

        Args:
            uid: unique id prefix for the mask (one per puppet in a document).
            glow: True draws the lantern light halo.

        Returns:
            str: SVG markup (defs for the mask plus the drawn puppet).
        """
        p = self.pose
        ink = p["ink"]
        back = mix(ink, PAPER, 0.16)   # far limbs: slightly lighter so overlaps read
        s = p["scale"]
        parts_back = self._limb("arm_b", True) + self._limb("leg_b", False)
        parts_mid = (self._limb("leg_f", False) + [self._robe()] + self._wrap()[0:1]
                     + self._hood_and_head() + self._wrap()[1:])
        parts_front = self._limb("arm_f", True)

        def fill_group(ds, color):
            """Joins path data strings into one filled group."""
            return el("g", "".join(el("path", d=d) for d in ds), fill=color)

        # Copper pot at the near hip, drawn with a muted copper tint.
        pot_c = self.world.pt(self.torso_x.pt((7.5, 2.0)))
        pot = (el("ellipse", cx=float(pot_c[0]), cy=float(pot_c[1]), rx=float(5.2 * s), ry=float(4.6 * s),
                  fill=mix(ink, GOLD, 0.38))
               + el("rect", x=float(pot_c[0] - 2.0 * s), y=float(pot_c[1] - 7.2 * s), width=float(4.0 * s),
                    height=float(3.2 * s), rx=float(0.8 * s), fill=mix(ink, GOLD, 0.3))
               + el("path", d="M%s,%s q%s,%s %s,%s" % (f(pot_c[0] - 3.4 * s), f(pot_c[1] - 1.6 * s), f(3.4 * s),
                                                       f(-1.8 * s), f(6.8 * s), f(0)),
                    fill="none", stroke=mix(GOLD, PAPER, 0.3), stroke_width=float(0.9 * s),
                    stroke_linecap="round", opacity=0.55))
        # Cinnabar wrist knot on the near wrist.
        sh, elb, hand, d2 = self.local["arm_f"]
        knot_l = (hand[0] - d2[0] * 1.0, hand[1] - d2[1] * 1.0)
        knot = self.world.pt(knot_l)
        knot_svg = (el("circle", cx=float(knot[0]), cy=float(knot[1]), r=float(2.0 * s), fill=CINNABAR)
                    + el("path", d="M%s,%s l%s,%s" % (f(knot[0]), f(knot[1]), f(-1.5 * s * self.facing), f(4.5 * s)),
                         stroke=CINNABAR, stroke_width=float(0.9 * s), stroke_linecap="round"))

        mask = el("mask", el("rect", x=-500.0, y=-500.0, width=2000.0, height=2000.0, fill="#fff") + self._cutouts(),
                  id="%s_cut" % uid, maskUnits="userSpaceOnUse", x=-500.0, y=-500.0, width=2000.0, height=2000.0)
        body = el("g", fill_group(parts_mid, ink) + pot + fill_group(parts_front, ink), mask="url(#%s_cut)" % uid)
        # Eye and brow are painted back into the hollow face as small ink marks.
        H = self.head_x
        eye = self.world.pts(H.pts([(7.6, -1.6), (10.6, -2.4), (11.4, -1.2), (8.4, -0.4)]))
        brow = self.world.pts(H.pts([(6.0, -4.4), (9.0, -4.6), (11.5, -3.8)]))
        mouth = self.world.pts(H.pts([(10.0, 5.6), (11.6, 5.4)]))
        face_marks = (el("path", d=smooth_d(eye, tension=0.6), fill=ink)
                      + el("path", d=smooth_d(brow, closed=False) + " " + smooth_d(mouth, closed=False),
                           fill="none", stroke=ink, stroke_width=float(0.8 * s), stroke_linecap="round"))
        lantern = self._lantern_svg(uid, glow, ink) if p["lantern"] else ""
        return (el("defs", mask) + lantern + fill_group(parts_back, back) + body
                + face_marks + knot_svg)

    def _lantern_svg(self, uid, glow, ink):
        """
        Renders the pole, cord and glowing paper lantern.

        Args:
            uid: id prefix for the halo gradient.
            glow: whether to draw the light halo.
            ink: silhouette colour for the pole and caps.

        Returns:
            str: SVG markup.
        """
        # s: lantern drawing scale; the lantern is drawn 25% larger than the figure
        # scale because it is an identity anchor that must read at hand size.
        s = self.pose["scale"] * 1.25
        lx, ly = self.lantern
        tx, ty = self.pole_tip
        bx, by = self.pole_base
        out = []
        if glow:
            out.append(el("defs", el("radialGradient",
                                     el("stop", offset="0", stop_color=GOLD, stop_opacity="0.55")
                                     + el("stop", offset="0.45", stop_color=GOLD, stop_opacity="0.18")
                                     + el("stop", offset="1", stop_color=GOLD, stop_opacity="0"),
                                     id="%s_halo" % uid)))
            out.append(el("circle", cx=float(lx), cy=float(ly), r=float(34.0 * s), fill="url(#%s_halo)" % uid))
        out.append(el("path", d="M%s,%s L%s,%s" % (f(bx), f(by), f(tx), f(ty)), stroke=ink,
                      stroke_width=float(2.3 * s), stroke_linecap="round"))
        # A small hook at the pole tip.
        out.append(el("circle", cx=float(tx), cy=float(ty), r=float(1.3 * s), fill=ink))
        out.append(el("path", d="M%s,%s L%s,%s" % (f(tx), f(ty), f(lx), f(ly - 7.5 * s)), stroke=ink,
                      stroke_width=float(0.9 * s)))
        ang = self.pose["lantern_swing"]
        g = el("g", "".join([
            el("ellipse", cx=0.0, cy=0.0, rx=float(6.6 * s), ry=float(7.8 * s), fill=GOLD),
            el("ellipse", cx=float(-1.0 * s), cy=float(-0.8 * s), rx=float(3.6 * s), ry=float(5.0 * s),
               fill=mix(GOLD, PAPER, 0.6)),
            # Paper ribs of the lantern.
            el("path", d="M0,%s Q%s,0 0,%s M0,%s Q%s,0 0,%s M0,%s L0,%s" % (
                f(-7.6 * s), f(-5.6 * s), f(7.6 * s), f(-7.6 * s), f(5.6 * s), f(7.6 * s), f(-7.6 * s), f(7.6 * s)),
               fill="none", stroke=mix(ink, GOLD, 0.45), stroke_width=float(0.6 * s), opacity=0.8),
            el("rect", x=float(-3.8 * s), y=float(-9.6 * s), width=float(7.6 * s), height=float(2.6 * s),
               rx=float(0.8 * s), fill=ink),
            el("rect", x=float(-3.2 * s), y=float(7.2 * s), width=float(6.4 * s), height=float(2.2 * s),
               rx=float(0.8 * s), fill=ink),
            el("path", d="M0,%s L%s,%s L%s,%s Z" % (f(9.2 * s), f(-1.6 * s), f(15.0 * s), f(1.6 * s), f(15.0 * s)),
               fill=ink),
        ]), transform="translate(%s %s) rotate(%s)" % (f(lx), f(ly), f(-ang)))
        out.append(g)
        return "".join(out)
