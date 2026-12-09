"""Shared SVG helpers for the Soul Guide card art generator.

Everything here is plain geometry and string building (Python standard library
only). The output avoids SVG filters and blend modes because Godot's SVG
renderer (ThorVG) ignores them; masks, clip paths, gradients and opacity are
supported and used instead.
"""

import math

# Paper Theatre palette (visual_style_guide.md), sRGB hex.
INK = "#332723"       # Night Ink Brown: silhouettes, contours, deep shadow
PAPER = "#E8DDC7"     # Aged Paper Gray: card stock, lit screen
CINNABAR = "#C85E46"  # rare accents only (wrist knot, rare/upgraded marks)
GOLD = "#E5AA61"      # Wick Gold: lantern light, impact sparks
CELADON = "#82958A"   # Celadon Gray-Green: defence, porcelain, water
VIOLET = "#81717A"    # Dusk Smoke Violet: distance, mist, movement trails


def _rgb(hex_color):
    """
    Converts "#RRGGBB" into a tuple of channel values.

    Args:
        hex_color: colour string such as "#332723".

    Returns:
        tuple[int, int, int]: red, green and blue in 0..255.
    """
    h = hex_color.lstrip("#")
    return int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)


def mix(a, b, t):
    """
    Linearly blends two palette colours (tints between palette entries).

    Args:
        a: start colour "#RRGGBB".
        b: end colour "#RRGGBB".
        t: blend factor, 0 returns a and 1 returns b.

    Returns:
        str: the blended colour as "#RRGGBB".
    """
    ra, ga, ba = _rgb(a)
    rb, gb, bb = _rgb(b)
    return "#%02X%02X%02X" % (round(ra + (rb - ra) * t), round(ga + (gb - ga) * t), round(ba + (bb - ba) * t))


def f(v):
    """
    Formats a number compactly for SVG attributes (two decimals, no "-0").

    Args:
        v: number to format.

    Returns:
        str: the formatted number.
    """
    s = ("%.2f" % v).rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def el(tag, content=None, **attrs):
    """
    Builds one SVG element string. Attribute names use "_" for "-".

    Args:
        tag: element name, e.g. "path".
        content: inner markup string, or None for a self-closing element.
        **attrs: attribute values; floats are formatted with f(), None is skipped.

    Returns:
        str: the element markup.
    """
    parts = []
    for key, value in attrs.items():
        if value is None:
            continue
        name = key.rstrip("_").replace("_", "-")
        parts.append('%s="%s"' % (name, f(value) if isinstance(value, float) else value))
    head = "<%s %s" % (tag, " ".join(parts)) if parts else "<" + tag
    return head + "/>" if content is None else "%s>%s</%s>" % (head, content, tag)


def poly_d(points, closed=True):
    """
    Builds straight-segment path data through the points.

    Args:
        points: list of (x, y) tuples.
        closed: whether to close the path with Z.

    Returns:
        str: SVG path data.
    """
    d = "M" + " L".join("%s,%s" % (f(x), f(y)) for x, y in points)
    return d + (" Z" if closed else "")


def smooth_d(points, closed=True, tension=1.0):
    """
    Builds a smooth Catmull-Rom curve through the points as cubic Beziers.

    Args:
        points: list of (x, y) control points the curve passes through.
        closed: True for a closed outline, False for an open curve.
        tension: 1.0 = standard Catmull-Rom; lower values give tighter corners.

    Returns:
        str: SVG path data.
    """
    n = len(points)
    # k: Catmull-Rom tangent factor converted to Bezier handle length.
    k = tension / 6.0
    segs = n if closed else n - 1
    d = "M%s,%s" % (f(points[0][0]), f(points[0][1]))
    for i in range(segs):
        p0 = points[(i - 1) % n] if closed or i > 0 else points[0]
        p1 = points[i % n]
        p2 = points[(i + 1) % n]
        p3 = points[(i + 2) % n] if closed or i + 2 < n else points[-1]
        c1 = (p1[0] + (p2[0] - p0[0]) * k, p1[1] + (p2[1] - p0[1]) * k)
        c2 = (p2[0] - (p3[0] - p1[0]) * k, p2[1] - (p3[1] - p1[1]) * k)
        d += " C%s,%s %s,%s %s,%s" % (f(c1[0]), f(c1[1]), f(c2[0]), f(c2[1]), f(p2[0]), f(p2[1]))
    return d + (" Z" if closed else "")


# ---------------------------------------------------------------------------
# 2D transforms (used to pose the shadow puppet in Python, so effect code can
# ask where a hand or foot ended up).
# ---------------------------------------------------------------------------

class Xf:
    """
    Affine 2D transform: x' = a*x + c*y + e, y' = b*x + d*y + f.

    Members:
        a, b, c, d: linear part (rotation, scale, mirror).
        e, f_: translation in SVG units.
    """

    def __init__(self, a=1.0, b=0.0, c=0.0, d=1.0, e=0.0, f_=0.0):
        """
        Creates the transform from its six matrix entries (identity by default).
        """
        self.a, self.b, self.c, self.d, self.e, self.f_ = a, b, c, d, e, f_

    def __mul__(self, o):
        """
        Composes transforms: (self * o) applies o first, then self.

        Args:
            o: the inner transform.

        Returns:
            Xf: the composed transform.
        """
        return Xf(self.a * o.a + self.c * o.b, self.b * o.a + self.d * o.b,
                  self.a * o.c + self.c * o.d, self.b * o.c + self.d * o.d,
                  self.a * o.e + self.c * o.f_ + self.e, self.b * o.e + self.d * o.f_ + self.f_)

    def pt(self, p):
        """
        Transforms one point.

        Args:
            p: (x, y) tuple.

        Returns:
            tuple: the transformed (x, y).
        """
        return (self.a * p[0] + self.c * p[1] + self.e, self.b * p[0] + self.d * p[1] + self.f_)

    def pts(self, ps):
        """
        Transforms a list of points.

        Args:
            ps: list of (x, y) tuples.

        Returns:
            list: transformed points.
        """
        return [self.pt(p) for p in ps]


def tr(x, y):
    """
    Returns: Xf translating by (x, y).
    """
    return Xf(e=x, f_=y)


def rot(deg):
    """
    Returns: Xf rotating by deg degrees (positive = clockwise on screen, since SVG y points down).
    """
    r = math.radians(deg)
    return Xf(math.cos(r), math.sin(r), -math.sin(r), math.cos(r))


def scl(sx, sy=None):
    """
    Returns: Xf scaling by sx horizontally and sy (default sx) vertically.
    """
    return Xf(sx, 0.0, 0.0, sx if sy is None else sy)


# ---------------------------------------------------------------------------
# Curve sampling
# ---------------------------------------------------------------------------

def sample_curve(points, count):
    """
    Samples an open Catmull-Rom curve through the control points.

    Args:
        points: list of (x, y) control points (at least 2).
        count: number of samples to return (>= 2).

    Returns:
        list: count (x, y) points evenly spaced in curve parameter.
    """
    if len(points) == 2:
        (x0, y0), (x1, y1) = points
        return [(x0 + (x1 - x0) * i / (count - 1), y0 + (y1 - y0) * i / (count - 1)) for i in range(count)]
    n = len(points)
    out = []
    for i in range(count):
        # u: global parameter; seg: segment index; t: local parameter in the segment.
        u = i / (count - 1) * (n - 1)
        seg = min(int(u), n - 2)
        t = u - seg
        p0 = points[max(seg - 1, 0)]
        p1, p2 = points[seg], points[seg + 1]
        p3 = points[min(seg + 2, n - 1)]
        t2, t3 = t * t, t * t * t
        out.append(tuple(0.5 * (2 * p1[k] + (-p0[k] + p2[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2
                                + (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t3) for k in range(2)))
    return out


def _normals(samples):
    """
    Computes unit normals (left of travel direction) for a sampled polyline.

    Args:
        samples: list of (x, y) points.

    Returns:
        list: one (nx, ny) unit vector per sample.
    """
    out = []
    for i in range(len(samples)):
        a = samples[max(i - 1, 0)]
        b = samples[min(i + 1, len(samples) - 1)]
        dx, dy = b[0] - a[0], b[1] - a[1]
        ln = math.hypot(dx, dy) or 1.0
        out.append((-dy / ln, dx / ln))
    return out


# ---------------------------------------------------------------------------
# Ink brush marks
# ---------------------------------------------------------------------------

def brush(points, width, rng, color=INK, opacity=1.0, head=0.18, tail=0.55, dry=0.5,
          wobble=0.12, samples=48):
    """
    Draws a tapered ink brush stroke along a curve, with a dry-brush tail.

    The stroke body is one filled outline whose width follows a press-and-lift
    profile. With dry > 0 the last part splits into thin bristle streaks of
    random length, which reads as a fast brush running out of ink.

    Args:
        points: control points of the stroke centre line, start to end.
        width: maximum stroke width in SVG units.
        rng: random.Random used for the bristle and edge variation.
        color: fill colour.
        opacity: overall opacity.
        head: fraction of the length used to press the brush down (0..1).
        tail: fraction of the length over which the brush lifts (0..1).
        dry: 0 = clean tail, 1 = heavily split tail.
        wobble: edge irregularity as a fraction of the width.
        samples: number of centre-line samples.

    Returns:
        str: SVG markup (a <g> with the body and bristles).
    """
    cs = sample_curve(points, samples)
    ns = _normals(cs)
    # phase_*: random phases of the low-frequency edge wobble on each side.
    phase_l, phase_r = rng.uniform(0, 6.3), rng.uniform(0, 6.3)

    def profile(t):
        """Width factor (0..1) at curve parameter t: press in, hold, lift out."""
        if t < head:
            return math.sin(t / head * math.pi / 2) ** 0.7
        lift_start = 1.0 - tail
        if t > lift_start:
            return max(1.0 - (t - lift_start) / tail, 0.0) ** 0.8
        return 1.0

    # body_end: parameter where the solid body stops and bristles take over.
    body_end = 1.0 - dry * tail * 0.75
    body_n = max(int(samples * body_end), 2)
    left, right = [], []
    for i in range(body_n):
        t = i / (samples - 1)
        w = width * 0.5 * profile(t)
        wl = w * (1 + wobble * math.sin(t * 9 + phase_l))
        wr = w * (1 + wobble * math.sin(t * 7 + phase_r))
        left.append((cs[i][0] + ns[i][0] * wl, cs[i][1] + ns[i][1] * wl))
        right.append((cs[i][0] - ns[i][0] * wr, cs[i][1] - ns[i][1] * wr))
    if dry < 0.05:
        # Close with the exact tip so a clean stroke ends in a point.
        left.append(cs[-1])
    body = el("path", d=poly_d(left + right[::-1]), fill=color)

    bristles = []
    if dry >= 0.05:
        count = 4 + int(dry * 6)
        for b in range(count):
            # off: bristle position across the width (-1..1); end: where it runs dry.
            off = -0.85 + 1.7 * (b + rng.uniform(0.2, 0.8)) / count
            end = rng.uniform(body_end + (1 - body_end) * 0.35, 1.0)
            start = body_end - 0.08
            pts_l, pts_r = [], []
            i0, i1 = int(start * (samples - 1)), max(int(end * (samples - 1)), int(start * (samples - 1)) + 2)
            for i in range(i0, min(i1, samples - 1) + 1):
                t = i / (samples - 1)
                w = width * 0.5 * profile(t)
                # thin: bristle half-width shrinking toward its own end.
                thin = width * (0.55 / count) * max(1 - (t - start) / max(end - start, 0.01), 0.05)
                c = (cs[i][0] + ns[i][0] * w * off, cs[i][1] + ns[i][1] * w * off)
                pts_l.append((c[0] + ns[i][0] * thin, c[1] + ns[i][1] * thin))
                pts_r.append((c[0] - ns[i][0] * thin, c[1] - ns[i][1] * thin))
            if len(pts_l) >= 2:
                bristles.append(el("path", d=poly_d(pts_l + pts_r[::-1]), fill=color))
    return el("g", body + "".join(bristles), opacity=opacity if opacity < 1 else None)


def splatter(cx, cy, radius, rng, color=INK, count=14, size=2.6, direction=None, spread=180.0, opacity=1.0):
    """
    Scatters ink droplets around a point, elongated away from the centre.

    Args:
        cx, cy: centre of the splash.
        radius: typical throw distance of the droplets.
        rng: random.Random for placement.
        color: droplet colour.
        count: number of droplets.
        size: typical droplet radius.
        direction: preferred throw angle in degrees (0 = right), or None for all round.
        spread: angular spread around direction, in degrees.
        opacity: overall opacity.

    Returns:
        str: SVG markup for the droplets.
    """
    out = []
    for _ in range(count):
        if direction is None:
            ang = rng.uniform(0, 360)
        else:
            ang = direction + rng.uniform(-spread / 2, spread / 2)
        # dist: throw distance; r: droplet radius (far droplets are smaller).
        dist = radius * rng.uniform(0.35, 1.15)
        r = size * rng.uniform(0.35, 1.0) * (1.25 - dist / (radius * 1.4))
        r = max(r, 0.5)
        x = cx + math.cos(math.radians(ang)) * dist
        y = cy + math.sin(math.radians(ang)) * dist
        stretch = rng.uniform(1.0, 2.4)
        out.append(el("ellipse", cx=float(x), cy=float(y), rx=float(r * stretch), ry=float(r),
                      transform="rotate(%s %s %s)" % (f(ang), f(x), f(y)), fill=color))
        if rng.random() < 0.35:
            # A tiny satellite droplet further out along the same line.
            x2 = cx + math.cos(math.radians(ang)) * dist * 1.25
            y2 = cy + math.sin(math.radians(ang)) * dist * 1.25
            out.append(el("circle", cx=float(x2), cy=float(y2), r=float(max(r * 0.4, 0.4)), fill=color))
    return el("g", "".join(out), opacity=opacity if opacity < 1 else None)


def ink_burst(cx, cy, radius, rng, color=INK, spikes=11, inner=0.45, opacity=1.0, angle_offset=0.0):
    """
    Draws an irregular star-shaped ink impact blot.

    Args:
        cx, cy: centre of the impact.
        radius: outer spike length.
        rng: random.Random for spike variation.
        color: fill colour.
        spikes: number of spikes.
        inner: valley radius as a fraction of radius.
        opacity: overall opacity.
        angle_offset: rotation of the spike pattern, in degrees.

    Returns:
        str: SVG path markup.
    """
    pts = []
    for i in range(spikes * 2):
        ang = math.radians(angle_offset + i * 180.0 / spikes + rng.uniform(-6, 6))
        r = radius * (rng.uniform(0.7, 1.15) if i % 2 == 0 else inner * rng.uniform(0.8, 1.2))
        pts.append((cx + math.cos(ang) * r, cy + math.sin(ang) * r))
    return el("path", d=smooth_d(pts, tension=0.45), fill=color, opacity=opacity if opacity < 1 else None)


def fibres(x0, y0, x1, y1, rng, count, color, opacity_range=(0.04, 0.12), length=(3.0, 11.0), width=0.5):
    """
    Scatters short curved paper fibres over a rectangle (filter-free paper grain).

    Args:
        x0, y0, x1, y1: rectangle bounds.
        rng: random.Random for placement.
        count: number of fibres.
        color: stroke colour.
        opacity_range: (min, max) per-fibre opacity; keep low so silhouettes stay clean.
        length: (min, max) fibre length.
        width: stroke width.

    Returns:
        str: SVG markup for the fibres.
    """
    out = []
    for _ in range(count):
        x, y = rng.uniform(x0, x1), rng.uniform(y0, y1)
        ang = rng.uniform(0, math.pi)
        ln = rng.uniform(*length)
        bend = rng.uniform(-0.3, 0.3) * ln
        ex, ey = x + math.cos(ang) * ln, y + math.sin(ang) * ln
        mx = (x + ex) / 2 - math.sin(ang) * bend
        my = (y + ey) / 2 + math.cos(ang) * bend
        out.append('<path d="M%s,%s Q%s,%s %s,%s" stroke-opacity="%s"/>'
                   % (f(x), f(y), f(mx), f(my), f(ex), f(ey), f(rng.uniform(*opacity_range))))
    return el("g", "".join(out), fill="none", stroke=color, stroke_width=float(width), stroke_linecap="round")


def blotches(x0, y0, x1, y1, rng, count, color, opacity_range=(0.025, 0.06), size=(12.0, 40.0)):
    """
    Adds broad, faint tonal patches (aged-paper unevenness).

    Args:
        x0, y0, x1, y1: rectangle bounds for the patch centres.
        rng: random.Random for placement.
        count: number of patches.
        color: patch colour.
        opacity_range: (min, max) opacity per patch.
        size: (min, max) patch radius.

    Returns:
        str: SVG markup for the patches.
    """
    out = []
    for _ in range(count):
        cx, cy = rng.uniform(x0, x1), rng.uniform(y0, y1)
        r = rng.uniform(*size)
        pts = []
        for i in range(9):
            a = i / 9 * math.tau
            rr = r * rng.uniform(0.7, 1.2)
            pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr * rng.uniform(0.6, 1.0)))
        out.append(el("path", d=smooth_d(pts), fill=color, opacity=float(rng.uniform(*opacity_range))))
    return "".join(out)


def jitter_rect(x, y, w, h, r, rng, amount=0.8, step=9.0):
    """
    Outline of a rounded rectangle with a slightly hand-cut, irregular edge.

    Args:
        x, y, w, h: rectangle bounds.
        r: corner radius.
        rng: random.Random for the edge jitter.
        amount: maximum inward/outward jitter of edge points.
        step: spacing of edge points along straight sides.

    Returns:
        list: closed outline points, clockwise from the top-left corner.
    """
    pts = []

    def side(ax, ay, bx, by):
        """Adds jittered points along one straight side (excluding the end)."""
        ln = math.hypot(bx - ax, by - ay)
        n = max(int(ln / step), 1)
        nx, ny = (by - ay) / ln, -(bx - ax) / ln
        for i in range(n):
            t = i / n
            j = rng.uniform(-amount, amount)
            pts.append((ax + (bx - ax) * t + nx * j, ay + (by - ay) * t + ny * j))

    def corner(cx, cy, a0):
        """Adds points along a quarter-circle corner starting at angle a0 (degrees)."""
        for i in range(4):
            a = math.radians(a0 + i * 22.5)
            rr = r + rng.uniform(-amount, amount) * 0.5
            pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))

    side(x + r, y, x + w - r, y)
    corner(x + w - r, y + r, -90)
    side(x + w, y + r, x + w, y + h - r)
    corner(x + w - r, y + h - r, 0)
    side(x + w - r, y + h, x + r, y + h)
    corner(x + r, y + h - r, 90)
    side(x, y + h - r, x, y + r)
    corner(x + r, y + r, 180)
    return pts
