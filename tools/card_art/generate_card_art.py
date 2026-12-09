"""Generates the Soul Guide action-card artwork as SVG (Paper Theatre style).

Each card is a paper talisman: aged paper stock with a hand-cut edge, a cord
hole, an ink double border, a cost medallion (the number is drawn by the UI),
a category emblem, and an art window in which the Soul Guide appears as a
carved shadow puppet against a lantern-lit paper screen, performing the card's
action in ink-brush motion marks.

Text (name, cost, rules) is left to the UI so the art stays language-neutral.
Cinnabar is reserved for the wrist knot and the separate rare/upgraded overlay.

Usage (from the project root):
    python3 tools/card_art/generate_card_art.py
Writes assets/cards/src/*.svg. Then rasterise with tools/render_svg.gd
(see assets/cards/README.md).
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from svg_kit import (INK, PAPER, CINNABAR, GOLD, CELADON, VIOLET, el, mix, f, poly_d, smooth_d,
                     sample_curve, brush, splatter, ink_burst, fibres, blotches, jitter_rect)
from puppet import Puppet

# Card size in SVG units (2:3). Rendered at scale 2 -> 600x900 px.
CARD_W, CARD_H = 300.0, 450.0
# Art window bounds (x0, y0, x1, y1) and the stage floor line inside it.
ART = (26.0, 74.0, 274.0, 318.0)
GROUND_Y = 292.0

# Screen glow tint per category (the light behind the paper screen).
# attack: wick gold, defense: celadon, movement: dusk violet, hybrid: gold + violet.
CATEGORY_TINT = {
    "attack": GOLD,
    "defense": CELADON,
    "movement": VIOLET,
    "hybrid": mix(GOLD, VIOLET, 0.5),
}

# Output folder, relative to the project root.
OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "cards", "src")


def svg_doc(content, w=CARD_W, h=CARD_H):
    """
    Wraps markup in a root <svg> element.

    Args:
        content: inner markup.
        w, h: document size in SVG units.

    Returns:
        str: a complete SVG document.
    """
    return ('<?xml version="1.0" encoding="UTF-8"?>\n'
            + el("svg", content, xmlns="http://www.w3.org/2000/svg", width=w, height=h,
                 viewBox="0 0 %s %s" % (f(w), f(h))))


def card_outline(rng):
    """
    Returns: hand-cut outline points of the card stock (shared by fill and clip).

    Args:
        rng: random.Random for the edge jitter.
    """
    return jitter_rect(5.0, 5.0, CARD_W - 10.0, CARD_H - 10.0, 15.0, rng, amount=0.9)


def paper_stock(rng, outline):
    """
    Draws the aged paper card stock: base gradient, tonal patches, fibres and a
    darker, slightly burnt edge.

    Args:
        rng: random.Random for the texture.
        outline: card outline points from card_outline().

    Returns:
        tuple[str, str]: (defs markup, drawn markup).
    """
    d = poly_d(outline)
    defs = (el("linearGradient",
               el("stop", offset="0", stop_color=mix(PAPER, "#FFFFFF", 0.12))
               + el("stop", offset="0.55", stop_color=PAPER)
               + el("stop", offset="1", stop_color=mix(PAPER, VIOLET, 0.18)),
               id="stock", x1="0", y1="0", x2="0.25", y2="1")
            + el("radialGradient",
                 el("stop", offset="0.62", stop_color=INK, stop_opacity="0")
                 + el("stop", offset="1", stop_color=INK, stop_opacity="0.22"),
                 id="stock_edge", cx="0.5", cy="0.5", r="0.72")
            + el("clipPath", el("path", d=d), id="card_clip"))
    tex = (blotches(10, 10, CARD_W - 10, CARD_H - 10, rng, 26, mix(INK, GOLD, 0.4))
           + fibres(8, 8, CARD_W - 8, CARD_H - 8, rng, 520, INK, (0.035, 0.09))
           + fibres(8, 8, CARD_W - 8, CARD_H - 8, rng, 160, "#FFFFFF", (0.08, 0.2), (4.0, 14.0), 0.7))
    drawn = (el("path", d=d, fill="url(#stock)")
             + el("g", tex + el("rect", width=CARD_W, height=CARD_H, fill="url(#stock_edge)"),
                  clip_path="url(#card_clip)")
             # A thin darker cut edge so the card separates from paper-coloured UI.
             + el("path", d=d, fill="none", stroke=mix(INK, PAPER, 0.35), stroke_width=1.2))
    return defs, drawn


def cloud_corner(cx, cy, sx, sy, color, width=1.4):
    """
    Draws a small ruyi cloud-scroll ornament for a frame corner.

    Args:
        cx, cy: corner point the ornament curls from.
        sx, sy: +1/-1 direction of the corner (which way the curl opens).
        color: stroke colour.
        width: stroke width.

    Returns:
        str: SVG markup.
    """
    pts = [(0, 14), (0, 4), (4, 0), (14, 0)]
    curl = [(4, 9), (4.5, 5.5), (7.5, 4), (10, 6), (9, 9.5), (6.5, 9.5)]
    tf = lambda ps: [(cx + x * sx, cy + y * sy) for x, y in ps]
    return (el("path", d=smooth_d(tf(pts), closed=False, tension=0.6), fill="none", stroke=color,
               stroke_width=width, stroke_linecap="round")
            + el("path", d=smooth_d(tf(curl), closed=False), fill="none", stroke=color,
                 stroke_width=width * 0.8, stroke_linecap="round"))


def category_emblem(category, cx, cy, rng):
    """
    Draws the category emblem inside an ink ring (top-right of the card).

    attack = a pressed brush dash with a dot; defense = a porcelain soup bowl;
    movement = a cloud scroll; hybrid = cloud scroll crossed by a brush dash.

    Args:
        category: "attack", "defense", "movement" or "hybrid".
        cx, cy: emblem centre.
        rng: random.Random for the brush marks.

    Returns:
        str: SVG markup.
    """
    tint = CATEGORY_TINT[category]
    out = [el("circle", cx=cx, cy=cy, r=17.0, fill=mix(PAPER, tint, 0.28)),
           el("circle", cx=cx, cy=cy, r=17.0, fill="none", stroke=INK, stroke_width=1.8),
           el("circle", cx=cx, cy=cy, r=13.6, fill="none", stroke=INK, stroke_width=0.6, opacity=0.6)]
    if category in ("attack", "hybrid"):
        out.append(brush([(cx - 9, cy + 7), (cx - 1, cy - 1), (cx + 9, cy - 8)], 5.5, rng, dry=0.5, tail=0.5))
        if category == "attack":
            out.append(el("circle", cx=cx - 6.0, cy=cy - 6.0, r=2.0, fill=INK))
    if category in ("movement", "hybrid"):
        a = 0.62 if category == "hybrid" else 1.0
        swirl = [(cx - 10 * a, cy + 4 * a), (cx - 4 * a, cy + 4 * a), (cx - 1 * a, cy - 1 * a),
                 (cx - 4 * a, cy - 5 * a), (cx - 7 * a, cy - 2 * a), (cx - 5 * a, cy + 0.5 * a)]
        out.append(el("path", d=smooth_d(swirl, closed=False), fill="none", stroke=INK, stroke_width=1.8,
                      stroke_linecap="round"))
        swirl2 = [(cx - 4 * a, cy + 4 * a), (cx + 6 * a, cy + 4 * a), (cx + 9 * a, cy - 1 * a),
                  (cx + 6 * a, cy - 4.5 * a), (cx + 3.5 * a, cy - 1.5 * a)]
        out.append(el("path", d=smooth_d(swirl2, closed=False), fill="none", stroke=INK, stroke_width=1.8,
                      stroke_linecap="round"))
    if category == "defense":
        bowl = [(cx - 10, cy - 2), (cx + 10, cy - 2), (cx + 7, cy + 6), (cx, cy + 8.5), (cx - 7, cy + 6)]
        out.append(el("path", d=smooth_d(bowl, tension=0.7), fill=PAPER, stroke=INK, stroke_width=1.6))
        out.append(el("ellipse", cx=cx, cy=cy - 2.0, rx=10.0, ry=2.6, fill=CELADON, stroke=INK, stroke_width=1.2))
        out.append(el("rect", x=cx - 4.0, y=cy + 8.0, width=8.0, height=2.2, rx=1.0, fill=INK))
    return "".join(out)


def cost_medallion(cx, cy):
    """
    Draws the empty cost medallion (the UI prints the cost number in ink).

    Args:
        cx, cy: medallion centre.

    Returns:
        str: SVG markup.
    """
    out = []
    # Lantern-cap knobs above and below the disc (the medallion reads as a small lantern).
    out.append(el("rect", x=cx - 7.0, y=cy - 22.5, width=14.0, height=5.0, rx=1.6, fill=INK))
    out.append(el("rect", x=cx - 6.0, y=cy + 17.5, width=12.0, height=4.5, rx=1.6, fill=INK))
    out.append(el("circle", cx=cx, cy=cy, r=19.0, fill=INK))
    out.append(el("circle", cx=cx, cy=cy, r=16.2, fill=mix(PAPER, "#FFFFFF", 0.15)))
    out.append(el("circle", cx=cx, cy=cy, r=14.0, fill="none", stroke=GOLD, stroke_width=1.3))
    return "".join(out)


def art_window_outline():
    """
    Returns: points of the art window outline: a rectangle whose corners are
    notched inward (a common paper-cut talisman window shape).
    """
    x0, y0, x1, y1 = ART
    n = 9.0  # notch size
    return [(x0 + n, y0), (x1 - n, y0), (x1 - n, y0 + 2), (x1 - 2, y0 + n), (x1, y0 + n),
            (x1, y1 - n), (x1 - 2, y1 - n), (x1 - n, y1 - 2), (x1 - n, y1), (x0 + n, y1),
            (x0 + n, y1 - 2), (x0 + 2, y1 - n), (x0, y1 - n), (x0, y0 + n), (x0 + 2, y0 + n),
            (x0 + n, y0 + 2)]


def art_background(category, rng):
    """
    Paints the lit paper screen behind the puppet: category-tinted lantern
    glow, distant violet silhouettes of the riverside town, a mist band, the
    stage floor and a soft vignette.

    Args:
        category: card category (chooses the glow tint).
        rng: random.Random for the texture and skyline variation.

    Returns:
        tuple[str, str]: (defs markup, drawn markup); drawn markup assumes it is
        clipped to the art window by the caller.
    """
    x0, y0, x1, y1 = ART
    tint = CATEGORY_TINT[category]
    # centre: brightest screen colour; mid: tinted paper; edge: tinted ink.
    centre = mix(PAPER, GOLD, 0.42)
    mid = mix(mix(PAPER, tint, 0.55), GOLD, 0.08)
    edge = mix(INK, tint, 0.22)
    defs = (el("radialGradient",
               el("stop", offset="0", stop_color=mix(centre, "#FFFFFF", 0.15))
               + el("stop", offset="0.3", stop_color=centre)
               + el("stop", offset="0.68", stop_color=mid)
               + el("stop", offset="1", stop_color=edge),
               id="screen", gradientUnits="userSpaceOnUse", cx=150.0, cy=190.0, r=190.0)
            + el("linearGradient",
                 el("stop", offset="0", stop_color=mix(mid, INK, 0.25))
                 + el("stop", offset="1", stop_color=mix(INK, tint, 0.15)),
                 id="floor", x1="0", y1="0", x2="0", y2="1")
            + el("radialGradient",
                 el("stop", offset="0.5", stop_color=INK, stop_opacity="0")
                 + el("stop", offset="1", stop_color=INK, stop_opacity="0.7"),
                 id="vignette", gradientUnits="userSpaceOnUse", cx=150.0, cy=196.0, r=185.0)
            + el("linearGradient",
                 el("stop", offset="0", stop_color=PAPER, stop_opacity="0")
                 + el("stop", offset="0.5", stop_color=PAPER, stop_opacity="0.32")
                 + el("stop", offset="1", stop_color=PAPER, stop_opacity="0"),
                 id="mist", x1="0", y1="0", x2="0", y2="1"))
    out = [el("rect", x=x0, y=y0, width=x1 - x0, height=y1 - y0, fill="url(#screen)")]
    out.append(blotches(x0, y0, x1, y1, rng, 10, mix(INK, tint, 0.5), (0.02, 0.05), (20.0, 50.0)))

    # Distant skyline: roofs with upturned eaves, a pagoda and willow, in violet.
    far = mix(VIOLET, PAPER, 0.35)
    sky = [(x0, 262.0)]
    x = x0
    while x < x1:
        kind = rng.random()
        w = rng.uniform(22, 40)
        base = rng.uniform(250, 262)
        if kind < 0.55:
            # Hall with a curved roof and upturned eave tips.
            h = rng.uniform(16, 26)
            sky += [(x, base), (x + 2, base - h * 0.55), (x - 3, base - h * 0.62), (x + w * 0.25, base - h),
                    (x + w * 0.75, base - h), (x + w + 3, base - h * 0.62), (x + w - 2, base - h * 0.55),
                    (x + w, base)]
        elif kind < 0.75:
            # Tall pagoda with stacked eaves.
            h = rng.uniform(34, 46)
            cx = x + w / 2
            for tier in range(3):
                ty = base - h * (tier + 1) / 3.4
                tw = w * (0.55 - tier * 0.12)
                sky += [(cx - tw, ty + 4), (cx - tw - 3, ty), (cx - tw * 0.4, ty - 3)]
            sky += [(cx, base - h), (cx, base - h - 6)]
            for tier in reversed(range(3)):
                ty = base - h * (tier + 1) / 3.4
                tw = w * (0.55 - tier * 0.12)
                sky += [(cx + tw * 0.4, ty - 3), (cx + tw + 3, ty), (cx + tw, ty + 4)]
            sky += [(x + w, base)]
        else:
            # Low wall run.
            sky += [(x, base - 6), (x + w, base - 6)]
        x += w + rng.uniform(2, 10)
    sky += [(x1, 262.0), (x1, GROUND_Y), (x0, GROUND_Y)]
    out.append(el("path", d=poly_d(sky), fill=far, opacity=0.6))
    # A second, nearer and darker skyline fragment on one side for depth.
    side = rng.choice((-1, 1))
    bx = x0 + 6 if side < 0 else x1 - 70
    near = [(bx, GROUND_Y), (bx, 248), (bx - 4, 246), (bx + 10, 236), (bx + 54, 236), (bx + 68, 246),
            (bx + 64, 248), (bx + 64, GROUND_Y)]
    out.append(el("path", d=poly_d(near), fill=mix(VIOLET, INK, 0.25), opacity=0.32))

    # Mist band over the horizon, then the stage floor.
    out.append(el("rect", x=x0, y=236.0, width=x1 - x0, height=50.0, fill="url(#mist)"))
    out.append(el("rect", x=x0, y=GROUND_Y, width=x1 - x0, height=y1 - GROUND_Y, fill="url(#floor)"))
    out.append(brush([(x0 - 4, GROUND_Y + 0.5), (150, GROUND_Y - 0.5), (x1 + 4, GROUND_Y + 0.8)], 3.2, rng,
                     dry=0.7, tail=0.3, head=0.05, opacity=0.9))
    # Floor planks: faint perspective lines on the stage boards.
    planks = []
    for i in range(-6, 7):
        planks.append("M%s,%s L%s,%s" % (f(150 + i * 22), f(GROUND_Y + 2), f(150 + i * 44), f(y1)))
    out.append(el("path", d=" ".join(planks), stroke=INK, stroke_width=0.6, opacity=0.22, fill="none"))
    out.append(fibres(x0, y0, x1, y1, rng, 240, INK, (0.03, 0.07)))
    return defs, "".join(out)


def art_vignette():
    """
    Returns: the vignette overlay drawn above the art (darkens the window edges
    like the falloff of light on a paper screen).
    """
    x0, y0, x1, y1 = ART
    return el("rect", x=x0, y=y0, width=x1 - x0, height=y1 - y0, fill="url(#vignette)")


def ground_shadow(x, width, opacity=0.35, y=GROUND_Y + 3.0):
    """
    Draws a soft contact shadow on the stage floor (reads jump height).

    Args:
        x: shadow centre x.
        width: shadow width.
        opacity: shadow strength.
        y: shadow centre y (defaults to just below the floor line).

    Returns:
        str: SVG markup.
    """
    return (el("ellipse", cx=x, cy=y, rx=width * 0.5, ry=width * 0.09, fill=INK, opacity=opacity * 0.6)
            + el("ellipse", cx=x, cy=y, rx=width * 0.32, ry=width * 0.06, fill=INK, opacity=opacity))


def mist_puff(cx, cy, r, rng, color=PAPER, opacity=0.6, lobes=7):
    """
    Draws a soft cloud of mist or dust built from overlapping lobes with an ink
    contour on the upper edge, like a painted cloud scroll.

    Args:
        cx, cy: puff centre.
        r: puff radius.
        rng: random.Random for lobe placement.
        color: fill colour.
        opacity: fill opacity.
        lobes: number of lobes.

    Returns:
        str: SVG markup.
    """
    out = []
    for i in range(lobes):
        a = math.radians(180 + i * 180.0 / max(lobes - 1, 1) + rng.uniform(-10, 10))
        lx = cx + math.cos(a) * r * 0.65
        ly = cy + math.sin(a) * r * 0.45
        lr = r * rng.uniform(0.38, 0.55)
        out.append(el("circle", cx=float(lx), cy=float(ly), r=float(lr), fill=color, opacity=opacity))
        # Ink curl on the top of each lobe.
        out.append(el("path", d="M%s,%s A%s,%s 0 0,1 %s,%s" % (
            f(lx - lr * 0.8), f(ly - lr * 0.1), f(lr), f(lr), f(lx + lr * 0.6), f(ly - lr * 0.65)),
            fill="none", stroke=INK, stroke_width=0.9, opacity=0.45, stroke_linecap="round"))
    out.append(el("ellipse", cx=cx, cy=cy + r * 0.15, rx=r * 0.9, ry=r * 0.35, fill=color, opacity=opacity))
    return "".join(out)


def ghost(uid, opacity, color=VIOLET, **pose):
    """
    Draws a faded afterimage of the puppet (for rolls, blinks and dashes).

    Args:
        uid: unique mask id prefix.
        opacity: afterimage opacity.
        color: afterimage colour.
        **pose: Puppet pose overrides.

    Returns:
        str: SVG markup.
    """
    p = Puppet(ink=color, **pose)
    return el("g", p.draw(uid, glow=False), opacity=opacity)


def speed_lines(x0, x1, ys, rng, width=1.6, opacity=0.7, color=INK):
    """
    Draws horizontal dry-brush speed lines.

    Args:
        x0, x1: start (thin tail) and end (pressed head) x of every line.
        ys: list of y positions.
        rng: random.Random for length variation.
        width: maximum line width.
        opacity: opacity of the lines.
        color: line colour.

    Returns:
        str: SVG markup.
    """
    out = []
    for y in ys:
        jitter = rng.uniform(-8, 8)
        out.append(brush([(x0 + jitter, y), (x1 + jitter * 0.5, y + rng.uniform(-0.6, 0.6))], width, rng,
                         head=0.5, tail=0.5, dry=0.0, opacity=opacity, wobble=0.05, samples=16))
    return "".join(out)


def arc_points(cx, cy, rx, ry, a0, a1, n=24):
    """
    Samples points along an elliptical arc.

    Args:
        cx, cy: ellipse centre.
        rx, ry: ellipse radii.
        a0, a1: start and end angles in degrees (0 = +x, increasing clockwise on screen).
        n: number of points.

    Returns:
        list: (x, y) points.
    """
    return [(cx + math.cos(math.radians(a0 + (a1 - a0) * i / (n - 1))) * rx,
             cy + math.sin(math.radians(a0 + (a1 - a0) * i / (n - 1))) * ry) for i in range(n)]


def spark_ring(cx, cy, r, rng, count=9, color=GOLD, opacity=0.95):
    """
    Draws short radial wick-gold sparks around an impact point.

    Args:
        cx, cy: centre.
        r: inner radius where the sparks start.
        rng: random.Random for angles and lengths.
        count: number of sparks.
        color: spark colour.
        opacity: spark opacity.

    Returns:
        str: SVG markup.
    """
    out = []
    for i in range(count):
        a = math.radians(i * 360.0 / count + rng.uniform(-12, 12))
        r0, r1 = r * rng.uniform(0.9, 1.1), r * rng.uniform(1.5, 2.1)
        out.append(brush([(cx + math.cos(a) * r0, cy + math.sin(a) * r0), (cx + math.cos(a) * r1, cy + math.sin(a) * r1)],
                         rng.uniform(1.6, 2.6), rng, color=color, head=0.3, tail=0.7, dry=0.0, samples=10))
    return el("g", "".join(out), opacity=opacity)


# ---------------------------------------------------------------------------
# Card compositions. Each returns the markup drawn inside the art window.
# The figure faces right; S is the common figure scale (~125 units tall).
# ---------------------------------------------------------------------------

S = 1.6


def compose_punch(rng):
    """
    Quick Punch (cost 1): a light, fast jab. Short doubled speed strokes along
    the arm and a small, crisp impact keep it visibly lighter than Punch.

    Args:
        rng: random.Random for the brush marks.

    Returns:
        str: SVG markup.
    """
    pose = dict(x=118.0, y=GROUND_Y, scale=S, lean=12.0, head=-8.0, arm_f=88.0, elbow_f=2.0, arm_b=-25.0,
                elbow_b=75.0, leg_f=28.0, knee_f=-18.0, leg_b=-22.0, knee_b=-8.0, robe_swing=-5.0,
                tail_swing=-10.0, sleeve_swing=25.0, lantern_swing=-8.0)
    fig = Puppet(**pose)
    hx, hy = fig.hand_f
    out = [ground_shadow(118.0, 70.0)]
    # Afterimage of the previous jab, slightly behind: "quick" reads as a double.
    out.append(ghost("pq_g", 0.28, **dict(pose, x=108.0, arm_f=80.0, elbow_f=25.0)))
    out.append(speed_lines(hx - 70, hx - 8, [hy - 9, hy - 3, hy + 4, hy + 10], rng, width=2.0, opacity=0.75))
    out.append(fig.draw("pq"))
    ix = hx + 16
    out.append(ink_burst(ix, hy, 13.0, rng, spikes=9, inner=0.4))
    out.append(el("circle", cx=float(ix), cy=float(hy), r=4.2, fill=mix(PAPER, GOLD, 0.4)))
    out.append(spark_ring(ix, hy, 12.0, rng, count=7))
    out.append(splatter(ix + 6, hy, 30.0, rng, count=10, size=2.0, direction=0.0, spread=110.0))
    # Two small accent ticks above the impact (a "tap-tap" rhythm mark).
    out.append(brush([(ix + 16, hy - 30), (ix + 22, hy - 22)], 3.0, rng, dry=0.0))
    out.append(brush([(ix + 26, hy - 26), (ix + 32, hy - 18)], 3.0, rng, dry=0.0))
    return "".join(out)


def compose_slash(rng):
    """
    Punch (legacy id "slash", cost 2): a committed forward strike. One heavy,
    pressed brush stroke drives through the arm into a large ink impact.

    Args:
        rng: random.Random for the brush marks.

    Returns:
        str: SVG markup.
    """
    pose = dict(x=96.0, y=GROUND_Y, scale=S, hip_drop=5.0, lean=20.0, head=-14.0, arm_f=94.0, elbow_f=-4.0,
                arm_b=-45.0, elbow_b=85.0, leg_f=42.0, knee_f=-32.0, leg_b=-42.0, knee_b=2.0,
                robe_swing=-14.0, robe_flare=1.15, tail_swing=-28.0, sleeve_swing=40.0, lantern_swing=-16.0)
    fig = Puppet(**pose)
    hx, hy = fig.hand_f
    out = [ground_shadow(100.0, 84.0)]
    out.append(brush([(hx - 92, hy + 10), (hx - 40, hy + 2), (hx + 8, hy - 1), (hx + 40, hy - 2)], 30.0, rng,
                     head=0.6, tail=0.25, dry=0.9, color=mix(INK, GOLD, 0.12), opacity=0.55))
    out.append(fig.draw("ps"))
    ix = hx + 34
    out.append(ink_burst(ix, hy, 30.0, rng, spikes=13, inner=0.38))
    out.append(ink_burst(ix, hy, 15.0, rng, color=mix(PAPER, GOLD, 0.55), spikes=9, inner=0.5))
    out.append(el("circle", cx=float(ix), cy=float(hy), r=5.5, fill=mix(PAPER, "#FFFFFF", 0.4)))
    out.append(spark_ring(ix, hy, 24.0, rng, count=11))
    out.append(splatter(ix + 10, hy, 50.0, rng, count=20, size=3.2, direction=0.0, spread=120.0))
    # Shock ring: an open, tilted ellipse brush arc around the impact.
    ring = arc_points(ix, hy, 22.0, 40.0, -70.0, 70.0, 10)
    out.append(brush(ring, 4.0, rng, dry=0.4, tail=0.5))
    return "".join(out)


def compose_front_kick(rng):
    """
    Spinning Kick (legacy id "front_kick", cost 2): an enso-like ink circle
    around the figure shows the 2 m area; the robe and hood fan out with the spin.

    Args:
        rng: random.Random for the brush marks.

    Returns:
        str: SVG markup.
    """
    cx, cy = 150.0, 214.0
    out = []
    # Outer ring: a single open circle stroke (the hit area), pressed then dry.
    ring = arc_points(cx, cy, 98.0, 74.0, 120.0, 440.0, 40)
    out.append(brush(ring, 11.0, rng, head=0.08, tail=0.6, dry=0.9, color=INK, opacity=0.85, samples=90))
    inner = arc_points(cx, cy, 80.0, 58.0, 300.0, 520.0, 30)
    out.append(brush(inner, 4.0, rng, head=0.1, tail=0.7, dry=0.6, opacity=0.5, samples=60))
    out.append(ground_shadow(cx, 110.0, opacity=0.3))
    out.append(el("ellipse", cx=cx, cy=GROUND_Y + 3.0, rx=92.0, ry=12.0, fill="none", stroke=INK,
                  stroke_width=1.0, stroke_dasharray="5 4", opacity=0.45))
    pose = dict(x=cx - 4.0, y=GROUND_Y, scale=S, lean=-14.0, head=6.0, arm_f=-70.0, elbow_f=30.0,
                arm_b=95.0, elbow_b=-10.0, leg_f=100.0, knee_f=-6.0, leg_b=-4.0, knee_b=-2.0,
                robe_swing=16.0, robe_flare=1.35, tail_swing=-40.0, sleeve_swing=-30.0, lantern_swing=22.0)
    fig = Puppet(**pose)
    out.append(fig.draw("pk"))
    fx, fy = fig.foot_f
    out.append(ink_burst(fx + 10, fy, 16.0, rng, spikes=10))
    out.append(spark_ring(fx + 10, fy, 13.0, rng, count=8))
    # Spin arrows: three short curved strokes following the ring.
    for a in (200.0, 330.0, 60.0):
        out.append(brush(arc_points(cx, cy, 98.0, 74.0, a, a + 26.0, 6), 5.0, rng, dry=0.0, head=0.1, tail=0.9,
                         color=mix(INK, GOLD, 0.25)))
    out.append(splatter(cx + 98, cy, 26.0, rng, count=8, size=2.0))
    out.append(splatter(cx - 98, cy, 26.0, rng, count=8, size=2.0))
    return "".join(out)


def compose_sweep(rng):
    """
    Sweep (cost 2): a low crouch with the leg sweeping a wide, flat arc along
    the floor, throwing up dust.

    Args:
        rng: random.Random for the brush marks.

    Returns:
        str: SVG markup.
    """
    pose = dict(x=112.0, y=GROUND_Y, scale=S, hip_drop=18.0, lean=34.0, head=-24.0, arm_f=-30.0, elbow_f=50.0,
                arm_b=40.0, elbow_b=-20.0, leg_f=88.0, knee_f=-2.0, leg_b=-70.0, knee_b=120.0,
                robe_swing=-18.0, robe_flare=1.3, tail_swing=-30.0, sleeve_swing=30.0, lantern_swing=-12.0)
    fig = Puppet(**pose)
    out = [ground_shadow(130.0, 120.0)]
    sweep = arc_points(150.0, GROUND_Y - 10.0, 108.0, 22.0, 200.0, 345.0, 12)
    sweep = [(x, y + 18) for x, y in sweep[::-1]]
    out.append(brush(sweep, 15.0, rng, head=0.15, tail=0.55, dry=0.9, opacity=0.8, samples=70))
    for x in (60.0, 196.0, 240.0):
        out.append(mist_puff(x, GROUND_Y - 4, rng.uniform(13, 18), rng, color=mix(PAPER, VIOLET, 0.25), opacity=0.75))
    out.append(fig.draw("pw"))
    fx, fy = fig.foot_f
    out.append(splatter(fx + 18, GROUND_Y - 6, 40.0, rng, count=16, size=2.4, direction=-20.0, spread=70.0))
    out.append(ink_burst(fx + 14, fy - 2, 13.0, rng, spikes=8))
    out.append(spark_ring(fx + 14, fy - 2, 10.0, rng, count=6))
    return "".join(out)


def compose_shot(rng):
    """
    Single Shot (cost 2): a mote of lantern light flies along a straight,
    measured line and bursts against a wall stub, which blocks the shot.

    Args:
        rng: random.Random for the brush marks.

    Returns:
        str: SVG markup.
    """
    pose = dict(x=70.0, y=GROUND_Y, scale=S, lean=2.0, head=-4.0, arm_f=90.0, elbow_f=0.0, arm_b=60.0,
                elbow_b=25.0, leg_f=20.0, knee_f=-10.0, leg_b=-18.0, knee_b=-4.0, robe_swing=-3.0,
                tail_swing=-6.0, sleeve_swing=10.0)
    fig = Puppet(**pose)
    hx, hy = fig.hand_f
    wall_x = 252.0
    out = [ground_shadow(72.0, 66.0)]
    # Wall stub at the right edge: stone courses drawn in ink.
    wall = [(wall_x, GROUND_Y + 2), (wall_x - 1, 150.0), (wall_x + 4, 146.0), (ART[2] + 2, 146.0),
            (ART[2] + 2, GROUND_Y + 2)]
    out.append(el("path", d=poly_d(wall), fill=mix(INK, VIOLET, 0.3)))
    courses = []
    for i, y in enumerate(range(160, int(GROUND_Y), 16)):
        courses.append("M%s,%s L%s,%s" % (f(wall_x), f(y), f(ART[2]), f(y)))
        jx = wall_x + (10 if i % 2 else 18)
        courses.append("M%s,%s L%s,%s" % (f(jx), f(y), f(jx), f(y + 16)))
    out.append(el("path", d=" ".join(courses), stroke=mix(PAPER, VIOLET, 0.4), stroke_width=0.8, opacity=0.5))
    # Flight line with range ticks.
    out.append(el("path", d="M%s,%s L%s,%s" % (f(hx + 6), f(hy), f(wall_x - 2), f(hy)), stroke=INK,
                  stroke_width=1.0, stroke_dasharray="2 5", opacity=0.6))
    for i in range(1, 6):
        tx = hx + (wall_x - hx) * i / 6
        out.append(el("path", d="M%s,%s l0,6" % (f(tx), f(hy + 4)), stroke=INK, stroke_width=1.0, opacity=0.5))
    out.append(fig.draw("pt"))
    # The mote: a bright core with a tapering gold streak behind it.
    mx = hx + (wall_x - hx) * 0.62
    out.append(brush([(hx + 12, hy), (mx - 2, hy)], 9.0, rng, color=GOLD, head=0.85, tail=0.1, dry=0.6,
                     opacity=0.85))
    out.append(el("circle", cx=float(mx), cy=float(hy), r=13.0, fill=GOLD, opacity=0.25))
    out.append(el("circle", cx=float(mx), cy=float(hy), r=6.5, fill=GOLD))
    out.append(el("circle", cx=float(mx), cy=float(hy), r=3.2, fill=mix(PAPER, "#FFFFFF", 0.5)))
    out.append(spark_ring(mx, hy, 9.0, rng, count=6, opacity=0.7))
    # Muzzle flick at the hand and the impact splash on the wall.
    out.append(ink_burst(hx + 6, hy, 7.0, rng, spikes=7))
    out.append(ink_burst(wall_x - 1, hy, 15.0, rng, spikes=10, color=INK))
    out.append(splatter(wall_x - 4, hy, 30.0, rng, count=14, size=2.2, direction=180.0, spread=130.0))
    return "".join(out)


def compose_charged_slash(rng):
    """
    Charged Heavy Strike (cost 3): the figure winds back while ink spirals in
    toward the cocked hand; a faint dashed ghost stroke previews the strike.

    Args:
        rng: random.Random for the brush marks.

    Returns:
        str: SVG markup.
    """
    pose = dict(x=112.0, y=GROUND_Y, scale=S, hip_drop=10.0, lean=-6.0, head=-4.0, arm_f=-55.0, elbow_f=100.0,
                arm_b=85.0, elbow_b=5.0, leg_f=40.0, knee_f=-20.0, leg_b=-38.0, knee_b=-4.0,
                robe_swing=6.0, robe_flare=1.2, tail_swing=-8.0, sleeve_swing=-10.0, lantern_swing=6.0)
    fig = Puppet(**pose)
    hx, hy = fig.hand_f
    out = [ground_shadow(122.0, 90.0)]
    # Preview of the coming blow: dashed arc toward the front.
    out.append(el("path", d=smooth_d([(hx + 10, hy + 6), (180.0, hy + 4), (240.0, hy - 6)], closed=False),
                  fill="none", stroke=INK, stroke_width=2.4, stroke_dasharray="7 6", opacity=0.4,
                  stroke_linecap="round"))
    out.append(ink_burst(244.0, hy - 6, 16.0, rng, spikes=9, opacity=0.25))
    # Gathering glow.
    out.append(el("circle", cx=float(hx), cy=float(hy), r=48.0, fill=GOLD, opacity=0.22))
    out.append(el("circle", cx=float(hx), cy=float(hy), r=26.0, fill=GOLD, opacity=0.4))
    # Spiral strokes converging on the hand.
    for k in range(4):
        start = k * 90.0 + rng.uniform(-10, 10)
        pts = []
        for i in range(12):
            t = i / 11
            a = math.radians(start + t * 200.0)
            r = 58.0 * (1 - t) + 7.0
            pts.append((hx + math.cos(a) * r, hy + math.sin(a) * r * 0.85))
        out.append(brush(pts, 5.0, rng, head=0.6, tail=0.3, dry=0.0, opacity=0.75, samples=40))
    out.append(fig.draw("pc"))
    out.append(el("circle", cx=float(hx), cy=float(hy), r=9.0, fill=GOLD, opacity=0.8))
    out.append(el("circle", cx=float(hx), cy=float(hy), r=4.5, fill=mix(PAPER, "#FFFFFF", 0.4)))
    # Inward-pointing gold motes.
    for i in range(10):
        a = math.radians(i * 36 + rng.uniform(-8, 8))
        r = rng.uniform(26, 50)
        out.append(el("circle", cx=float(hx + math.cos(a) * r), cy=float(hy + math.sin(a) * r * 0.85),
                      r=float(rng.uniform(1.2, 2.4)), fill=GOLD))
    # Pressure marks under the planted feet.
    out.append(splatter(fig.foot_f[0], GROUND_Y, 14.0, rng, count=6, size=1.6, direction=-90.0, spread=120.0))
    out.append(splatter(fig.foot_b[0], GROUND_Y, 14.0, rng, count=6, size=1.6, direction=-90.0, spread=120.0))
    return "".join(out)


def compose_shield(rng):
    """
    Generate Shield (cost 2): a celadon porcelain glaze forms in layered
    shells around the figure (stacking), with crackle lines; flakes falling at
    the edge show the shield decaying.

    Args:
        rng: random.Random for the crackle and flakes.

    Returns:
        str: SVG markup.
    """
    cx, base = 146.0, GROUND_Y
    pose = dict(x=cx, y=base, scale=S, lean=0.0, head=-2.0, arm_f=70.0, elbow_f=60.0, arm_b=40.0, elbow_b=50.0,
                leg_f=10.0, knee_f=-4.0, leg_b=-10.0, knee_b=-2.0, tail_swing=4.0)
    out = [ground_shadow(cx, 140.0, opacity=0.28)]
    # Three stacked shells, inner to outer; each a glazed dome with a rim.
    for k, (rx, ry, op) in enumerate(((76.0, 132.0, 0.20), (94.0, 152.0, 0.16), (112.0, 172.0, 0.12))):
        dome = arc_points(cx, base, rx, ry, 180.0, 360.0, 30)
        out.append(el("path", d=smooth_d(dome, closed=False) + " Z", fill=CELADON, opacity=op))
    fig = Puppet(**pose)
    out.append(fig.draw("pd"))
    for k, (rx, ry, w) in enumerate(((76.0, 132.0, 3.0), (94.0, 152.0, 2.4), (112.0, 172.0, 1.8))):
        dome = arc_points(cx, base, rx, ry, 186.0, 354.0, 26)
        out.append(brush(dome, w * 2.2, rng, head=0.08, tail=0.15, dry=0.0, color=mix(CELADON, INK, 0.45),
                         opacity=0.9 - k * 0.2, samples=60))
        # Highlight glint on the glaze.
        hl = arc_points(cx, base, rx - 6, ry - 6, 222.0, 250.0, 6)
        out.append(brush(hl, w * 1.4, rng, color=mix(PAPER, "#FFFFFF", 0.4), dry=0.0, opacity=0.8))
    # Crackle glaze: short branching lines on the outer shell.
    crackle = []
    for _ in range(16):
        a = math.radians(rng.uniform(200, 340))
        r0 = rng.uniform(0.82, 0.97)
        x, y = cx + math.cos(a) * 112.0 * r0, base + math.sin(a) * 172.0 * r0
        seg = [(x, y)]
        for _ in range(3):
            x += rng.uniform(-6, 6)
            y += rng.uniform(-6, 6)
            seg.append((x, y))
        crackle.append(poly_d(seg, closed=False))
    out.append(el("path", d=" ".join(crackle), fill="none", stroke=mix(CELADON, INK, 0.55), stroke_width=0.7,
                  opacity=0.7))
    # Flakes falling away from the right side (the decay).
    for i in range(9):
        fx = cx + 92 + rng.uniform(0, 22)
        fy = base - 150 + i * 16 + rng.uniform(-4, 4)
        sz = rng.uniform(2.2, 4.2)
        a = rng.uniform(0, 180)
        out.append(el("path", d=poly_d([(fx, fy - sz), (fx + sz * 0.9, fy), (fx, fy + sz * 0.7),
                                         (fx - sz * 0.8, fy + sz * 0.1)]),
                      fill=mix(CELADON, PAPER, 0.3), stroke=mix(CELADON, INK, 0.5), stroke_width=0.5,
                      transform="rotate(%s %s %s)" % (f(a), f(fx), f(fy)), opacity=float(0.9 - i * 0.07)))
    # Stack pips: three small porcelain beads at the base (the shield stacks).
    for i in range(3):
        bx = cx - 18 + i * 18
        out.append(el("ellipse", cx=bx, cy=base + 14.0, rx=6.0, ry=3.4, fill=CELADON,
                      stroke=mix(CELADON, INK, 0.5), stroke_width=0.9))
    return "".join(out)


def compose_roll(rng):
    """
    Roll (cost 3): the figure tucks into a tumble along a locked arc; violet
    afterimages mark the path and the ground arrow shows the fixed direction.

    Args:
        rng: random.Random for the brush marks.

    Returns:
        str: SVG markup.
    """
    tuck = dict(scale=S * 0.95, hip_drop=16.0, lean=75.0, head=40.0, arm_f=80.0, elbow_f=80.0, arm_b=70.0,
                elbow_b=80.0, leg_f=110.0, knee_f=-150.0, leg_b=95.0, knee_b=-140.0, robe_swing=85.0,
                robe_flare=0.6, tail_swing=-40.0, lantern=False)

    def grounded(x, rot_deg, lift=0.0):
        """Returns pose overrides placing the tucked ball so its lowest point touches the floor (minus lift)."""
        probe = Puppet(x=x, y=GROUND_Y, body_rot=rot_deg, **tuck)
        # low: approximate lowest silhouette point (feet, or head/hip plus their radius).
        low = max(probe.foot_f[1], probe.foot_b[1], probe.head_c[1] + 20 * S, probe.hip[1] + 26 * S)
        return dict(tuck, x=x, y=GROUND_Y + (GROUND_Y - low) - lift, body_rot=rot_deg)

    out = [ground_shadow(196.0, 64.0)]
    # Locked-direction arrow on the floor.
    out.append(brush([(48.0, GROUND_Y + 14), (150.0, GROUND_Y + 13), (236.0, GROUND_Y + 14)], 3.4, rng,
                     head=0.1, tail=0.1, dry=0.0, opacity=0.55))
    out.append(el("path", d=poly_d([(232.0, GROUND_Y + 8), (246.0, GROUND_Y + 14), (232.0, GROUND_Y + 20)]),
                  fill=INK, opacity=0.6))
    # Tumble swoosh: a looping stroke over the path.
    loop = [(40.0, GROUND_Y - 6), (82.0, GROUND_Y - 60), (128.0, GROUND_Y - 78), (172.0, GROUND_Y - 62),
            (200.0, GROUND_Y - 30)]
    out.append(brush(loop, 20.0, rng, head=0.7, tail=0.2, dry=0.9, opacity=0.4, samples=60))
    out.append(ghost("pr_g1", 0.3, **grounded(66.0, -50.0)))
    out.append(ghost("pr_g2", 0.5, **grounded(124.0, 0.0, 6.0)))
    out.append(Puppet(**grounded(190.0, 40.0)).draw("pr"))
    out.append(mist_puff(52.0, GROUND_Y - 4, 16.0, rng, color=mix(PAPER, VIOLET, 0.3), opacity=0.75))
    out.append(mist_puff(238.0, GROUND_Y - 4, 12.0, rng, color=mix(PAPER, VIOLET, 0.3), opacity=0.7))
    return "".join(out)


def compose_blink(rng):
    """
    Short Blink (cost 3): the figure dissolves into paper ash on the left and
    reappears on the right; a dotted path and mist mark the displacement.

    Args:
        rng: random.Random for the ash and mist.

    Returns:
        str: SVG markup.
    """
    base = dict(y=GROUND_Y, scale=S, lean=10.0, head=-6.0, arm_f=30.0, elbow_f=30.0, arm_b=-30.0, elbow_b=30.0,
                leg_f=24.0, knee_f=-16.0, leg_b=-24.0, knee_b=-6.0, robe_swing=-10.0, tail_swing=-16.0)
    out = [ground_shadow(196.0, 66.0), ground_shadow(78.0, 60.0, opacity=0.12)]
    # Departure: a dissolving violet afterimage with ash flakes peeling off upward.
    out.append(ghost("pb_g", 0.32, **dict(base, x=78.0)))
    for i in range(22):
        ax = 60 + rng.uniform(0, 60) + i * 1.5
        ay = GROUND_Y - rng.uniform(20, 150)
        sz = rng.uniform(1.6, 4.0)
        a = rng.uniform(0, 180)
        col = INK if rng.random() < 0.5 else mix(VIOLET, INK, 0.3)
        out.append(el("rect", x=float(ax - sz), y=float(ay - sz * 0.6), width=float(sz * 2), height=float(sz * 1.2),
                      fill=col, opacity=float(rng.uniform(0.35, 0.8)),
                      transform="rotate(%s %s %s)" % (f(a), f(ax), f(ay))))
    # Dotted displacement path, arcing slightly, with a mist trail.
    path = sample_curve([(100.0, 210.0), (138.0, 196.0), (176.0, 206.0)], 9)
    for i, (px, py) in enumerate(path):
        out.append(el("circle", cx=float(px), cy=float(py), r=float(1.4 + i * 0.25), fill=INK, opacity=0.65))
    out.append(mist_puff(138.0, GROUND_Y - 8, 26.0, rng, color=mix(PAPER, VIOLET, 0.35), opacity=0.55))
    fig = Puppet(x=196.0, **base)
    out.append(fig.draw("pb"))
    # Arrival ring: a thin ellipse on the floor and a few motes.
    out.append(el("ellipse", cx=196.0, cy=GROUND_Y + 3.0, rx=40.0, ry=7.0, fill="none", stroke=INK,
                  stroke_width=1.4, opacity=0.6))
    out.append(spark_ring(196.0, GROUND_Y - 60, 46.0, rng, count=8, color=mix(VIOLET, PAPER, 0.2), opacity=0.6))
    return "".join(out)


def compose_cursor_blink(rng):
    """Adds a ground-point seal to the existing blink motif.

    Args:
        rng: random.Random used by the shared blink composition.

    Returns:
        str: SVG markup showing a cursor-selected arrival point.
    """
    # target_x / target_y: cursor destination mark centre in card artwork units.
    target_x = 241.0
    target_y = GROUND_Y - 42.0
    ground_point_y = GROUND_Y + 3.0
    out = [compose_blink(rng)]
    out.append(brush([(196.0, ground_point_y), (219.0, ground_point_y - 18.0),
                      (target_x, target_y + 7.0)], 2.4, rng, head=0.4, tail=0.2,
                     dry=0.35, opacity=0.72))
    out.append(el("ellipse", cx=target_x, cy=ground_point_y, rx=17.0, ry=5.0, fill="none",
                  stroke=INK, stroke_width=1.3, opacity=0.75))
    out.append(spark_ring(target_x, target_y, 22.0, rng, count=8,
                          color=mix(GOLD, PAPER, 0.12), opacity=0.8))
    out.append(el("circle", cx=target_x, cy=target_y, r=15.0,
                  fill=mix(PAPER, VIOLET, 0.24), stroke=INK, stroke_width=1.5, opacity=0.94))
    cross_path = "M%s,%s L%s,%s M%s,%s L%s,%s" % (
        f(target_x - 9.0), f(target_y - 9.0), f(target_x + 9.0), f(target_y + 9.0),
        f(target_x + 9.0), f(target_y - 9.0), f(target_x - 9.0), f(target_y + 9.0))
    out.append(el("path", d=cross_path, fill="none", stroke=INK, stroke_width=5.0,
                  stroke_linecap="round"))
    out.append(el("path", d=cross_path, fill="none", stroke=GOLD, stroke_width=2.7,
                  stroke_linecap="round"))
    return "".join(out)


def compose_jet_jump(rng):
    """
    Jet Jump (cost 2): the figure rises on a billowing plume of mist with a
    slight forward drift; the small contact shadow far below shows the height.

    Args:
        rng: random.Random for the plume.

    Returns:
        str: SVG markup.
    """
    pose = dict(x=150.0, y=GROUND_Y - 58.0, scale=S, lean=12.0, head=-18.0, arm_f=-35.0, elbow_f=50.0,
                arm_b=-55.0, elbow_b=35.0, leg_f=70.0, knee_f=-100.0, leg_b=10.0, knee_b=-70.0,
                robe_swing=14.0, robe_flare=1.2, tail_swing=30.0, sleeve_swing=-50.0, lantern_swing=4.0)
    fig = Puppet(**pose)
    out = [ground_shadow(138.0, 46.0, opacity=0.4)]
    # Plume: stacked puffs from the floor up to the feet, shrinking as they rise.
    for i in range(5):
        t = i / 4
        px = 132.0 + t * 14.0 + rng.uniform(-3, 3)
        py = GROUND_Y - 6 - t * 74.0
        out.append(mist_puff(px, py, 26.0 - t * 12.0, rng, color=mix(PAPER, VIOLET, 0.3 - t * 0.2),
                             opacity=0.7 - t * 0.15))
    # Vertical lift strokes.
    for dx in (-30.0, -14.0, 34.0, 50.0):
        x = 152.0 + dx
        out.append(brush([(x, GROUND_Y - 20), (x + 4, GROUND_Y - 120)], 3.0, rng, head=0.2, tail=0.7, dry=0.0,
                         opacity=0.55))
    out.append(fig.draw("pj"))
    out.append(spark_ring(fig.foot_b[0], fig.foot_b[1] + 8, 10.0, rng, count=7, opacity=0.8))
    return "".join(out)


def compose_dash_slash(rng):
    """
    Dash Punch (legacy id "dash_slash", cost 5): a long locked dash. The path
    itself is a heavy brush stroke with hits along it, ending in a strike.

    Args:
        rng: random.Random for the brush marks.

    Returns:
        str: SVG markup.
    """
    pose = dict(y=GROUND_Y, scale=S, hip_drop=6.0, lean=26.0, head=-18.0, arm_f=96.0, elbow_f=-4.0,
                arm_b=-50.0, elbow_b=70.0, leg_f=46.0, knee_f=-30.0, leg_b=-50.0, knee_b=10.0,
                robe_swing=-26.0, robe_flare=1.15, tail_swing=-50.0, sleeve_swing=60.0, lantern_swing=-28.0)
    out = [ground_shadow(196.0, 80.0)]
    path_y = GROUND_Y - 52
    out.append(brush([(ART[0] - 4, path_y + 6), (110.0, path_y + 2), (200.0, path_y)], 34.0, rng,
                     head=0.05, tail=0.0, dry=0.0, color=mix(INK, VIOLET, 0.35), opacity=0.35, samples=40))
    for i, (gx, op) in enumerate(((62.0, 0.14), (104.0, 0.22), (146.0, 0.32))):
        out.append(ghost("pdh_g%d" % i, op, **dict(pose, x=gx)))
    out.append(speed_lines(ART[0], 160.0, [path_y - 34, path_y - 18, path_y + 22, path_y + 40], rng,
                           width=2.0, opacity=0.6))
    # Hits along the path.
    for hx in (84.0, 128.0):
        out.append(ink_burst(hx, path_y - 4, 9.0, rng, spikes=7, opacity=0.85))
        out.append(spark_ring(hx, path_y - 4, 7.0, rng, count=5, opacity=0.7))
    fig = Puppet(x=188.0, **pose)
    out.append(fig.draw("pdh"))
    ix, iy = fig.hand_f[0] + 26, fig.hand_f[1]
    out.append(ink_burst(ix, iy, 26.0, rng, spikes=12, inner=0.4))
    out.append(ink_burst(ix, iy, 12.0, rng, color=mix(PAPER, GOLD, 0.55), spikes=8, inner=0.5))
    out.append(spark_ring(ix, iy, 20.0, rng, count=10))
    out.append(splatter(ix + 6, iy, 36.0, rng, count=16, size=2.8, direction=0.0, spread=120.0))
    return "".join(out)


def compose_airborne_slash(rng):
    """
    Aerial Slash (cost 4): a forward leap with a wide crescent arc stroke
    sweeping from above-behind to below-front; the shadow is left on the floor.

    Args:
        rng: random.Random for the brush marks.

    Returns:
        str: SVG markup.
    """
    pose = dict(x=134.0, y=GROUND_Y - 46.0, scale=S, lean=22.0, head=-16.0, arm_f=150.0, elbow_f=-6.0,
                arm_b=-40.0, elbow_b=40.0, leg_f=60.0, knee_f=-80.0, leg_b=-30.0, knee_b=-30.0,
                robe_swing=-20.0, robe_flare=1.2, tail_swing=-30.0, sleeve_swing=40.0, lantern_swing=-20.0)
    fig = Puppet(**pose)
    out = [ground_shadow(140.0, 52.0, opacity=0.35)]
    # Crescent: two arcs (outer heavy, inner thin) form a moon-shaped slash.
    outer = arc_points(150.0, 186.0, 92.0, 86.0, -150.0, 40.0, 14)
    out.append(brush(outer, 22.0, rng, head=0.25, tail=0.4, dry=0.9, opacity=0.85, samples=80))
    inner = arc_points(150.0, 190.0, 76.0, 70.0, -120.0, 20.0, 10)
    out.append(brush(inner, 5.0, rng, head=0.2, tail=0.6, dry=0.3, color=mix(INK, GOLD, 0.35), opacity=0.7))
    # Jump arc from the floor (dotted) showing the forward leap.
    out.append(el("path", d=smooth_d([(56.0, GROUND_Y), (86.0, 214.0), (126.0, 200.0)], closed=False), fill="none",
                  stroke=INK, stroke_width=1.6, stroke_dasharray="3 5", opacity=0.5, stroke_linecap="round"))
    out.append(mist_puff(58.0, GROUND_Y - 4, 13.0, rng, color=mix(PAPER, VIOLET, 0.3), opacity=0.7))
    out.append(fig.draw("pa"))
    tip = outer[-1]
    out.append(splatter(tip[0], tip[1], 32.0, rng, count=14, size=2.4, direction=60.0, spread=100.0))
    out.append(spark_ring(fig.hand_f[0], fig.hand_f[1], 9.0, rng, count=7))
    # A small chevron pointing down-forward hints the follow-up into Dive Slash.
    out.append(el("path", d=poly_d([(236.0, 262.0), (250.0, 274.0), (238.0, 284.0)], closed=False), fill="none",
                  stroke=INK, stroke_width=2.4, opacity=0.55, stroke_linecap="round", stroke_linejoin="round"))
    return "".join(out)


def compose_dive_slash(rng):
    """
    Dive Slash (cost 5): a steep diagonal dive ending in a ground shockwave;
    rings, cracks and a wide splash show the landing area damage.

    Args:
        rng: random.Random for the brush marks.

    Returns:
        str: SVG markup.
    """
    land_x = 186.0
    pose = dict(x=124.0, y=GROUND_Y - 22.0, scale=S, body_rot=108.0, lean=8.0, head=-6.0, arm_f=150.0,
                elbow_f=-14.0, arm_b=130.0, elbow_b=-10.0, leg_f=-20.0, knee_f=-30.0, leg_b=-36.0, knee_b=-20.0,
                robe_swing=30.0, robe_flare=0.9, tail_swing=40.0, sleeve_swing=-80.0, lantern_swing=0.0)
    fig = Puppet(**pose)
    out = []
    # Dive streaks from the top-left toward the landing point.
    for k, off in enumerate((-30.0, -12.0, 8.0, 26.0)):
        out.append(brush([(ART[0] + 10 + off, ART[1] + 6 - off * 0.3), (land_x - 50 + off, GROUND_Y - 70 - off * 0.3)],
                         2.6 if k % 2 else 4.2, rng, head=0.6, tail=0.4, dry=0.0, opacity=0.6))
    # Shockwave rings on the floor.
    for k, (rx, w, op) in enumerate(((36.0, 5.0, 0.9), (64.0, 3.4, 0.65), (92.0, 2.2, 0.45))):
        ring = arc_points(land_x, GROUND_Y + 6, rx, rx * 0.2, 0.0, 360.0, 36)
        out.append(brush(ring, w, rng, head=0.05, tail=0.1, dry=0.0, opacity=op, samples=80))
    # Ground cracks radiating from the landing point.
    cracks = []
    for _ in range(9):
        a = math.radians(rng.uniform(-10, 190))
        x, y = land_x, GROUND_Y + 6
        seg = [(x, y)]
        for step in range(3):
            x += math.cos(a) * rng.uniform(10, 18) + rng.uniform(-3, 3)
            y += math.sin(a) * rng.uniform(2, 4) * 0.8 + rng.uniform(-1, 1)
            seg.append((x, y))
        cracks.append(poly_d(seg, closed=False))
    out.append(el("path", d=" ".join(cracks), fill="none", stroke=INK, stroke_width=1.2, opacity=0.7))
    out.append(ink_burst(land_x, GROUND_Y - 2, 28.0, rng, spikes=13, inner=0.42))
    out.append(fig.draw("pv"))
    out.append(spark_ring(land_x, GROUND_Y - 4, 22.0, rng, count=12))
    out.append(splatter(land_x, GROUND_Y - 6, 66.0, rng, count=26, size=3.0, direction=-90.0, spread=170.0))
    for x in (land_x - 80, land_x + 66):
        out.append(mist_puff(x, GROUND_Y - 4, 14.0, rng, color=mix(PAPER, VIOLET, 0.3), opacity=0.7))
    return "".join(out)


# id -> (category, composition). Ids follow the greybox catalogue (../hks/card_catalog.gd).
CARDS = {
    "punch": ("attack", compose_punch),
    "slash": ("attack", compose_slash),
    "front_kick": ("attack", compose_front_kick),
    "sweep": ("attack", compose_sweep),
    "shot": ("attack", compose_shot),
    "charged_slash": ("attack", compose_charged_slash),
    "shield": ("defense", compose_shield),
    "roll": ("movement", compose_roll),
    "blink": ("movement", compose_blink),
    "cursor_blink": ("movement", compose_cursor_blink),
    "jet_jump": ("movement", compose_jet_jump),
    "dash_slash": ("hybrid", compose_dash_slash),
    "airborne_slash": ("hybrid", compose_airborne_slash),
    "dive_slash": ("hybrid", compose_dive_slash),
}


def seed_for(name):
    """
    Returns: a stable integer seed derived from a card id (same art every run).

    Args:
        name: card id or asset name.
    """
    return sum((i + 1) * ord(c) for i, c in enumerate(name)) * 7919


def cord_hole(rng, color):
    """
    Draws the talisman cord hole at the top centre with a short tied cord loop
    over the top edge, as if the talisman could be hung up.

    Args:
        rng: random.Random (unused; kept so every frame part takes the same inputs).
        color: cord colour.

    Returns:
        str: SVG markup.
    """
    cx, cy = 150.0, 24.0
    return "".join([
        el("circle", cx=cx, cy=cy, r=7.4, fill="none", stroke=INK, stroke_width=0.8, opacity=0.5),
        el("circle", cx=cx, cy=cy, r=5.0, fill=mix(PAPER, INK, 0.25)),
        el("circle", cx=cx, cy=cy, r=3.3, fill=INK),
        el("path", d="M%s,%s C%s,%s %s,%s %s,%s C%s,%s %s,%s %s,%s" % (
            f(cx - 2.2), f(cy - 1.0), f(cx - 9.0), f(cy - 9.0), f(cx - 5.0), f(cy - 17.5), f(cx), f(cy - 17.5),
            f(cx + 5.0), f(cy - 17.5), f(cx + 9.0), f(cy - 9.0), f(cx + 2.2), f(cy - 1.0)),
           fill="none", stroke=color, stroke_width=2.2, stroke_linecap="round"),
        el("ellipse", cx=cx, cy=cy - 15.5, rx=3.0, ry=2.2, fill=color),
    ])


def build_card(card_id):
    """
    Builds the complete SVG for one action card (art plus empty text areas).

    Args:
        card_id: key of CARDS.

    Returns:
        str: SVG document.
    """
    category, compose = CARDS[card_id]
    rng = random.Random(seed_for(card_id))
    outline = card_outline(rng)
    stock_defs, stock = paper_stock(rng, outline)
    bg_defs, bg = art_background(category, rng)
    win = art_window_outline()
    win_d = poly_d(win)
    defs = el("defs", stock_defs + bg_defs + el("clipPath", el("path", d=win_d), id="art_clip"))
    x0, y0, x1, y1 = ART
    tint = CATEGORY_TINT[category]
    out = [defs, stock]

    # Ink double border with ruyi cloud corners.
    out.append(el("path", d=poly_d(jitter_rect(13.0, 13.0, CARD_W - 26.0, CARD_H - 26.0, 10.0, rng, 0.35)),
                  fill="none", stroke=INK, stroke_width=2.0))
    out.append(el("rect", x=18.0, y=18.0, width=CARD_W - 36.0, height=CARD_H - 36.0, rx=7.0, fill="none",
                  stroke=INK, stroke_width=0.7, opacity=0.65))
    out.append(cord_hole(rng, mix(INK, GOLD, 0.35)))

    # Header ornament: brush rules running from the medallion to the emblem.
    out.append(brush([(70.0, 44.0), (122.0, 45.0)], 2.2, rng, head=0.2, tail=0.6, dry=0.3, opacity=0.8))
    out.append(brush([(230.0, 44.0), (178.0, 45.0)], 2.2, rng, head=0.2, tail=0.6, dry=0.3, opacity=0.8))
    out.append(cost_medallion(44.0, 44.0))
    out.append(category_emblem(category, 256.0, 44.0, rng))

    # Art window: soft drop shadow, painted screen, figure, vignette, then frame lines.
    out.append(el("path", d=win_d, fill=INK, opacity=0.25, transform="translate(1.5 2.5)"))
    art = bg + compose(rng) + art_vignette()
    out.append(el("g", art, clip_path="url(#art_clip)"))
    out.append(el("path", d=win_d, fill="none", stroke=INK, stroke_width=2.6, stroke_linejoin="round"))
    inner = [(x + (3.6 if x < 150 else -3.6), y + (3.6 if y < 196 else -3.6)) for x, y in win]
    out.append(el("path", d=poly_d(inner), fill="none", stroke=mix(GOLD, PAPER, 0.25), stroke_width=0.9,
                  opacity=0.85))
    for cx, cy, sx, sy in ((x0 - 2, y0 - 2, -1, -1), (x1 + 2, y0 - 2, 1, -1), (x0 - 2, y1 + 2, -1, 1),
                           (x1 + 2, y1 + 2, 1, 1)):
        out.append(cloud_corner(cx - 4 * sx, cy - 4 * sy, sx, sy, INK, 1.2))

    # Name plate (the UI prints the card name here).
    plate_y0, plate_y1 = 328.0, 362.0
    plate = [(40.0, plate_y0), (260.0, plate_y0), (270.0, (plate_y0 + plate_y1) / 2), (260.0, plate_y1),
             (40.0, plate_y1), (30.0, (plate_y0 + plate_y1) / 2)]
    out.append(el("path", d=poly_d(plate), fill=mix(PAPER, tint, 0.22)))
    out.append(el("path", d=poly_d(plate), fill="none", stroke=INK, stroke_width=1.4, stroke_linejoin="round"))
    out.append(el("path", d=poly_d([(44.0, plate_y0 + 3.5), (256.0, plate_y0 + 3.5)], closed=False) + " "
                  + poly_d([(44.0, plate_y1 - 3.5), (256.0, plate_y1 - 3.5)], closed=False),
                  stroke=INK, stroke_width=0.6, opacity=0.5))
    for ex in (30.0, 270.0):
        ey = (plate_y0 + plate_y1) / 2
        out.append(el("circle", cx=ex, cy=ey, r=2.4, fill=INK))

    # Rules area: a faint watermark of the category emblem behind the UI text.
    out.append(el("g", category_emblem(category, 0.0, 0.0, rng), opacity=0.07,
                  transform="translate(150 398) scale(2.6)"))
    # Faint fold line and a closing wave mark.
    out.append(el("path", d="M40,371 L260,371", stroke=INK, stroke_width=0.6, opacity=0.25,
                  stroke_dasharray="1 3"))
    wave = []
    for i in range(5):
        wx = 126.0 + i * 12.0
        wave.append("M%s,428 q3,-5 6,0 t6,0" % f(wx - 6))
    out.append(el("path", d=" ".join(wave), fill="none", stroke=INK, stroke_width=1.0, opacity=0.55,
                  stroke_linecap="round"))
    out.append(el("circle", cx=150.0, cy=420.0, r=1.4, fill=INK, opacity=0.6))
    return svg_doc("".join(out))


def build_back():
    """
    Builds the card back: ink-brown stock with a carved lattice, a lit lantern
    emblem in a wick-gold ring and ruyi corners. No cinnabar.

    Returns:
        str: SVG document.
    """
    rng = random.Random(seed_for("card_back"))
    outline = card_outline(rng)
    d = poly_d(outline)
    back_ink = mix(INK, VIOLET, 0.12)
    defs = el("defs", el("clipPath", el("path", d=d), id="card_clip")
              + el("radialGradient",
                   el("stop", offset="0", stop_color=mix(back_ink, GOLD, 0.25))
                   + el("stop", offset="0.6", stop_color=back_ink)
                   + el("stop", offset="1", stop_color=mix(INK, "#000000", 0.15)),
                   id="back_fill", gradientUnits="userSpaceOnUse", cx=150.0, cy=225.0, r=260.0)
              + el("radialGradient",
                   el("stop", offset="0", stop_color=GOLD, stop_opacity="0.5")
                   + el("stop", offset="1", stop_color=GOLD, stop_opacity="0"),
                   id="back_glow", gradientUnits="userSpaceOnUse", cx=150.0, cy=225.0, r=80.0))
    out = [defs, el("path", d=d, fill="url(#back_fill)")]
    lattice = []
    # Window lattice: a grid of carved squares with diagonal braces (paper-cut screen).
    for gx in range(30, 271, 24):
        for gy in range(30, 421, 24):
            lattice.append("M%s,%s h16 v16 h-16 Z" % (f(gx + 4), f(gy + 4)))
            lattice.append("M%s,%s l8,8 l-8,8 l-8,-8 Z" % (f(gx + 12), f(gy + 4)))
    out.append(el("g", el("path", d=" ".join(lattice), fill="none", stroke=mix(back_ink, PAPER, 0.18),
                          stroke_width=0.8), clip_path="url(#card_clip)", opacity=0.7))
    out.append(el("g", fibres(8, 8, CARD_W - 8, CARD_H - 8, rng, 300, PAPER, (0.03, 0.08)),
                  clip_path="url(#card_clip)"))
    out.append(el("path", d=poly_d(jitter_rect(13.0, 13.0, CARD_W - 26.0, CARD_H - 26.0, 10.0, rng, 0.35)),
                  fill="none", stroke=mix(GOLD, back_ink, 0.35), stroke_width=1.6))
    out.append(el("rect", x=18.0, y=18.0, width=CARD_W - 36.0, height=CARD_H - 36.0, rx=7.0, fill="none",
                  stroke=mix(GOLD, back_ink, 0.5), stroke_width=0.6))
    for cx, cy, sx, sy in ((26.0, 26.0, 1, 1), (274.0, 26.0, -1, 1), (26.0, 424.0, 1, -1), (274.0, 424.0, -1, -1)):
        out.append(cloud_corner(cx, cy, sx, sy, mix(GOLD, back_ink, 0.25), 1.6))
    # Central emblem: glow, solid medallion, double gold ring and a paper lantern.
    out.append(el("circle", cx=150.0, cy=225.0, r=80.0, fill="url(#back_glow)"))
    out.append(el("circle", cx=150.0, cy=225.0, r=54.0, fill=back_ink))
    out.append(el("circle", cx=150.0, cy=225.0, r=54.0, fill="none", stroke=GOLD, stroke_width=2.2))
    out.append(el("circle", cx=150.0, cy=225.0, r=47.0, fill="none", stroke=GOLD, stroke_width=0.8, opacity=0.7))
    for i in range(12):
        a = math.radians(i * 30)
        px, py = 150 + math.cos(a) * 60.0, 225 + math.sin(a) * 60.0
        out.append(el("circle", cx=float(px), cy=float(py), r=2.0, fill=GOLD, opacity=0.8))
    out.append(el("path", d="M150,186 L150,198", stroke=GOLD, stroke_width=1.4))
    out.append(el("rect", x=139.0, y=197.0, width=22.0, height=6.0, rx=2.0, fill=mix(GOLD, back_ink, 0.4)))
    out.append(el("ellipse", cx=150.0, cy=224.0, rx=19.0, ry=22.0, fill=GOLD))
    out.append(el("ellipse", cx=147.0, cy=221.0, rx=10.0, ry=14.0, fill=mix(GOLD, PAPER, 0.65)))
    out.append(el("path", d="M150,202 Q134,224 150,246 M150,202 Q166,224 150,246 M150,202 L150,246", fill="none",
                  stroke=mix(back_ink, GOLD, 0.4), stroke_width=1.0))
    out.append(el("rect", x=141.0, y=244.0, width=18.0, height=5.0, rx=2.0, fill=mix(GOLD, back_ink, 0.4)))
    out.append(el("path", d="M150,249 L146,264 L154,264 Z", fill=mix(GOLD, back_ink, 0.3)))
    out.append(el("path", d=d, fill="none", stroke=mix(INK, "#000000", 0.2), stroke_width=1.2))
    return svg_doc("".join(out))


def build_rare_overlay():
    """
    Builds the rare/upgraded overlay, drawn over any card: a cinnabar cord
    through the cord hole and a cinnabar seal stamp at the art window's
    lower-right corner. Everything else is transparent.

    Returns:
        str: SVG document of the same size as a card.
    """
    rng = random.Random(seed_for("rare_overlay"))
    out = [cord_hole(rng, CINNABAR)]
    # Seal stamp: rough-edged square with carved (paper-coloured) marks.
    sx, sy, s = 236.0, 280.0, 32.0
    edge = jitter_rect(sx, sy, s, s, 3.0, rng, amount=0.9, step=4.0)
    out.append(el("path", d=poly_d(edge), fill=CINNABAR, opacity=0.92))
    marks = ["M%s,%s h%s" % (f(sx + 7), f(sy + 9), f(18)),
             "M%s,%s v%s" % (f(sx + 16), f(sy + 9), f(15)),
             "M%s,%s h%s v%s" % (f(sx + 8), f(sy + 18), f(6), f(6)),
             "M%s,%s h%s v%s" % (f(sx + 24), f(sy + 18), f(-6), f(6)),
             "M%s,%s h%s" % (f(sx + 7), f(sy + 25), f(18))]
    out.append(el("path", d=" ".join(marks), fill="none", stroke=PAPER, stroke_width=2.0, stroke_linecap="square",
                  opacity=0.95))
    out.append(el("path", d=poly_d(jitter_rect(sx + 2.5, sy + 2.5, s - 5, s - 5, 2.0, rng, 0.5, 4.0)), fill="none",
                  stroke=PAPER, stroke_width=0.9, opacity=0.8))
    # Worn stamp: a few specks where the ink did not take.
    for _ in range(10):
        out.append(el("circle", cx=float(sx + rng.uniform(2, s - 2)), cy=float(sy + rng.uniform(2, s - 2)),
                      r=float(rng.uniform(0.4, 1.1)), fill=PAPER, opacity=0.7))
    return svg_doc("".join(out))


def main():
    """
    Writes every card, the back and the rare overlay to OUT_DIR.

    Side effects: creates OUT_DIR and overwrites the generated SVG files.
    """
    out_dir = os.path.normpath(OUT_DIR)
    os.makedirs(out_dir, exist_ok=True)
    files = {"card_%s.svg" % cid: build_card(cid) for cid in CARDS}
    files["card_back.svg"] = build_back()
    files["card_overlay_rare.svg"] = build_rare_overlay()
    for name, text in files.items():
        with open(os.path.join(out_dir, name), "w", encoding="utf-8") as fh:
            fh.write(text)
        print("wrote %s (%d KB)" % (name, len(text) // 1024))


if __name__ == "__main__":
    main()
