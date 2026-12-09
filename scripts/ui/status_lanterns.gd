class_name StatusLanterns
extends Control
## Draws the paper-stage lantern artwork and the live energy and shield amounts.

const ARTWORK: Texture2D = preload("res://assets/ui/status_bars_concept.svg")
const DESIGN_SIZE: Vector2 = Vector2(1600.0, 900.0)
const METER_SEGMENTS: int = 10
const HEALTH_COLOR: Color = Color("#C85E46")
const SHIELD_COLOR: Color = Color("#82958A")
const ENERGY_COLOR: Color = Color("#E5AA61")
const INK_COLOR: Color = Color("#332723")

const HEALTH_CELLS: Array[Rect2] = [
	Rect2(61.0, 119.0, 36.0, 13.0), Rect2(61.0, 135.0, 36.0, 13.0),
	Rect2(61.0, 151.0, 36.0, 13.0), Rect2(61.0, 167.0, 36.0, 13.0),
	Rect2(61.0, 183.0, 36.0, 13.0), Rect2(61.0, 199.0, 36.0, 13.0),
	Rect2(61.0, 215.0, 36.0, 13.0), Rect2(61.0, 231.0, 36.0, 13.0),
	Rect2(61.0, 247.0, 36.0, 13.0), Rect2(61.0, 263.0, 36.0, 13.0),
]
const SHIELD_CELLS: Array[Rect2] = [
	Rect2(156.0, 119.0, 36.0, 13.0), Rect2(156.0, 135.0, 36.0, 13.0),
	Rect2(156.0, 151.0, 36.0, 13.0), Rect2(156.0, 167.0, 36.0, 13.0),
	Rect2(156.0, 183.0, 36.0, 13.0), Rect2(156.0, 199.0, 36.0, 13.0),
	Rect2(156.0, 215.0, 36.0, 13.0), Rect2(156.0, 231.0, 36.0, 13.0),
	Rect2(156.0, 247.0, 36.0, 13.0), Rect2(156.0, 263.0, 36.0, 13.0),
]
const ENERGY_CELLS: Array[Rect2] = [
	Rect2(1508.0, 327.0, 46.0, 22.0), Rect2(1508.0, 356.0, 46.0, 22.0),
	Rect2(1508.0, 385.0, 46.0, 22.0), Rect2(1508.0, 414.0, 46.0, 22.0),
	Rect2(1508.0, 443.0, 46.0, 22.0), Rect2(1508.0, 472.0, 46.0, 22.0),
	Rect2(1508.0, 501.0, 46.0, 22.0), Rect2(1508.0, 530.0, 46.0, 22.0),
	Rect2(1508.0, 559.0, 46.0, 22.0), Rect2(1508.0, 588.0, 46.0, 22.0),
]

var _energy: float = 0.0
var _maximum_energy: float = 10.0
var _shield: float = 0.0


## Makes the viewport-sized artwork ignore mouse input and prepares its first draw.
## Side effects: ignores pointer input and schedules the HUD artwork for drawing.
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


## Stores live energy and shield amounts, then refreshes their lantern cells.
## Args:
##   current_energy: energy available to play cards, in points.
##   maximum_energy: configured energy capacity, in points.
##   shield_points: current stackable shield amount, in points.
## Side effects: updates the HUD's stored values and schedules a redraw.
func set_values(current_energy: float, maximum_energy: float, shield_points: float) -> void:
	_energy = maxf(0.0, current_energy)
	_maximum_energy = maxf(0.0, maximum_energy)
	_shield = maxf(0.0, shield_points)
	queue_redraw()


## Converts a live meter amount to the clamped fill fraction used by ten cells.
## Args:
##   current: current meter points.
##   maximum: meter points represented by a completely filled lantern.
## Returns: a value between 0.0 and 1.0, with non-positive maxima treated as empty.
static func normalized_fill(current: float, maximum: float) -> float:
	if maximum <= 0.0:
		return 0.0
	return clampf(current / maximum, 0.0, 1.0)


## Draws the transparent stage artwork before painting the dynamic meter cells.
## Side effects: paints the full HUD texture, meter fills and live value labels.
func _draw() -> void:
	var scale_x: float = size.x / DESIGN_SIZE.x
	var scale_y: float = size.y / DESIGN_SIZE.y
	var scale: Vector2 = Vector2(scale_x, scale_y)
	draw_texture_rect(ARTWORK, Rect2(Vector2.ZERO, size), false)
	_draw_meter_cells(HEALTH_CELLS, 0.0, 1.0, HEALTH_COLOR, scale)
	_draw_meter_cells(SHIELD_CELLS, _shield, 10.0, SHIELD_COLOR, scale)
	_draw_meter_cells(ENERGY_CELLS, _energy, _maximum_energy, ENERGY_COLOR, scale)
	_draw_label("HP —", Rect2(39.0, 326.0, 80.0, 24.0), scale)
	_draw_label("SH %.0f" % _shield, Rect2(133.0, 326.0, 82.0, 24.0), scale)
	_draw_label("EN %.1f / %.0f" % [_energy, _maximum_energy], Rect2(1428.0, 718.0, 166.0, 26.0), scale)


## Paints up to ten meter cells from the bottom of one illustrated lantern.
## Args:
##   cells: cell rectangles ordered from the lantern top to its base (design px).
##   current: live points currently held by the meter.
##   maximum: points that fill all ten cells.
##   color: paper-lantern hue used for filled cells.
##   scale: viewport scaling from the 1600x900 artwork coordinates.
## Side effects: paints the occupied cells and their warm upper edges.
func _draw_meter_cells(
	cells: Array[Rect2],
	current: float,
	maximum: float,
	color: Color,
	scale: Vector2
) -> void:
	var meter_units: float = normalized_fill(current, maximum) * float(METER_SEGMENTS)
	for segment_index: int in range(METER_SEGMENTS):
		# segment_fill: portion of this bottom-up cell occupied by the current amount.
		var segment_fill: float = clampf(meter_units - float(segment_index), 0.0, 1.0)
		if segment_fill <= 0.0:
			continue
		# cell_rect: source-space segment rectangle, indexed from the lantern base upward.
		var cell_rect: Rect2 = cells[METER_SEGMENTS - segment_index - 1]
		cell_rect.position.y += cell_rect.size.y * (1.0 - segment_fill)
		cell_rect.size.y *= segment_fill
		cell_rect.position *= scale
		cell_rect.size *= scale
		draw_rect(cell_rect, color)
		if segment_fill >= 0.35:
			var edge_start: Vector2 = cell_rect.position
			var edge_end: Vector2 = Vector2(cell_rect.end.x, cell_rect.position.y)
			draw_line(edge_start, edge_end, Color("#F2D7B0", 0.68), maxf(1.0, scale.x))


## Draws a centered ink label in the font and scale used by the surrounding game HUD.
## Args:
##   text: short value or unavailable-data marker.
##   design_rect: source-space label position and width.
##   scale: viewport scaling from the 1600x900 artwork coordinates.
## Side effects: paints the label over the lantern artwork.
func _draw_label(text: String, design_rect: Rect2, scale: Vector2) -> void:
	var font: Font = ThemeDB.fallback_font
	var baseline: Vector2 = Vector2(design_rect.position.x, design_rect.position.y + design_rect.size.y * 0.72) * scale
	var label_width: float = design_rect.size.x * scale.x
	var font_size: int = maxi(8, int(round(14.0 * scale.y)))
	draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_CENTER, label_width, font_size, INK_COLOR)
