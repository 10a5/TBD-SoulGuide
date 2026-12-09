extends Control
## Debug gallery for the action-card artwork (assets/cards/*.png).
##
## Lays every card out at roughly hand size for the 1600x900 window and prints
## the cost and name where the final hand UI will draw them, so the art can be
## reviewed with real text on top. Two cards also show the rare/upgraded
## overlay, and the last slot shows the card back.
## Not used by the game; the Phase 1 hand UI will replace the label placement.

## Display width of one card in pixels (art is authored at 300x450 units).
@export var card_width: float = 168.0
## Gap between cards in pixels.
@export var gap: float = 18.0

# RARE_DEMO: ids drawn with the rare/upgraded overlay in this gallery.
const RARE_DEMO: Array[StringName] = [&"slash", &"dive_slash"]
# Layout anchors in card design units (see tools/card_art/generate_card_art.py).
const DESIGN_SIZE := Vector2(300.0, 450.0)
const COST_CENTRE := Vector2(44.0, 44.0)
const NAME_RECT := Rect2(36.0, 328.0, 228.0, 34.0)
# INK: Night Ink Brown, used for the printed text.
const INK := Color("#332723")
const BACKDROP := Color("#2a201d")


## Builds the backdrop and the card grid.
## Side effects: adds child nodes.
func _ready() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = BACKDROP
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	# card_size: on-screen card size; per_row: cards in one row.
	var card_size := Vector2(card_width, card_width * DESIGN_SIZE.y / DESIGN_SIZE.x)
	var per_row := 7
	var origin := Vector2(60.0, 60.0)
	var index := 0
	# Names and costs come from the card resources (data/cards/*.tres).
	for card: CardData in CardCatalog.all_cards():
		var pos := origin + Vector2((index % per_row) * (card_size.x + gap), (index / per_row) * (card_size.y + gap))
		add_child(_make_card(card, RARE_DEMO.has(card.card_id), pos, card_size))
		index += 1
	var back_pos := origin + Vector2((index % per_row) * (card_size.x + gap), (index / per_row) * (card_size.y + gap))
	add_child(_make_texture("res://assets/cards/card_back.png", back_pos, card_size))


## Returns: the artwork path for a card id (assets/cards/card_<id>.png).
## Args:
##   card_id: CardData.card_id.
static func art_path(card_id: StringName) -> String:
	return "res://assets/cards/card_%s.png" % card_id


## Creates one card: art, optional rare overlay, cost and name labels.
## Args:
##   card_data: the card resource (art from card_id, display_name, energy_cost).
##   rare: true to draw the rare/upgraded overlay on top.
##   pos: top-left position in pixels.
##   size: on-screen card size in pixels.
## Returns: the card root Control.
func _make_card(card_data: CardData, rare: bool, pos: Vector2, size: Vector2) -> Control:
	var title := card_data.display_name
	var card := _make_texture(art_path(card_data.card_id), pos, size)
	if rare:
		var overlay := _make_texture("res://assets/cards/card_overlay_rare.png", Vector2.ZERO, size)
		card.add_child(overlay)
	# k: design units -> pixels for this display size.
	var k := size.x / DESIGN_SIZE.x
	var cost_label := _make_label(str(card_data.energy_cost), int(round(15.0 * k * 1.6)))
	# The +1.5 px nudge compensates for the font's descender space.
	cost_label.position = COST_CENTRE * k - Vector2(15.0, 15.0) * k * 1.6 + Vector2(0.0, 1.5)
	cost_label.size = Vector2(30.0, 30.0) * k * 1.6
	card.add_child(cost_label)
	# The name shrinks until it fits the plate (long names such as "Charged Heavy Strike").
	var name_size := int(round(15.0 * k * 1.6))
	var font := ThemeDB.fallback_font
	while name_size > 8 and font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size).x > NAME_RECT.size.x * k * 0.9:
		name_size -= 1
	var name_label := _make_label(title, name_size)
	name_label.position = NAME_RECT.position * k
	name_label.size = NAME_RECT.size * k
	card.add_child(name_label)
	return card


## Creates a TextureRect that stretches a texture over the given rectangle.
## Args:
##   path: texture resource path.
##   pos: top-left position in the parent, in pixels.
##   size: rectangle size in pixels.
## Returns: the TextureRect (empty, with an error pushed, if the texture is missing).
func _make_texture(path: String, pos: Vector2, size: Vector2) -> TextureRect:
	var rect := TextureRect.new()
	var texture := load(path) as Texture2D
	if texture == null:
		push_error("card gallery: missing texture %s" % path)
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.position = pos
	rect.size = size
	return rect


## Creates a centred ink label.
## Args:
##   text: label text.
##   font_size: font size in pixels.
## Returns: the Label.
func _make_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", INK)
	label.add_theme_font_size_override("font_size", font_size)
	label.clip_text = true
	return label
