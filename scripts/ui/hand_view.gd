class_name HandView
extends CanvasLayer
## Displays designed action-card art, names, costs and the current energy pool.

signal card_requested(slot: int, aim_screen_position: Vector2)
signal target_selection_requested(slot: int)

const CARD_WIDTH_PX: float = 168.0
const CARD_GAP_PX: float = 18.0
const DESIGN_SIZE: Vector2 = Vector2(300.0, 450.0)
const COST_CENTRE: Vector2 = Vector2(44.0, 44.0)
const NAME_RECT: Rect2 = Rect2(36.0, 328.0, 228.0, 34.0)
const COLOR_INK: Color = Color("#332723")
const COLOR_GOLD: Color = Color("#E5AA61")
const COLOR_VIOLET: Color = Color("#81717A")
const CARD_BACK_PATH: String = "res://assets/cards/card_back.png"
const HAND_UI_HEIGHT_PX: float = 340.0
# Target focus profile: transition time (s), drop distance (screen px), opacity, and art blur radius (source px).
const TARGET_FOCUS_TRANSITION_S: float = 0.16
const TARGET_CARD_DROP_PX: float = 16.0
const TARGET_CARD_DIM_ALPHA: float = 0.42
const TARGET_CARD_BLUR_RADIUS_PX: float = 3.5
const CARD_FOCUS_BLUR_SHADER: Shader = preload("res://shaders/card_focus_blur.gdshader")
const StatusLanternsScript = preload("res://scripts/ui/status_lanterns.gd")

var _card_buttons: Array[Button] = []
var _card_art: Array[TextureRect] = []
var _card_blur_materials: Array[ShaderMaterial] = []
var _card_art_paths: Array[String] = []
var _focus_frames: Array[Panel] = []
var _name_labels: Array[Label] = []
var _cost_labels: Array[Label] = []
var _status_lanterns: StatusLanternsScript
var _status_label: Label
var _viewport_root: Control
var _aim_cursor: Control
var _visible_cards: Array[CardData] = []
var _current_energy: float = 0.0
var _status_message: String = ""
# _card_focus_tween: active reversible transition for target-selection emphasis.
var _card_focus_tween: Tween
# _targeted_slot: card waiting for a second click on the gameplay area.
var _targeted_slot: int = -1
# _previous_mouse_mode: OS cursor mode to restore after the card interaction ends.
var _previous_mouse_mode: int = Input.MOUSE_MODE_VISIBLE


## Builds the status lantern artwork, feedback label and art-backed hand buttons.
## Side effects: adds controls to this canvas layer and connects button signals.
func _ready() -> void:
	_viewport_root = Control.new()
	_viewport_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_viewport_root.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_viewport_root)

	_status_lanterns = StatusLanternsScript.new()
	_status_lanterns.name = "StatusLanterns"
	_status_lanterns.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_viewport_root.add_child(_status_lanterns)

	_status_label = Label.new()
	_status_label.anchor_left = 0.5
	_status_label.anchor_right = 0.5
	_status_label.anchor_top = 1.0
	_status_label.anchor_bottom = 1.0
	_status_label.offset_left = -250.0
	_status_label.offset_right = 250.0
	_status_label.offset_top = -330.0
	_status_label.offset_bottom = -306.0
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status_label.add_theme_color_override("font_color", COLOR_GOLD)
	_status_label.add_theme_font_size_override("font_size", 12)
	_viewport_root.add_child(_status_label)

	var cards_row: HBoxContainer = HBoxContainer.new()
	cards_row.anchor_left = 0.5
	cards_row.anchor_right = 0.5
	cards_row.anchor_top = 1.0
	cards_row.anchor_bottom = 1.0
	cards_row.offset_left = -363.0
	cards_row.offset_right = 363.0
	cards_row.offset_top = -270.0
	cards_row.offset_bottom = -18.0
	cards_row.add_theme_constant_override("separation", int(CARD_GAP_PX))
	_viewport_root.add_child(cards_row)
	var card_slot_size: Vector2 = Vector2(
		CARD_WIDTH_PX, CARD_WIDTH_PX * DESIGN_SIZE.y / DESIGN_SIZE.x
	)
	for slot: int in range(Deck.HAND_SIZE):
		var card_slot: Control = Control.new()
		card_slot.name = "CardSlot%d" % (slot + 1)
		card_slot.custom_minimum_size = card_slot_size
		card_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cards_row.add_child(card_slot)
		var button: Button = _create_card_button(slot)
		_card_buttons.append(button)
		card_slot.add_child(button)
	_refresh_controls()


## Replaces the visible hand and energy values after a state change.
## Args:
##   cards: card resources or null entries for empty slots.
##   current_energy: available energy points.
##   maximum_energy: energy capacity in points.
##   status_message: short result of the most recent play attempt.
##   shield_points: current stackable shield amount, in points.
func render(
	cards: Array[CardData],
	current_energy: float,
	maximum_energy: float,
	status_message: String,
	shield_points: float = 0.0
) -> void:
	_visible_cards = cards.duplicate()
	_current_energy = current_energy
	_status_message = status_message
	_status_lanterns.set_values(current_energy, maximum_energy, shield_points)
	_refresh_controls()


## Creates one art-backed, fixed-size talisman button and overlays its live text.
## Args:
##   slot: zero-based hand index displayed on the button.
## Returns: a button that requests its card when clicked.
## Side effects: stores label, art, blur-material and focus-frame references for render().
func _create_card_button(slot: int) -> Button:
	var scale_factor: float = CARD_WIDTH_PX / DESIGN_SIZE.x
	var card_size: Vector2 = Vector2(CARD_WIDTH_PX, CARD_WIDTH_PX * DESIGN_SIZE.y / DESIGN_SIZE.x)
	var button: Button = Button.new()
	button.custom_minimum_size = card_size
	button.size = card_size
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
	button.pressed.connect(_on_card_button_pressed.bind(slot))
	button.mouse_entered.connect(_on_button_mouse_entered.bind(slot))
	button.mouse_exited.connect(_on_button_mouse_exited.bind(slot))

	var art: TextureRect = TextureRect.new()
	art.name = "CardArt"
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_SCALE
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var blur_material: ShaderMaterial = ShaderMaterial.new()
	blur_material.shader = CARD_FOCUS_BLUR_SHADER
	blur_material.set_shader_parameter("blur_radius_px", 0.0)
	art.material = blur_material
	button.add_child(art)
	_card_art.append(art)
	_card_blur_materials.append(blur_material)
	_card_art_paths.append("")

	var cost_label: Label = _make_card_label()
	cost_label.name = "CardCost"
	var cost_size: Vector2 = Vector2(30.0, 30.0) * scale_factor
	cost_label.position = (COST_CENTRE - Vector2(15.0, 15.0)) * scale_factor
	cost_label.size = cost_size
	cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cost_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cost_label.add_theme_font_size_override("font_size", int(round(15.0 * scale_factor * 1.6)))
	art.add_child(cost_label)
	_cost_labels.append(cost_label)

	var name_label: Label = _make_card_label()
	name_label.name = "CardName"
	name_label.position = NAME_RECT.position * scale_factor
	name_label.size = NAME_RECT.size * scale_factor
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.clip_text = true
	art.add_child(name_label)
	_name_labels.append(name_label)

	var focus_frame: Panel = Panel.new()
	focus_frame.name = "GoldFocusFrame"
	focus_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	focus_frame.add_theme_stylebox_override("panel", _make_focus_style())
	focus_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_frame.visible = false
	button.add_child(focus_frame)
	_focus_frames.append(focus_frame)
	return button


## Creates a transparent, centered ink label for text over the card artwork.
## Returns: a label that does not intercept input intended for its button.
func _make_card_label() -> Label:
	var label: Label = Label.new()
	label.add_theme_color_override("font_color", COLOR_INK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## Refreshes card artwork, anchored text, affordability tint and status feedback.
## Side effects: updates each card button and the energy status label.
func _refresh_controls() -> void:
	if not is_instance_valid(_status_label):
		return
	_status_label.text = _status_message
	for slot: int in range(_card_buttons.size()):
		var card: CardData = _visible_cards[slot] if slot < _visible_cards.size() else null
		var occupied: bool = card != null
		var art_path_value: String = art_path(card.card_id) if occupied else CARD_BACK_PATH
		_card_buttons[slot].disabled = not occupied
		_card_buttons[slot].tooltip_text = "%s · %d energy · %d" % [
			card.display_name, card.energy_cost, slot + 1
		] if occupied else ""
		if _card_art_paths[slot] != art_path_value:
			_card_art[slot].texture = load(art_path_value) as Texture2D
			_card_art_paths[slot] = art_path_value
		var card_name: String = card.display_name if occupied else ""
		if _cost_labels[slot].text != (str(card.energy_cost) if occupied else ""):
			_cost_labels[slot].text = str(card.energy_cost) if occupied else ""
		var name_changed: bool = _name_labels[slot].text != card_name
		if name_changed:
			_name_labels[slot].text = card_name
		if occupied and name_changed:
			_set_name_font_size(_name_labels[slot], card_name)
		if occupied:
			_cost_labels[slot].add_theme_color_override(
				"font_color", COLOR_INK if _current_energy >= float(card.energy_cost) else COLOR_VIOLET
			)


## Fits a card name inside the designed name plate without changing its bounds.
## Args:
##   label: anchored card-name label.
##   text: display name to measure.
## Side effects: updates only the label's font-size override.
func _set_name_font_size(label: Label, text: String) -> void:
	var scale_factor: float = CARD_WIDTH_PX / DESIGN_SIZE.x
	var font_size: int = int(round(15.0 * scale_factor * 1.6))
	var maximum_width: float = NAME_RECT.size.x * scale_factor * 0.9
	var font: Font = ThemeDB.fallback_font
	while font_size > 8 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > maximum_width:
		font_size -= 1
	label.add_theme_font_size_override("font_size", font_size)


## Returns the source texture path for one card identifier.
## Args:
##   card_id: stable identifier stored in CardData.
## Returns: the corresponding designed card image path.
static func art_path(card_id: StringName) -> String:
	return "res://assets/cards/card_%s.png" % card_id


## Routes a clicked card to immediate play or ground-target selection.
## Args:
##   slot: zero-based visible hand slot.
## Side effects: emits the play or target-selection request for the selected card.
func _on_card_button_pressed(slot: int) -> void:
	if _targeted_slot >= 0:
		return
	if slot < 0 or slot >= _visible_cards.size():
		return
	var card: CardData = _visible_cards[slot]
	if card == null:
		return
	if card.activation_mode == CardData.ActivationMode.GROUND_TARGET:
		target_selection_requested.emit(slot)
	else:
		card_requested.emit(slot, Vector2(-1.0, -1.0))


## Handles pointer movement and cancellation while a ground-target card is selected.
## Args:
##   event: viewport input received while target selection is active.
## Side effects: updates the target cursor, cancels selection, or confirms a world point.
func _input(event: InputEvent) -> void:
	if _targeted_slot >= 0:
		_handle_targeting_input(event)


## Builds the compact X-shaped pointer used to choose a ground target.
## Returns: a small mouse-ignoring control with an ink outline and gold center.
func _create_aim_cursor() -> Control:
	var cursor: Control = Control.new()
	cursor.name = "CardAimCursor"
	cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cursor.z_index = 100
	cursor.size = Vector2(36.0, 36.0)

	var mark: Label = Label.new()
	mark.name = "AimMark"
	mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mark.text = "×"
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mark.add_theme_font_size_override("font_size", 32)
	mark.add_theme_color_override("font_color", COLOR_GOLD)
	mark.add_theme_color_override("font_outline_color", COLOR_INK)
	mark.add_theme_constant_override("outline_size", 3)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cursor.add_child(mark)
	return cursor


## Starts the second-click targeting step for a ground-target card.
## Args:
##   slot: zero-based hand slot containing the selected card.
## Returns: true when a valid ground-target card entered targeting mode.
## Side effects: keeps the target card clear, animates other cards down and blurred, and hides the system pointer.
func begin_targeting(slot: int) -> bool:
	if slot < 0 or slot >= _visible_cards.size():
		return false
	var card: CardData = _visible_cards[slot]
	if card == null or card.activation_mode != CardData.ActivationMode.GROUND_TARGET:
		return false
	if _targeted_slot >= 0:
		_end_card_interaction()
	_previous_mouse_mode = Input.mouse_mode
	_targeted_slot = slot
	_animate_target_focus()
	_aim_cursor = _create_aim_cursor()
	_viewport_root.add_child(_aim_cursor)
	_position_aim_cursor(get_viewport().get_mouse_position())
	Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)
	_refresh_controls()
	return true


## Confirms a target in the gameplay area or cancels targeting from mouse or keyboard input.
## Args:
##   event: viewport input received while a ground-target card is selected.
## Side effects: updates the cursor, restores it on cancellation, or emits a confirmed card target.
func _handle_targeting_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_position_aim_cursor((event as InputEventMouseMotion).position)
		return
	if event is InputEventKey and event.is_action_pressed("ui_cancel"):
		_cancel_card_interaction()
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventMouseButton:
		return
	var mouse_event: InputEventMouseButton = event as InputEventMouseButton
	if mouse_event.button_index == MOUSE_BUTTON_RIGHT and mouse_event.pressed:
		_cancel_card_interaction()
		get_viewport().set_input_as_handled()
		return
	if mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return
	if not mouse_event.pressed:
		var slot: int = _targeted_slot
		var target_position: Vector2 = mouse_event.position
		if is_world_target_position(target_position, get_viewport().get_visible_rect().size):
			_end_card_interaction()
			card_requested.emit(slot, target_position)
	get_viewport().set_input_as_handled()


## Centers the X-shaped aim cursor on the active pointer.
## Args:
##   cursor_position: mouse position in viewport coordinates.
## Side effects: updates the aim cursor's screen position.
func _position_aim_cursor(cursor_position: Vector2) -> void:
	if not is_instance_valid(_aim_cursor):
		return
	_aim_cursor.position = cursor_position - _aim_cursor.size * 0.5


## Cancels target selection without playing its card.
## Side effects: removes the cursor, eases all cards to their resting visuals, and restores the previous mouse mode.
func _cancel_card_interaction() -> void:
	_end_card_interaction()


## Clears target-selection state before a card request is routed.
## Side effects: removes the aim cursor, animates the full hand back to rest and restores the system cursor.
func _end_card_interaction() -> void:
	_targeted_slot = -1
	_animate_target_focus()
	if is_instance_valid(_aim_cursor):
		_aim_cursor.queue_free()
	_aim_cursor = null
	Input.set_mouse_mode(_previous_mouse_mode)


## Animates every non-target card downward, dimmer and softly blurred during target selection.
## Side effects: replaces any running hand-focus tween and updates card positions, opacity and art blur.
func _animate_target_focus() -> void:
	if _card_focus_tween != null and _card_focus_tween.is_running():
		_card_focus_tween.kill()
	_card_focus_tween = create_tween()
	_card_focus_tween.set_parallel(true)
	for slot: int in range(_card_buttons.size()):
		var card_is_clear: bool = _targeted_slot < 0 or slot == _targeted_slot
		var target_y: float = 0.0 if card_is_clear else TARGET_CARD_DROP_PX
		var target_alpha: float = 1.0 if card_is_clear else TARGET_CARD_DIM_ALPHA
		var target_blur_radius_px: float = 0.0 if card_is_clear else TARGET_CARD_BLUR_RADIUS_PX
		_card_focus_tween.tween_property(
			_card_buttons[slot], "position:y", target_y, TARGET_FOCUS_TRANSITION_S
		).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_card_focus_tween.tween_property(
			_card_buttons[slot], "modulate:a", target_alpha, TARGET_FOCUS_TRANSITION_S
		).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_card_focus_tween.tween_method(
			Callable(self, "_set_card_blur_radius").bind(slot),
			float(_card_blur_materials[slot].get_shader_parameter("blur_radius_px")),
			target_blur_radius_px,
			TARGET_FOCUS_TRANSITION_S
		).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Sets the source-art blur used by one card's CanvasItem shader.
## Args:
##   blur_radius_px: blur radius in source texture pixels.
##   slot: zero-based card index whose unique material receives the value.
## Side effects: changes the card artwork's blur shader parameter.
func _set_card_blur_radius(blur_radius_px: float, slot: int) -> void:
	if slot < 0 or slot >= _card_blur_materials.size():
		return
	_card_blur_materials[slot].set_shader_parameter("blur_radius_px", blur_radius_px)


## Reports whether a target point lies in the gameplay area above the hand interface.
## Args:
##   screen_position: clicked position in viewport coordinates.
##   viewport_size: current viewport dimensions in pixels.
## Returns: true when a ground target can be confirmed in the game world.
static func is_world_target_position(screen_position: Vector2, viewport_size: Vector2) -> bool:
	return (
		screen_position.x >= 0.0
		and screen_position.x < viewport_size.x
		and screen_position.y >= 0.0
		and screen_position.y < viewport_size.y - HAND_UI_HEIGHT_PX
	)


## Restores the pointer and cancels target selection when focus is lost.
## Args:
##   what: Godot notification identifier.
## Side effects: clears pending input and restores the system pointer on focus loss.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and _targeted_slot >= 0:
		_cancel_card_interaction()


## Shows the wick-gold frame while a card is under the pointer.
## Args:
##   slot: zero-based visible hand slot.
## Side effects: reveals that card's focus frame.
func _on_button_mouse_entered(slot: int) -> void:
	if slot >= 0 and slot < _focus_frames.size() and not _card_buttons[slot].disabled:
		_focus_frames[slot].visible = true


## Hides the wick-gold frame after the pointer leaves a card.
## Args:
##   slot: zero-based visible hand slot.
## Side effects: hides that card's focus frame.
func _on_button_mouse_exited(slot: int) -> void:
	if slot >= 0 and slot < _focus_frames.size():
		_focus_frames[slot].visible = false


## Creates the thin wick-gold frame used for a focused card.
## Returns: a transparent style with a three-pixel border.
func _make_focus_style() -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	style.draw_center = false
	style.border_color = COLOR_GOLD
	style.set_border_width_all(3)
	style.set_corner_radius_all(5)
	return style
