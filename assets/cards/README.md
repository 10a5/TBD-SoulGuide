# Card artwork

Paper-talisman card art for the 14 action cards, the card back and the
rare/upgraded overlay. All files are generated; edit the generator, not the files.

| File | Content |
| --- | --- |
| `card_<card_id>.png` | One card per `CardData.card_id` (600×900 px, 2:3) |
| `card_back.png` | Card back (draw pile, reshuffle) |
| `card_overlay_rare.png` | Transparent overlay for rare or upgraded cards: cinnabar cord and seal stamp. Draw it over any card. |
| `src/*.svg` | Vector sources (300×450 units). `src/.gdignore` keeps Godot from importing them. |

The art doesn't include text. The UI prints the cost and name in ink on top of it,
using these anchors in design units (multiply by `display_width / 300`):

- Cost medallion: centre (44, 44), inner radius 16.
- Name plate: rect (36, 328, 228, 34).
- Rules text area: about (40, 374) to (260, 418). A faint category watermark sits behind it.

`scenes/debug/card_gallery.tscn` shows every card at hand size with real names and
costs from `data/cards/*.tres`.

## Regenerate

From the project root:

```sh
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
python3 tools/card_art/generate_card_art.py
$GODOT --headless --path . --script res://tools/render_svg.gd -- res://assets/cards/src res://assets/cards scale=2
$GODOT --headless --path . --import
```

The generator only needs the Python standard library, and fixed seeds make every
run produce the same art. The PNGs come from Godot's own SVG renderer (ThorVG), so
the SVGs avoid filters and blend modes, which ThorVG doesn't render.

## Design notes

- The Soul Guide appears as a carved shadow puppet against a lantern-lit paper
  screen. Every card uses the same puppet (`tools/card_art/puppet.py`): asymmetric
  hood and tail, shoulder wrap, flared robe, lantern on a pole, copper pot, and a
  cinnabar wrist knot.
- The screen glow is tinted by category: gold for attack, celadon for defense,
  violet for movement, gold-violet for hybrid. The emblem at the top right repeats
  the category.
- Cinnabar appears only on the wrist knot and on the rare overlay.
- Attacks show the force and its path (strokes, impacts), not a weapon, because
  the reskin question (unarmed or lantern/thread/pot) is still open.
