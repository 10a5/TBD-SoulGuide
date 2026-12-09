"""Generate the Soul Guide ghost enemy concept sheet and source panels.

The drawings use the project's paper-theatre palette and deliberately broad silhouettes so
that each enemy remains readable at the gameplay camera scale.
"""

from __future__ import annotations

from html import escape
from pathlib import Path

OUT_DIR = Path("assets/enemies/concepts")
SHEET_PATH = Path("assets/enemies/enemy_emotion_concept_sheet.svg")

INK = "#332723"
PAPER = "#E8DDC7"
CINNABAR = "#C85E46"
GOLD = "#E5AA61"
CELADON = "#82958A"
VIOLET = "#81717A"
SMOKE = "#B7A8A3"

ENEMIES = [
    {
        "id": "sorrow", "emotion": "悲伤", "name": "Sorrow", "role": "RANGED",
        "ability": "Tearfall · hit slows 35% / 2 s", "body": CELADON,
        "head": "drooping hood", "prop": "tear basin", "accent": "tear",
    },
    {
        "id": "envy", "emotion": "嫉妒", "name": "Envy", "role": "MELEE",
        "ability": "Nearness Lunge · attacks inside 2.2 m", "body": VIOLET,
        "head": "split crest", "prop": "jade eye", "accent": "eye",
    },
    {
        "id": "wrath", "emotion": "愤怒", "name": "Wrath", "role": "MELEE",
        "ability": "Cinder Slam · knockback on impact", "body": CINNABAR,
        "head": "broken brow", "prop": "cracked censer", "accent": "crack",
    },
    {
        "id": "fear", "emotion": "恐惧", "name": "Fear", "role": "RANGED",
        "ability": "Flinch Dart · retreats after firing", "body": SMOKE,
        "head": "paper ears", "prop": "hollow bell", "accent": "bell",
    },
    {
        "id": "greed", "emotion": "贪婪", "name": "Greed", "role": "MELEE",
        "ability": "Tithe Bite · steals 1 energy on hit", "body": GOLD,
        "head": "coin hood", "prop": "coin chain", "accent": "coin",
    },
    {
        "id": "shame", "emotion": "羞耻", "name": "Shame", "role": "RANGED",
        "ability": "Veil Shard · hidden wind-up", "body": VIOLET,
        "head": "folded veil", "prop": "paper mirror", "accent": "mirror",
    },
    {
        "id": "pride", "emotion": "傲慢", "name": "Pride", "role": "MELEE",
        "ability": "Raised Guard · counter after a block", "body": PAPER,
        "head": "high crown", "prop": "upright fan", "accent": "crown",
    },
    {
        "id": "loneliness", "emotion": "孤独", "name": "Loneliness", "role": "RANGED",
        "ability": "Tether Hymn · movement pulls the thread", "body": CELADON,
        "head": "single tassel", "prop": "empty lantern", "accent": "tether",
    },
    {
        "id": "desire", "emotion": "欲望", "name": "Desire", "role": "MELEE",
        "ability": "Cinnabar Pull · drags the player close", "body": CINNABAR,
        "head": "ribbon crown", "prop": "thread knot", "accent": "thread",
    },
    {
        "id": "numbness", "emotion": "麻木", "name": "Numbness", "role": "RANGED",
        "ability": "Stillwater Pulse · slows card refill", "body": SMOKE,
        "head": "sealed hood", "prop": "porcelain weight", "accent": "pulse",
    },
]


def esc(value: str) -> str:
    """Escape text for safe insertion into SVG markup."""
    return escape(value, quote=True)


def text(x: float, y: float, value: str, size: int, fill: str = INK, weight: str = "400") -> str:
    """Create a compact SVG text element using the concept sheet typography."""
    return f'<text x="{x}" y="{y}" font-family="Arial, sans-serif" font-size="{size}px" font-weight="{weight}" fill="{fill}">{esc(value)}</text>'


def ghost_body(cx: float, top: float, scale: float, fill: str, variant: int) -> str:
    """Draw one broad ghost silhouette with a variant-specific hem and shoulder shape."""
    w = 92 * scale
    h = 170 * scale
    left = cx - w / 2
    right = cx + w / 2
    hem = top + h
    shoulders = top + 62 * scale
    if variant % 3 == 0:
        hem_path = f"Q {cx + 35*scale} {hem - 22*scale} {right + 22*scale} {hem} Q {cx + 35*scale} {hem - 22*scale} {cx + 12*scale} {hem - 5*scale} Q {cx} {hem + 16*scale} {cx - 12*scale} {hem - 5*scale} Q {cx - 35*scale} {hem - 22*scale} {left - 22*scale} {hem}"
    elif variant % 3 == 1:
        hem_path = f"Q {cx + 25*scale} {hem - 31*scale} {right + 15*scale} {hem} Q {cx + 25*scale} {hem - 31*scale} {cx + 9*scale} {hem - 9*scale} Q {cx} {hem + 9*scale} {cx - 5*scale} {hem - 8*scale} Q {cx - 28*scale} {hem - 30*scale} {left - 12*scale} {hem}"
    else:
        hem_path = f"Q {cx + 20*scale} {hem - 12*scale} {right + 28*scale} {hem} Q {cx + 20*scale} {hem - 12*scale} {cx + 9*scale} {hem - 3*scale} Q {cx} {hem + 23*scale} {cx - 9*scale} {hem - 3*scale} Q {cx - 20*scale} {hem - 12*scale} {left - 28*scale} {hem}"
    return (
        f'<path d="M {cx-38*scale} {top+18*scale} Q {cx} {top-10*scale} {cx+38*scale} {top+18*scale} '
        f'L {right} {shoulders} Q {right+20*scale} {top+78*scale} {right+11*scale} {top+108*scale} '
        f'L {right+3*scale} {hem} {hem_path} L {left-3*scale} {hem} L {left-11*scale} {top+108*scale} '
        f'Q {left-20*scale} {top+78*scale} {left} {shoulders} Z" fill="{fill}" opacity="0.88" stroke="{INK}" stroke-width="4" stroke-linejoin="round"/>'
        f'<ellipse cx="{cx}" cy="{top+26*scale}" rx="{31*scale}" ry="{25*scale}" fill="{fill}" stroke="{INK}" stroke-width="4"/>'
        f'<path d="M {cx-24*scale} {top+31*scale} Q {cx} {top+21*scale} {cx+24*scale} {top+31*scale}" fill="none" stroke="{INK}" stroke-width="3" stroke-linecap="round" opacity="0.7"/>'
    )


def ghost_headwear(cx: float, top: float, scale: float, variant: int, accent: str) -> str:
    """Add asymmetrical headwear so emotion silhouettes remain distinct without facial detail."""
    if variant == 0:
        return f'<path d="M {cx-37*scale} {top+10*scale} Q {cx-60*scale} {top+20*scale} {cx-49*scale} {top+50*scale} Q {cx-37*scale} {top+41*scale} {cx-24*scale} {top+38*scale}" fill="{VIOLET}" stroke="{INK}" stroke-width="4"/>'
    if variant == 1:
        return f'<path d="M {cx-40*scale} {top+10*scale} L {cx-6*scale} {top-20*scale} L {cx+2*scale} {top+8*scale} L {cx+31*scale} {top-15*scale} L {cx+40*scale} {top+17*scale}" fill="{CELADON}" stroke="{INK}" stroke-width="4"/>'
    if variant == 2:
        return f'<path d="M {cx-38*scale} {top+9*scale} Q {cx} {top-31*scale} {cx+38*scale} {top+9*scale} L {cx+29*scale} {top+29*scale} L {cx-30*scale} {top+29*scale} Z" fill="{CINNABAR}" stroke="{INK}" stroke-width="4"/>'
    if variant == 3:
        return f'<path d="M {cx-30*scale} {top+12*scale} L {cx-56*scale} {top-7*scale} L {cx-46*scale} {top+30*scale} L {cx+46*scale} {top+30*scale} L {cx+55*scale} {top-7*scale} L {cx+30*scale} {top+12*scale}" fill="{PAPER}" stroke="{INK}" stroke-width="4"/>'
    if variant == 4:
        return f'<circle cx="{cx-20*scale}" cy="{top+8*scale}" r="{17*scale}" fill="{GOLD}" stroke="{INK}" stroke-width="4"/><circle cx="{cx+22*scale}" cy="{top+12*scale}" r="{13*scale}" fill="{GOLD}" stroke="{INK}" stroke-width="4"/>'
    if variant == 5:
        return f'<path d="M {cx-38*scale} {top+4*scale} Q {cx} {top+52*scale} {cx+38*scale} {top+4*scale} L {cx+30*scale} {top+48*scale} Q {cx} {top+68*scale} {cx-30*scale} {top+48*scale} Z" fill="{VIOLET}" opacity="0.9" stroke="{INK}" stroke-width="4"/>'
    if variant == 6:
        return f'<path d="M {cx-12*scale} {top+2*scale} L {cx-12*scale} {top-27*scale} L {cx+12*scale} {top-27*scale} L {cx+12*scale} {top+2*scale} M {cx-38*scale} {top+10*scale} Q {cx} {top-17*scale} {cx+38*scale} {top+10*scale}" fill="{GOLD}" stroke="{INK}" stroke-width="4"/>'
    if variant == 7:
        return f'<path d="M {cx+12*scale} {top-4*scale} Q {cx+56*scale} {top+22*scale} {cx+20*scale} {top+41*scale}" fill="none" stroke="{GOLD}" stroke-width="8" stroke-linecap="round"/><circle cx="{cx+20*scale}" cy="{top+41*scale}" r="{6*scale}" fill="{CINNABAR}" stroke="{INK}" stroke-width="3"/>'
    if variant == 8:
        return f'<path d="M {cx-42*scale} {top+5*scale} Q {cx} {top-28*scale} {cx+42*scale} {top+5*scale} M {cx-34*scale} {top+8*scale} Q {cx} {top+41*scale} {cx+34*scale} {top+8*scale}" fill="none" stroke="{CINNABAR}" stroke-width="7" stroke-linecap="round"/>'
    return f'<path d="M {cx-35*scale} {top+11*scale} Q {cx} {top-13*scale} {cx+35*scale} {top+11*scale} L {cx+25*scale} {top+25*scale} L {cx-25*scale} {top+25*scale} Z" fill="{SMOKE}" stroke="{INK}" stroke-width="4"/>'


def ghost_prop(cx: float, top: float, scale: float, variant: int) -> str:
    """Draw a carried object that communicates the enemy's emotion and attack role."""
    x = cx + 72 * scale
    y = top + 100 * scale
    if variant == 0:
        return f'<path d="M {x} {y} q 20 14 0 28 q -20 -14 0 -28 M {x+7*scale} {y+28*scale} q -4 22 7 35" fill="none" stroke="{CELADON}" stroke-width="7"/><circle cx="{x}" cy="{y+13*scale}" r="{5*scale}" fill="{PAPER}" stroke="{INK}" stroke-width="3"/>'
    if variant == 1:
        return f'<path d="M {x-17*scale} {y+15*scale} L {x} {y} L {x+17*scale} {y+15*scale} L {x} {y+30*scale} Z" fill="{CELADON}" stroke="{INK}" stroke-width="4"/><circle cx="{x}" cy="{y+15*scale}" r="{6*scale}" fill="{GOLD}"/>'
    if variant == 2:
        return f'<path d="M {x-16*scale} {y+10*scale} L {x+16*scale} {y+10*scale} L {x+12*scale} {y+34*scale} L {x-12*scale} {y+34*scale} Z" fill="{GOLD}" stroke="{INK}" stroke-width="4"/><path d="M {x-9*scale} {y+10*scale} L {x+3*scale} {y+22*scale} L {x-4*scale} {y+33*scale}" fill="none" stroke="{CINNABAR}" stroke-width="4"/>'
    if variant == 3:
        return f'<path d="M {x-14*scale} {y+5*scale} Q {x} {y-9*scale} {x+14*scale} {y+5*scale} L {x+11*scale} {y+31*scale} L {x-11*scale} {y+31*scale} Z" fill="{SMOKE}" stroke="{INK}" stroke-width="4"/><path d="M {x} {y-1*scale} L {x} {y-13*scale}" stroke="{INK}" stroke-width="4"/>'
    if variant == 4:
        return ''.join(f'<circle cx="{x + i*22*scale}" cy="{y + (i%2)*22*scale}" r="{10*scale}" fill="{GOLD}" stroke="{INK}" stroke-width="3"/>' for i in range(3))
    if variant == 5:
        return f'<path d="M {x-20*scale} {y-6*scale} L {x+22*scale} {y-6*scale} L {x+18*scale} {y+35*scale} L {x-16*scale} {y+35*scale} Z" fill="{PAPER}" stroke="{INK}" stroke-width="4"/><path d="M {x-11*scale} {y+1*scale} L {x+12*scale} {y+28*scale} M {x+13*scale} {y+1*scale} L {x-11*scale} {y+28*scale}" stroke="{VIOLET}" stroke-width="3"/>'
    if variant == 6:
        return f'<path d="M {x-24*scale} {y+4*scale} Q {x} {y-12*scale} {x+24*scale} {y+4*scale} L {x+17*scale} {y+36*scale} L {x-17*scale} {y+36*scale} Z" fill="{PAPER}" stroke="{INK}" stroke-width="4"/><path d="M {x} {y+36*scale} L {x} {y+52*scale}" stroke="{GOLD}" stroke-width="4"/>'
    if variant == 7:
        return f'<path d="M {x-14*scale} {y} Q {x+14*scale} {y} {x+14*scale} {y+20*scale} L {x+10*scale} {y+35*scale} L {x-10*scale} {y+35*scale} L {x-14*scale} {y+20*scale} Z" fill="{GOLD}" stroke="{INK}" stroke-width="4"/><path d="M {x+10*scale} {y+18*scale} C {x+40*scale} {y+16*scale} {x+46*scale} {y+42*scale} {x+70*scale} {y+36*scale}" fill="none" stroke="{CELADON}" stroke-width="4" stroke-dasharray="5 5"/>'
    if variant == 8:
        return f'<path d="M {x} {y-5*scale} C {x-26*scale} {y+15*scale} {x+26*scale} {y+15*scale} {x} {y+35*scale} C {x-26*scale} {y+15*scale} {x+26*scale} {y+15*scale} {x} {y-5*scale}" fill="none" stroke="{CINNABAR}" stroke-width="6"/>'
    return f'<ellipse cx="{x}" cy="{y+18*scale}" rx="{22*scale}" ry="{12*scale}" fill="{PAPER}" stroke="{INK}" stroke-width="4"/><path d="M {x-14*scale} {y+18*scale} L {x+14*scale} {y+18*scale}" stroke="{SMOKE}" stroke-width="3"/>'


def attack_marks(x: float, y: float, scale: float, variant: int) -> str:
    """Add restrained motion or telegraph marks that explain how the ability reads in play."""
    if variant % 2 == 0:
        return f'<path d="M {x+92*scale} {y} q 34 -18 68 0 M {x+97*scale} {y+17*scale} q 30 -12 58 0" fill="none" stroke="{GOLD}" stroke-width="4" stroke-linecap="round" opacity="0.85"/>'
    return f'<path d="M {x-105*scale} {y+8*scale} q -34 -14 -66 0 M {x-98*scale} {y+25*scale} q -28 -9 -54 0" fill="none" stroke="{VIOLET}" stroke-width="4" stroke-linecap="round" opacity="0.75"/>'


def panel(enemy: dict, width: int = 620, height: int = 760) -> str:
    """Create one portrait concept panel with silhouette, props, role and ability callout."""
    idx = ENEMIES.index(enemy)
    fill = PAPER if idx == 6 else "#D4C7B9"
    cx = width / 2
    top = 175
    scale = 1.25
    return (
        f'<rect x="12" y="12" width="{width-24}" height="{height-24}" rx="26" fill="{fill}" stroke="{INK}" stroke-width="6"/>'
        f'<path d="M 42 126 H {width-42}" stroke="{GOLD}" stroke-width="3" opacity="0.9"/>'
        f'{text(42, 72, enemy["name"].upper(), 30, INK, "700")}'
        f'{text(42, 108, enemy["emotion"], 23, VIOLET, "700")}'
        f'<rect x="{width-175}" y="42" width="125" height="38" rx="19" fill="{CELADON if enemy["role"] == "RANGED" else CINNABAR}" stroke="{INK}" stroke-width="3"/>'
        f'{text(width-154, 69, enemy["role"], 17, PAPER, "700")}'
        f'<ellipse cx="{cx}" cy="568" rx="144" ry="22" fill="{INK}" opacity="0.16"/>'
        f'{ghost_body(cx, top, scale, enemy["body"], idx)}'
        f'{ghost_headwear(cx, top, scale, idx, enemy["accent"])}'
        f'{ghost_prop(cx, top, scale, idx)}'
        f'{attack_marks(cx, top+110*scale, scale, idx)}'
        f'<path d="M 42 610 H {width-42}" stroke="{INK}" stroke-width="2" opacity="0.35"/>'
        f'{text(42, 655, enemy["ability"], 19, INK, "700")}'
        f'{text(42, 698, "wind-up → active → recovery", 17, VIOLET, "400")}'
        f'{text(42, 731, "broad silhouette / paper-toon read", 14, INK, "400")}'
    )


def write_svg(path: Path, body: str, width: int, height: int) -> None:
    """Write a complete SVG document with the project's palette and a warm paper backdrop."""
    svg = f'''<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">
<rect width="{width}" height="{height}" fill="{INK}"/>
<path d="M0 0H{width}V{height}H0Z" fill="{VIOLET}" opacity="0.16"/>
{body}
</svg>
'''
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(svg, encoding="utf-8")


def make_outputs() -> None:
    """Generate ten source panels and one presentation sheet for art review."""
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for enemy in ENEMIES:
        write_svg(OUT_DIR / f'enemy_{enemy["id"]}.svg', panel(enemy), 620, 760)
    cols = 5
    rows = 2
    gap = 26
    panel_w = 620
    panel_h = 760
    sheet_w = cols * panel_w + (cols + 1) * gap
    sheet_h = rows * panel_h + (rows + 1) * gap + 100
    content = text(gap, 64, "SOUL GUIDE · EMOTIONS OF THE FERRY MIST", 33, PAPER, "700")
    for index, enemy in enumerate(ENEMIES):
        x = gap + (index % cols) * (panel_w + gap)
        y = 90 + gap + (index // cols) * (panel_h + gap)
        content += f'<g transform="translate({x},{y})">{panel(enemy, panel_w, panel_h)}</g>'
    write_svg(SHEET_PATH, content, sheet_w, sheet_h)


if __name__ == "__main__":
    make_outputs()
