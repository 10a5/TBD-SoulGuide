extends RefCounted
## Focused checks for the Phase 1 card, deck and energy loop.

const StatusLanternsScript = preload("res://scripts/ui/status_lanterns.gd")

const EXPECTED_STARTING_COUNTS: Dictionary = {
	&"slash": 3,
	&"shield": 3,
	&"roll": 2,
	&"dash_slash": 1,
	&"front_kick": 1,
	&"cursor_blink": 1,
}


## Runs all Phase 1 test groups through the shared test reporter.
## Args:
##   check: callable accepting a condition and its display label.
static func run(check: Callable) -> void:
	_test_card_catalog(check)
	_test_deck(check)
	_test_energy(check)
	_test_card_executor(check)
	await _test_runtime_scene(check)


## Checks the full report card catalog and all fixed card costs.
## Args:
##   check: shared test reporter.
static func _test_card_catalog(check: Callable) -> void:
	print("CardCatalog")
	var cards: Array[CardData] = CardCatalog.all_cards()
	var expected_costs: Dictionary = {
		&"punch": 1, &"slash": 2, &"front_kick": 2, &"sweep": 2,
		&"shot": 2, &"charged_slash": 3, &"shield": 2, &"roll": 3,
		&"blink": 3, &"jet_jump": 2, &"dash_slash": 5,
		&"airborne_slash": 4, &"dive_slash": 5, &"cursor_blink": 3,
	}
	check.call(cards.size() == 14, "catalog contains 13 report cards and the new Cursor Blink")
	for card: CardData in cards:
		check.call(
			expected_costs.has(card.card_id) and card.energy_cost == int(expected_costs.get(card.card_id, -1)),
			"%s has its authored energy cost" % card.card_id
		)
		var expected_mode: CardData.ActivationMode = (
			CardData.ActivationMode.GROUND_TARGET
			if card.card_id == &"cursor_blink"
			else CardData.ActivationMode.TAP
		)
		check.call(card.activation_mode == expected_mode, "%s uses the expected activation mode" % card.card_id)
	check.call(CardCatalog.find_by_id(&"missing") == null, "unknown card ID returns null")
	var damage_values: Dictionary = {
		&"punch": 12, &"slash": 25, &"front_kick": 50, &"sweep": 22,
		&"shot": 18, &"charged_slash": 45, &"dash_slash": 45,
		&"airborne_slash": 20, &"dive_slash": 60,
	}
	for card_id: StringName in damage_values:
		var damage_card: CardData = CardCatalog.find_by_id(card_id)
		check.call(damage_card.damage == int(damage_values[card_id]), "%s keeps its report damage" % card_id)
	var spinning_kick: CardData = CardCatalog.find_by_id(&"front_kick")
	var charged_strike: CardData = CardCatalog.find_by_id(&"charged_slash")
	var single_shot: CardData = CardCatalog.find_by_id(&"shot")
	var roll: CardData = CardCatalog.find_by_id(&"roll")
	var blink: CardData = CardCatalog.find_by_id(&"blink")
	var shield: CardData = CardCatalog.find_by_id(&"shield")
	check.call(is_equal_approx(spinning_kick.radius_m, 2.0) and is_equal_approx(spinning_kick.duration_s, 0.8), "Spinning Kick keeps its report area and lock timing")
	check.call(is_equal_approx(charged_strike.duration_s, 0.2), "Charged Heavy Strike keeps its report charge time")
	check.call(is_equal_approx(single_shot.range_m, 10.0), "Single Shot keeps its report range")
	check.call(is_equal_approx(roll.distance_m, 4.1) and is_equal_approx(roll.duration_s, 0.44), "Roll keeps its report distance and duration")
	check.call(is_equal_approx(blink.distance_m, 3.5), "Short Blink keeps its report distance")
	check.call(shield.shield_points == 10 and is_equal_approx(shield.shield_decay_interval_s, 0.2) and shield.shield_decay_points == 1, "Generate Shield keeps its report value and decay")


## Checks initial deck composition, independent refills and demand-driven reshuffling.
## Args:
##   check: shared test reporter.
static func _test_deck(check: Callable) -> void:
	print("Deck")
	var deck: Deck = Deck.new(CardCatalog.all_cards())
	deck.reset(2468)
	check.call(deck.hand.size() == 4 and deck.draw_pile.size() == 7, "starting hand has four cards and seven remain in draw")
	check.call(_zone_counts(deck) == EXPECTED_STARTING_COUNTS, "starting eleven-card distribution is conserved")
	check.call(deck.discard_pile.is_empty() and deck.reshuffle_count == 0, "initial deal does not reshuffle discard")
	var first_card: CardData = deck.discard_slot(0)
	check.call(first_card != null and deck.card_in_slot(0) == null, "playing a slot moves its card to discard")
	deck.tick(0.5)
	check.call(deck.card_in_slot(0) == null, "slot stays empty before one second")
	deck.discard_slot(1)
	deck.tick(0.5)
	check.call(deck.card_in_slot(0) != null, "first slot refills at its own one-second deadline")
	check.call(deck.card_in_slot(1) == null and is_equal_approx(deck.refill_time_left[1], 0.5), "second slot keeps its independent timer")
	deck.tick(0.5)
	check.call(deck.card_in_slot(1) != null, "second slot refills after its full one-second delay")
	check.call(_zone_counts(deck) == EXPECTED_STARTING_COUNTS, "draw and discard preserve every physical card")

	var demand_deck: Deck = Deck.new(CardCatalog.all_cards())
	demand_deck.reset(1357)
	for slot: int in range(Deck.HAND_SIZE):
		demand_deck.discard_slot(slot)
	for slot: int in range(Deck.HAND_SIZE):
		demand_deck.draw_to_slot(slot)
	for slot: int in range(Deck.HAND_SIZE):
		demand_deck.discard_slot(slot)
	demand_deck.draw_to_slot(0)
	demand_deck.draw_to_slot(1)
	check.call(demand_deck.reshuffle_count == 0, "discard waits while draw cards remain")
	check.call(_zone_counts(demand_deck) == EXPECTED_STARTING_COUNTS, "cycling draw cards does not duplicate or lose a card")
	demand_deck.draw_to_slot(2)
	check.call(demand_deck.reshuffle_count == 0, "drawing the last draw-pile card does not reshuffle early")
	check.call(_zone_counts(demand_deck) == EXPECTED_STARTING_COUNTS, "last draw preserves the full deck distribution")
	demand_deck.draw_to_slot(3)
	check.call(demand_deck.reshuffle_count == 1, "discard reshuffles only when the next draw needs it")
	check.call(_zone_counts(demand_deck) == EXPECTED_STARTING_COUNTS, "reshuffling preserves the full deck distribution")
	check.call(not demand_deck.draw_to_slot(3), "an occupied hand slot cannot draw a duplicate")


## Checks report-default energy, regeneration, caps and invalid spend edges.
## Args:
##   check: shared test reporter.
static func _test_energy(check: Callable) -> void:
	print("EnergyPool")
	var energy: EnergyPool = EnergyPool.new()
	check.call(is_equal_approx(energy.current_energy, 10.0), "energy starts at the report maximum of 10")
	energy.tick(1.0)
	check.call(is_equal_approx(energy.current_energy, 10.0), "regeneration never exceeds maximum energy")
	check.call(energy.try_spend(10.0), "exact-cost spend succeeds")
	check.call(is_zero_approx(energy.current_energy), "exact-cost spend reaches zero")
	check.call(not energy.try_spend(0.01), "insufficient energy spend fails")
	check.call(is_zero_approx(energy.current_energy), "failed spend leaves energy unchanged")
	energy.tick(0.25)
	check.call(is_equal_approx(energy.current_energy, 0.5), "energy regenerates at 2 points per second")
	check.call(not energy.try_spend(-1.0), "negative spend is rejected")
	energy.restore(50.0)
	check.call(is_equal_approx(energy.current_energy, 10.0), "restore clamps to maximum energy")
	energy.tick(-1.0)
	check.call(is_equal_approx(energy.current_energy, 10.0), "negative elapsed time does not change energy")


## Checks that failed card plays preserve the hand, piles and energy.
## Args:
##   check: shared test reporter.
static func _test_card_executor(check: Callable) -> void:
	print("CardExecutor")
	var deck: Deck = Deck.new(CardCatalog.all_cards())
	deck.reset(9753)
	var energy: EnergyPool = EnergyPool.new(0.0)
	var card: CardData = deck.card_in_slot(0)
	var before_counts: Dictionary = _zone_counts(deck)
	check.call(not CardExecutor.try_play(0, deck, energy), "insufficient-energy play fails")
	check.call(deck.card_in_slot(0) == card and _zone_counts(deck) == before_counts, "failed play does not discard or duplicate its card")
	check.call(is_zero_approx(energy.current_energy), "failed play spends no energy")
	energy.current_energy = float(card.energy_cost)
	check.call(not CardExecutor.try_play(0, deck, energy, true), "action lock rejects a card")
	check.call(deck.card_in_slot(0) == card and is_equal_approx(energy.current_energy, float(card.energy_cost)), "locked play leaves card and energy untouched")
	check.call(not CardExecutor.try_play(Deck.HAND_SIZE, deck, energy), "out-of-range slot is rejected")
	check.call(CardExecutor.try_play(0, deck, energy), "affordable card play succeeds")
	check.call(deck.card_in_slot(0) == null and deck.discard_pile.has(card), "successful play moves its card to discard")
	check.call(is_zero_approx(energy.current_energy), "successful play spends the exact card cost")
	check.call(is_equal_approx(deck.refill_time_left[0], Deck.REFILL_DELAY_SECONDS), "successful play starts its refill delay")
	check.call(_zone_counts(deck) == EXPECTED_STARTING_COUNTS, "successful play preserves total card counts")


## Checks click-only card input, target selection and the CardRuntime transaction in a scene.
## Args:
##   check: shared test reporter.
## Side effects: adds a design-size SubViewport and CardRuntime to the test tree.
static func _test_runtime_scene(check: Callable) -> void:
	print("CardRuntime")
	for number: int in range(1, 10):
		check.call(InputMap.has_action("play_card_%d" % number), "number key %d has a card input action" % number)
	var packed: PackedScene = load("res://scenes/ui/card_runtime.tscn") as PackedScene
	check.call(packed != null, "card runtime scene loads")
	if packed == null:
		return
	var instance: Node = packed.instantiate()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null:
		check.call(false, "test runner has an active scene tree")
		return
	var test_viewport: SubViewport = SubViewport.new()
	test_viewport.size = Vector2i(1600, 900)
	test_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child(test_viewport)
	test_viewport.add_child(instance)
	await tree.process_frame
	var runtime: CardRuntime = instance as CardRuntime
	if runtime == null or runtime.deck == null:
		check.call(false, "runtime creates a four-slot starting hand")
		test_viewport.queue_free()
		await tree.process_frame
		return
	check.call(runtime.deck.hand.size() == 4, "runtime creates a four-slot starting hand")
	check.call(runtime.get_node_or_null("HandView") != null, "runtime includes the talisman hand view")
	var status_lantern_nodes: Array[Node] = runtime.get_node("HandView").find_children("StatusLanterns", "Control", true, false)
	check.call(status_lantern_nodes.size() == 1, "hand view includes the live status lantern artwork")
	if status_lantern_nodes.size() == 1:
		runtime.set_shield_points(14.0)
		var status_lanterns: StatusLanternsScript = status_lantern_nodes[0] as StatusLanternsScript
		check.call(is_equal_approx(status_lanterns._shield, 14.0), "shield changes reach the HUD without dropping stacked points")
		check.call(is_equal_approx(runtime.shield_points, 14.0), "runtime keeps the exact stackable shield amount")
		runtime.set_shield_points(0.0)
	var buttons: Array[Node] = runtime.get_node("HandView").find_children("*", "Button", true, false)
	check.call(buttons.size() == Deck.HAND_SIZE, "hand view builds one click-only button per slot")
	var card_art: Array[Node] = runtime.get_node("HandView").find_children("CardArt", "TextureRect", true, false)
	check.call(card_art.size() == Deck.HAND_SIZE, "each hand slot uses an art-backed card texture")
	var card_names: Array[Node] = runtime.get_node("HandView").find_children("CardName", "Label", true, false)
	var card_costs: Array[Node] = runtime.get_node("HandView").find_children("CardCost", "Label", true, false)
	check.call(card_names.size() == Deck.HAND_SIZE and card_costs.size() == Deck.HAND_SIZE, "card names and costs have dedicated overlay labels")
	if card_art.size() == Deck.HAND_SIZE and card_names.size() == Deck.HAND_SIZE and card_costs.size() == Deck.HAND_SIZE:
		for slot: int in range(Deck.HAND_SIZE):
			var visible_card: CardData = runtime.deck.card_in_slot(slot)
			var expected_path: String = HandView.art_path(visible_card.card_id)
			var visible_texture: Texture2D = (card_art[slot] as TextureRect).texture
			check.call(visible_texture != null and visible_texture.resource_path == expected_path, "slot %d uses its matching designed card art" % (slot + 1))
			check.call((card_names[slot] as Label).text == visible_card.display_name, "slot %d overlays its matching card name" % (slot + 1))
			check.call((card_costs[slot] as Label).text == str(visible_card.energy_cost), "slot %d overlays its matching energy cost" % (slot + 1))
	if buttons.size() == Deck.HAND_SIZE:
		var hand_view: HandView = runtime.get_node("HandView") as HandView
		var requested_slots: Array[int] = []
		var requested_positions: Array[Vector2] = []
		hand_view.card_requested.connect(func(slot: int, screen_position: Vector2) -> void:
			requested_slots.append(slot)
			requested_positions.append(screen_position)
		)
		var first_card: CardData = runtime.deck.card_in_slot(0)
		var world_position: Vector2 = Vector2(
			runtime.get_viewport().get_visible_rect().size.x * 0.5,
			runtime.get_viewport().get_visible_rect().size.y * 0.35
		)
		var first_button: Button = buttons[0] as Button
		var energy_before_click: float = runtime.energy.current_energy
		var pointer_press: InputEventMouseButton = InputEventMouseButton.new()
		pointer_press.button_index = MOUSE_BUTTON_LEFT
		pointer_press.position = first_button.get_global_rect().get_center()
		pointer_press.pressed = true
		first_button.gui_input.emit(pointer_press)
		var pointer_motion: InputEventMouseMotion = InputEventMouseMotion.new()
		pointer_motion.position = world_position
		hand_view._input(pointer_motion)
		var pointer_release: InputEventMouseButton = InputEventMouseButton.new()
		pointer_release.button_index = MOUSE_BUTTON_LEFT
		pointer_release.position = world_position
		pointer_release.pressed = false
		hand_view._input(pointer_release)
		check.call(hand_view._aim_cursor == null and runtime.deck.card_in_slot(0) == first_card
			and is_equal_approx(runtime.energy.current_energy, energy_before_click),
			"pointer movement and release cannot drag or play a hand card")
		_send_card_click(first_button)
		var energy_after_click: float = energy_before_click - float(first_card.energy_cost)
		check.call(runtime.deck.discard_pile.has(first_card) and requested_slots == [0],
			"clicking a tap card plays it immediately")
		check.call(requested_positions == [Vector2(-1.0, -1.0)],
			"a direct card click uses the facing-direction aim fallback")
		check.call(is_equal_approx(runtime.energy.current_energy, energy_after_click),
			"a direct card click spends the matching energy cost")
		var emptied_slot_art: Texture2D = (card_art[0] as TextureRect).texture
		check.call(emptied_slot_art.resource_path == "res://assets/cards/card_back.png", "played card slot shows the designed card back until refill")
		var target_card: CardData = CardCatalog.find_by_id(&"cursor_blink")
		runtime.energy.restore(10.0)
		runtime.deck.hand[0] = target_card
		runtime.deck.changed.emit()
		var energy_before_target: float = runtime.energy.current_energy
		_send_card_click(first_button)
		check.call(hand_view._targeted_slot == 0 and hand_view._aim_cursor != null,
			"clicking a ground-target card changes the pointer to the X target cursor")
		check.call(runtime.deck.card_in_slot(0) == target_card
			and is_equal_approx(runtime.energy.current_energy, energy_before_target),
			"target selection waits without discarding the card or spending energy")
		await tree.create_timer(HandView.TARGET_FOCUS_TRANSITION_S + 0.03).timeout
		_check_card_focus_visuals(check, hand_view, 0)
		var target_motion: InputEventMouseMotion = InputEventMouseMotion.new()
		target_motion.position = world_position
		target_motion.global_position = world_position + Vector2(123.0, 87.0)
		hand_view._input(target_motion)
		check.call(hand_view._aim_cursor.name == "CardAimCursor"
			and hand_view._aim_cursor.get_node("AimMark").text == "×"
			and hand_view._aim_cursor.find_children("*", "TextureRect", true, false).is_empty()
			and hand_view._aim_cursor.position.is_equal_approx(
				world_position - hand_view._aim_cursor.size * 0.5),
			"the X cursor follows the pointer without showing a card image")
		_send_target_click(hand_view, Vector2(world_position.x, 850.0))
		check.call(hand_view._targeted_slot == 0,
			"clicking the hand area does not confirm a world target")
		var target_world_position: Vector2 = Vector2(world_position.x + 20.0, world_position.y)
		_send_target_click(hand_view, target_world_position)
		check.call(hand_view._targeted_slot == -1 and hand_view._aim_cursor == null,
			"clicking the gameplay area confirms the ground target")
		check.call(runtime.deck.discard_pile.has(target_card)
			and is_equal_approx(runtime.energy.current_energy, energy_before_target - float(target_card.energy_cost)),
			"confirmed targeting commits the card and its energy cost")
		await tree.create_timer(HandView.TARGET_FOCUS_TRANSITION_S + 0.03).timeout
		_check_card_focus_visuals(check, hand_view, -1)
		check.call(HandView.is_world_target_position(target_world_position,
			runtime.get_viewport().get_visible_rect().size), "gameplay area accepts a clicked target")
		check.call(not HandView.is_world_target_position(Vector2(32.0, 22.4), Vector2(64.0, 64.0)),
			"viewports shorter than the hand overlay reject ground targets")
		runtime.energy.restore(10.0)
		runtime.deck.hand[0] = target_card
		runtime.deck.changed.emit()
		runtime._try_begin_targeting(0)
		var cancel_event: InputEventKey = InputEventKey.new()
		cancel_event.keycode = KEY_ESCAPE
		cancel_event.pressed = true
		hand_view._input(cancel_event)
		check.call(hand_view._targeted_slot == -1 and runtime.deck.card_in_slot(0) == target_card
			and is_equal_approx(runtime.energy.current_energy, 10.0),
			"Escape cancels target selection without spending or discarding")
		await tree.create_timer(HandView.TARGET_FOCUS_TRANSITION_S + 0.03).timeout
		_check_card_focus_visuals(check, hand_view, -1)
		runtime._try_begin_targeting(0)
		var target_right_cancel: InputEventMouseButton = InputEventMouseButton.new()
		target_right_cancel.button_index = MOUSE_BUTTON_RIGHT
		target_right_cancel.pressed = true
		hand_view._input(target_right_cancel)
		check.call(hand_view._targeted_slot == -1 and runtime.deck.card_in_slot(0) == target_card
			and is_equal_approx(runtime.energy.current_energy, 10.0),
			"right-click cancels target selection without spending or discarding")
		await tree.create_timer(HandView.TARGET_FOCUS_TRANSITION_S + 0.03).timeout
		_check_card_focus_visuals(check, hand_view, -1)
	test_viewport.queue_free()
	await tree.process_frame


## Checks the focused card stays clear and every other card fades, blurs and moves down.
## Args:
##   check: shared test reporter.
##   hand_view: active card interface.
##   focused_slot: selected card index, or -1 when no target selection is active.
## Side effects: reports whether all four card visuals match the requested focus state.
static func _check_card_focus_visuals(
	check: Callable,
	hand_view: HandView,
	focused_slot: int
) -> void:
	var all_cards_match: bool = true
	for slot: int in range(hand_view._card_buttons.size()):
		var card_is_clear: bool = focused_slot < 0 or slot == focused_slot
		var expected_y: float = 0.0 if card_is_clear else HandView.TARGET_CARD_DROP_PX
		var expected_alpha: float = 1.0 if card_is_clear else HandView.TARGET_CARD_DIM_ALPHA
		var expected_blur: float = 0.0 if card_is_clear else HandView.TARGET_CARD_BLUR_RADIUS_PX
		all_cards_match = (
			all_cards_match
			and is_equal_approx(hand_view._card_buttons[slot].position.y, expected_y)
			and is_equal_approx(hand_view._card_buttons[slot].modulate.a, expected_alpha)
			and is_equal_approx(
				float(hand_view._card_blur_materials[slot].get_shader_parameter("blur_radius_px")),
				expected_blur
			)
		)
	check.call(all_cards_match, "target focus dims, blurs, shifts, and restores the hand as expected")


## Sends the click activation signal from one hand button.
## Args:
##   button: card button whose click signal is emitted.
## Side effects: exercises the button-to-hand request connection.
static func _send_card_click(button: Button) -> void:
	button.pressed.emit()


## Sends a complete left-click at a screen point while a target cursor is active.
## Args:
##   hand_view: card interface currently waiting for a world target.
##   screen_position: viewport position to click.
## Side effects: confirms the target when it lies in the gameplay area.
static func _send_target_click(hand_view: HandView, screen_position: Vector2) -> void:
	for pressed: bool in [true, false]:
		var mouse_event: InputEventMouseButton = InputEventMouseButton.new()
		mouse_event.button_index = MOUSE_BUTTON_LEFT
		mouse_event.pressed = pressed
		mouse_event.position = screen_position
		mouse_event.global_position = screen_position
		hand_view._input(mouse_event)


## Tallies every occupied card across disjoint deck zones by stable ID.
## Args:
##   deck: deck whose zones should be checked.
## Returns: counts for each card ID, excluding empty hand slots.
static func _zone_counts(deck: Deck) -> Dictionary:
	var counts: Dictionary = {}
	for card: CardData in deck.hand:
		_add_card_count(counts, card)
	for card: CardData in deck.draw_pile:
		_add_card_count(counts, card)
	for card: CardData in deck.discard_pile:
		_add_card_count(counts, card)
	return counts


## Increments a card type count while ignoring empty hand slots.
## Args:
##   counts: mutable dictionary keyed by CardData ID.
##   card: card resource to tally, or null for an empty slot.
## Side effects: updates counts when card is non-null.
static func _add_card_count(counts: Dictionary, card: CardData) -> void:
	if card == null:
		return
	counts[card.card_id] = int(counts.get(card.card_id, 0)) + 1
