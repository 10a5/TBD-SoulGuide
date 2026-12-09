extends RefCounted
## Focused checks for card transitions and the main-scene transaction route.

const ActionStateMachineScript = preload("res://scripts/actions/action_state_machine.gd")


## Runs transition rules and one UI-to-character integration check.
## Args:
##   check: shared test reporter accepting condition and label.
##   tree: active scene tree used to instantiate the main scene.
## Side effects: creates a temporary main scene, exercises card requests, and awaits Roll physics.
static func run(check: Callable, tree: SceneTree) -> void:
	_test_chains(check)
	_test_mouse_attack_direction(check)
	_test_roll_accepts_any_card(check)
	_test_locked_and_charge_states(check)
	_test_airborne_limits_and_shield(check)
	_test_all_cards_and_attack_timing(check)
	await _test_main_scene_route(check, tree)


## Checks Punch to Roll, Blink to attack, and the one-attack Roll limit.
## Args:
##   check: shared test reporter.
static func _test_chains(check: Callable) -> void:
	print("CardActionStateMachine chains")
	var machine: ActionStateMachine = ActionStateMachineScript.new()
	var punch: CardData = CardCatalog.find_by_id(&"slash")
	var inserted_attack: CardData = CardCatalog.find_by_id(&"punch")
	var roll: CardData = CardCatalog.find_by_id(&"roll")
	var blink: CardData = CardCatalog.find_by_id(&"blink")
	check.call(machine.begin_card(punch, Vector3.FORWARD, true), "Punch starts from idle")
	check.call(machine.begin_card(roll, Vector3.RIGHT, true), "Punch can chain into Roll")
	check.call(machine.action_direction.is_equal_approx(Vector3.RIGHT), "Roll locks its chosen direction")
	check.call(machine.begin_card(inserted_attack, Vector3.BACK, true), "first attack inserts into Roll")
	check.call(machine.action_direction.is_equal_approx(Vector3.RIGHT), "Roll movement keeps its locked direction")
	check.call(machine.roll_attack_direction.is_equal_approx(Vector3.BACK), "inserted attack keeps its independent aim direction")
	check.call(not machine.can_accept_card(punch), "Roll rejects a second attack card")
	check.call(not machine.can_accept_card(CardCatalog.find_by_id(&"dash_slash")), "Roll rejects a second hybrid attack card")
	check.call(machine.can_accept_card(CardCatalog.find_by_id(&"shield")), "Shield can be used during Roll")
	check.call(machine.can_accept_card(CardCatalog.find_by_id(&"jet_jump")), "Roll allows a movement action after an attack insert")
	var shield: CardData = CardCatalog.find_by_id(&"shield")
	check.call(machine.begin_card(shield, Vector3.FORWARD, true), "Shield resolves without interrupting Roll")
	check.call(machine.state == ActionStateMachineScript.State.ROLL, "Shield leaves the active Roll unchanged")
	machine = ActionStateMachineScript.new()
	check.call(machine.begin_card(blink, Vector3.FORWARD, true), "Short Blink starts from idle")
	check.call(machine.begin_card(punch, Vector3.FORWARD, true), "Punch can follow Short Blink immediately")


## Checks cursor aim projection math and its safe fallback directions.
## Args:
##   check: shared test reporter accepting condition and label.
static func _test_mouse_attack_direction(check: Callable) -> void:
	print("Mouse attack direction")
	var origin: Vector3 = Vector3(2.0, 4.0, -3.0)
	var right_point: Vector3 = origin + Vector3(7.0, 2.0, 0.0)
	var right_direction: Vector3 = PlayerController.compute_aim_direction(
		origin, right_point, Vector3.FORWARD
	)
	check.call(right_direction.is_equal_approx(Vector3.RIGHT), "mouse world point produces a horizontal attack direction")
	var close_point_direction: Vector3 = PlayerController.compute_aim_direction(
		origin, origin + Vector3.UP, Vector3.LEFT
	)
	check.call(close_point_direction.is_equal_approx(Vector3.LEFT), "near-zero ground aim uses the current action fallback")
	var zero_fallback_direction: Vector3 = PlayerController.compute_aim_direction(
		origin, origin, Vector3.ZERO
	)
	check.call(zero_fallback_direction.is_equal_approx(Vector3.FORWARD), "zero fallback resolves to the model's default forward")
	var machine: ActionStateMachine = ActionStateMachineScript.new()
	var requested_directions: Array[Vector3] = []
	machine.attack_requested.connect(func(_card: CardData, direction: Vector3) -> void:
		requested_directions.append(direction)
	)
	var punch: CardData = CardCatalog.find_by_id(&"punch")
	machine.begin_card(punch, Vector3.FORWARD, true, Vector3.LEFT)
	check.call(requested_directions.size() == 1 and requested_directions[0].is_equal_approx(Vector3.LEFT),
		"attack event uses the mouse aim rather than the movement direction")


## Checks every catalog card can be played during Roll and keeps its own action behavior.
## Args:
##   check: shared test reporter.
## Side effects: creates isolated state machines and starts each catalog action after Roll.
static func _test_roll_accepts_any_card(check: Callable) -> void:
	print("CardActionStateMachine Roll action inserts")
	for card: CardData in CardCatalog.all_cards():
		var machine: ActionStateMachine = ActionStateMachineScript.new()
		var attack_directions: Array[Vector3] = []
		machine.attack_requested.connect(func(_requested_card: CardData, attack_direction: Vector3) -> void:
			attack_directions.append(attack_direction)
		)
		check.call(machine.begin_card(CardCatalog.find_by_id(&"roll"), Vector3.LEFT, true), "Roll starts before %s" % card.card_id)
		check.call(machine.can_accept_card(card), "Roll accepts %s" % card.card_id)
		check.call(machine.begin_card(card, Vector3.FORWARD, true, Vector3.BACK), "%s starts during Roll" % card.card_id)
		var is_attack_card: bool = card.category in [&"attack", &"hybrid"]
		var has_overlay_motion: bool = card.card_id in [&"punch", &"slash", &"sweep", &"shot", &"front_kick"]
		var expected_action_direction: Vector3 = Vector3.BACK if is_attack_card and not has_overlay_motion else Vector3.LEFT
		check.call(machine.action_direction.is_equal_approx(expected_action_direction),
			"%s preserves Roll travel or takes over along its attack aim" % card.card_id)
		if is_attack_card and card.card_id not in [&"front_kick", &"charged_slash", &"dive_slash"]:
			check.call(not attack_directions.is_empty() and attack_directions[0].is_equal_approx(Vector3.BACK),
				"%s attack event uses the cursor aim" % card.card_id)
		elif card.card_id == &"front_kick":
			check.call(machine.roll_inserted_attack_direction.is_equal_approx(Vector3.BACK),
				"Spinning Kick saves the cursor aim until its delayed hit")
		match card.card_id:
			&"punch", &"slash", &"sweep", &"shot", &"front_kick", &"shield", &"roll":
				check.call(machine.state == ActionStateMachineScript.State.ROLL, "%s keeps or restarts Roll" % card.card_id)
			&"blink":
				check.call(machine.state == ActionStateMachineScript.State.IDLE, "Blink exits Roll for its displacement")
			&"charged_slash":
				check.call(machine.state == ActionStateMachineScript.State.CHARGING, "Charged Heavy Strike enters charge")
			&"dash_slash":
				check.call(machine.state == ActionStateMachineScript.State.DASH, "Dash Punch enters its dash")
			&"jet_jump", &"airborne_slash":
				check.call(machine.state == ActionStateMachineScript.State.AIR_MOVE, "%s enters air movement" % card.card_id)
			&"dive_slash":
				check.call(machine.state == ActionStateMachineScript.State.DIVE, "Dive Slash enters its dive")
	var dash_machine: ActionStateMachine = ActionStateMachineScript.new()
	var dash: CardData = CardCatalog.find_by_id(&"dash_slash")
	dash_machine.begin_card(CardCatalog.find_by_id(&"roll"), Vector3.RIGHT, true)
	dash_machine.begin_card(dash, Vector3.BACK, true)
	check.call(is_equal_approx(dash_machine.horizontal_velocity_for_step(dash.duration_s).length(), dash.horizontal_speed_mps),
			"Roll to Dash Punch uses the Dash Punch speed")


## Checks Spinning Kick locks and Roll-only Kick insertion, plus charged cancellation.
## Args:
##   check: shared test reporter.
static func _test_locked_and_charge_states(check: Callable) -> void:
	print("CardActionStateMachine locks")
	var machine: ActionStateMachine = ActionStateMachineScript.new()
	var kick: CardData = CardCatalog.find_by_id(&"front_kick")
	var roll: CardData = CardCatalog.find_by_id(&"roll")
	var charged: CardData = CardCatalog.find_by_id(&"charged_slash")
	check.call(machine.begin_card(kick, Vector3.FORWARD, true), "Spinning Kick begins")
	check.call(not machine.can_accept_card(CardCatalog.find_by_id(&"blink")), "Spinning Kick rejects other movement cards")
	check.call(not machine.can_accept_card(roll), "Spinning Kick cannot be cancelled by Roll")
	check.call(not machine.can_accept_card(CardCatalog.find_by_id(&"shield")), "Spinning Kick rejects Shield during its lock")
	machine.advance(kick.duration_s, true, 0.0)
	check.call(machine.can_accept_card(roll), "Spinning Kick unlocks after its authored duration")
	var roll_kick_machine: ActionStateMachine = ActionStateMachineScript.new()
	var requested_attack_ids: Array[StringName] = []
	var requested_attack_directions: Array[Vector3] = []
	var finished_attack_ids: Array[StringName] = []
	roll_kick_machine.attack_requested.connect(func(card: CardData, _direction: Vector3) -> void:
		requested_attack_ids.append(card.card_id)
	)
	roll_kick_machine.attack_requested.connect(func(_card: CardData, direction: Vector3) -> void:
		requested_attack_directions.append(direction)
	)
	roll_kick_machine.card_action_finished.connect(func(card_id: StringName) -> void:
		finished_attack_ids.append(card_id)
	)
	check.call(roll_kick_machine.begin_card(roll, Vector3.RIGHT, true), "Roll begins before the inserted Spinning Kick")
	check.call(roll_kick_machine.begin_card(kick, Vector3.BACK, true), "Spinning Kick can be inserted during Roll")
	check.call(roll_kick_machine.state == ActionStateMachineScript.State.ROLL, "inserted Kick preserves the Roll state")
	check.call(roll_kick_machine.active_card == roll, "Roll remains the movement-owning card")
	check.call(roll_kick_machine.action_direction.is_equal_approx(Vector3.RIGHT), "inserted Kick keeps the Roll-locked direction")
	check.call(not roll_kick_machine.can_accept_card(roll), "inserted Kick locks out Roll")
	check.call(not roll_kick_machine.can_accept_card(CardCatalog.find_by_id(&"shield")), "inserted Kick locks out Shield")
	check.call(requested_attack_ids.is_empty(), "inserted Spinning Kick waits for its 0.8 s impact")
	roll_kick_machine.advance(roll.duration_s, true, 0.0)
	check.call(roll_kick_machine.state == ActionStateMachineScript.State.LOCKED, "Kick remains locked after Roll movement ends")
	check.call(roll_kick_machine.active_card == kick, "Kick owns the remaining lock after Roll ends")
	check.call(not roll_kick_machine.can_accept_card(charged), "post-Roll Kick recovery rejects every card")
	check.call(requested_attack_ids.is_empty(), "Kick has not hit at the 0.44 s Roll boundary")
	roll_kick_machine.advance(kick.duration_s - roll.duration_s, true, 0.0)
	check.call(requested_attack_ids == [&"front_kick"], "inserted Kick hits once at its authored 0.8 s duration")
	check.call(requested_attack_directions == [Vector3.BACK], "delayed Spinning Kick uses its saved mouse direction")
	check.call(finished_attack_ids.count(&"front_kick") == 1, "inserted Kick reports completion only once")
	check.call(roll_kick_machine.state == ActionStateMachineScript.State.IDLE, "Kick unlocks after the 0.8 s action")
	check.call(roll_kick_machine.can_accept_card(roll), "cards are accepted again when inserted Kick ends")
	check.call(machine.begin_card(charged, Vector3.FORWARD, true), "Charged Heavy Strike begins")
	check.call(not machine.can_accept_card(kick), "attack cards cannot replace a charged attack")
	check.call(machine.can_accept_card(roll), "movement cards can cancel the charged attack")
	check.call(machine.begin_card(roll, Vector3.LEFT, true), "Roll cancels the charge and starts")
	check.call(machine.state == ActionStateMachineScript.State.ROLL, "movement cancellation leaves Roll active")
	var expected_speed: float = roll.distance_m / roll.duration_s
	var roll_velocity: Vector3 = machine.horizontal_velocity_for_step(roll.duration_s)
	check.call(is_equal_approx(roll_velocity.length() * roll.duration_s, roll.distance_m), "Roll velocity covers its authored distance")
	check.call(is_equal_approx(roll_velocity.length(), expected_speed), "Roll speed derives from CardData distance and duration")


## Checks airborne use limits, landing reset, and timed shield decay.
## Args:
##   check: shared test reporter.
static func _test_airborne_limits_and_shield(check: Callable) -> void:
	print("CardActionStateMachine airborne and shield")
	var machine: ActionStateMachine = ActionStateMachineScript.new()
	var jet_jump: CardData = CardCatalog.find_by_id(&"jet_jump")
	var aerial_slash: CardData = CardCatalog.find_by_id(&"airborne_slash")
	var shield: CardData = CardCatalog.find_by_id(&"shield")
	check.call(machine.begin_card(jet_jump, Vector3.FORWARD, true), "Jet Jump starts")
	machine.advance(jet_jump.duration_s, false, jet_jump.vertical_speed_mps)
	check.call(not machine.can_accept_card(jet_jump), "Jet Jump is limited to once per airborne period")
	check.call(machine.begin_card(aerial_slash, Vector3.FORWARD, false), "Aerial Slash can follow Jet Jump")
	machine.advance(aerial_slash.duration_s, false, aerial_slash.vertical_speed_mps)
	check.call(not machine.can_accept_card(aerial_slash), "Aerial Slash is limited to once per airborne period")
	machine.advance(1.0 / 60.0, true, 0.0)
	check.call(machine.can_accept_card(jet_jump) and machine.can_accept_card(aerial_slash), "landing resets both airborne card limits")
	check.call(machine.begin_card(shield, Vector3.FORWARD, true), "Generate Shield starts")
	check.call(is_equal_approx(machine.shield_points, 10.0), "Shield applies its CardData points")
	check.call(machine.begin_card(shield, Vector3.FORWARD, true), "a second Shield card can stack")
	check.call(is_equal_approx(machine.shield_points, 20.0), "Shield points stack additively")
	machine.advance(shield.shield_decay_interval_s, true, 0.0)
	check.call(is_equal_approx(machine.shield_points, 19.0), "stacked Shield decays by the CardData amount after one interval")


## Checks that every catalog card starts and delayed attacks resolve at their data timing.
## Args:
##   check: shared test reporter.
static func _test_all_cards_and_attack_timing(check: Callable) -> void:
	print("CardActionStateMachine card dispatch")
	for card: CardData in CardCatalog.all_cards():
		var machine: ActionStateMachine = ActionStateMachineScript.new()
		check.call(machine.begin_card(card, Vector3.FORWARD, true), "%s starts from idle" % card.card_id)
		check.call(machine.last_card_id == card.card_id, "%s is recorded by the action state" % card.card_id)
	var delayed_ids: Array[StringName] = []
	var delayed_directions: Array[Vector3] = []
	var timing_machine: ActionStateMachine = ActionStateMachineScript.new()
	timing_machine.attack_requested.connect(func(card: CardData, direction: Vector3) -> void:
		delayed_ids.append(card.card_id)
		delayed_directions.append(direction)
	)
	var kick: CardData = CardCatalog.find_by_id(&"front_kick")
	var charged: CardData = CardCatalog.find_by_id(&"charged_slash")
	timing_machine.begin_card(kick, Vector3.FORWARD, true)
	check.call(delayed_ids.is_empty(), "Spinning Kick waits through its locked wind-up")
	timing_machine.advance(kick.duration_s, true, 0.0)
	check.call(delayed_ids == [&"front_kick"], "Spinning Kick requests its attack at the authored duration")
	timing_machine.begin_card(charged, Vector3.FORWARD, true, Vector3.LEFT)
	timing_machine.advance(charged.duration_s - 1.0 / 60.0, false, 1.0)
	check.call(delayed_ids.size() == 1, "Charged Heavy Strike remains charging before its final physics tick")
	timing_machine.advance(1.0 / 60.0, false, 1.0)
	check.call(delayed_ids.size() == 2 and delayed_ids[1] == &"charged_slash", "Charged Heavy Strike resolves within one physics tick of CardData duration")
	check.call(delayed_directions[1].is_equal_approx(Vector3.LEFT), "Charged Heavy Strike resolves along its saved mouse direction")
	var dash: CardData = CardCatalog.find_by_id(&"dash_slash")
	var dash_machine: ActionStateMachine = ActionStateMachineScript.new()
	dash_machine.begin_card(dash, Vector3.RIGHT, false)
	var dash_velocity: Vector3 = dash_machine.horizontal_velocity_for_step(dash.duration_s)
	check.call(is_equal_approx(dash_velocity.length(), dash.horizontal_speed_mps), "Dash Punch uses its CardData speed")
	check.call(is_equal_approx(dash_velocity.length() * dash.duration_s, dash.distance_m), "Dash Punch reaches its CardData distance")
	var dive: CardData = CardCatalog.find_by_id(&"dive_slash")
	timing_machine.begin_card(dive, Vector3.FORWARD, true, Vector3.RIGHT)
	check.call(not timing_machine.dive_descending, "grounded Dive Slash begins with its CardData hop")
	timing_machine.advance(dive.startup_duration_s, false, dive.startup_vertical_speed_mps)
	check.call(timing_machine.dive_descending, "Dive Slash begins its downward phase after the authored startup")
	timing_machine.resolve_dive_landing()
	check.call(delayed_ids.size() == 3 and delayed_ids[2] == &"dive_slash", "Dive Slash requests its attack on landing")
	check.call(delayed_directions[2].is_equal_approx(Vector3.RIGHT), "Dive Slash landing attack uses the mouse direction")


## Checks a clicked card routes through action preflight before resource commit.
## Args:
##   check: shared test reporter.
##   tree: active scene tree used to add and remove the temporary scene.
## Side effects: checks click aiming and card rejection, inserts Kick during Roll, and awaits movement.
static func _test_main_scene_route(check: Callable, tree: SceneTree) -> void:
	print("Main card-to-character route")
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	check.call(packed != null, "main scene loads with the action router")
	if packed == null:
		return
	var main: Node = packed.instantiate()
	tree.root.add_child(main)
	await tree.process_frame
	var runtime: CardRuntime = main.get_node("Cards") as CardRuntime
	var player: PlayerController = main.get_node("Player") as PlayerController
	var encounter: EnemyEncounter = main.get_node("EnemyEncounter") as EnemyEncounter
	if runtime == null or player == null:
		check.call(false, "main scene resolves runtime and player")
		main.queue_free()
		return
	check.call(encounter != null and encounter._combat_vfx != null,
		"main encounter owns the shared Paper Theatre combat effects")
	var teleport_resolutions: Array[Array] = []
	player.teleport_resolved.connect(func(source: Vector3, destination: Vector3, card_id: StringName) -> void:
		teleport_resolutions.append([source, destination, card_id])
	)
	var camera: Camera3D = main.get_viewport().get_camera_3d()
	check.call(camera != null, "main scene provides a camera for mouse aim projection")
	if camera != null:
		var projected_aim_screen: Vector2 = camera.unproject_position(player.global_position + Vector3.LEFT * 5.0)
		var projected_aim_direction: Vector3 = player.get_mouse_aim_direction(projected_aim_screen)
		check.call(projected_aim_direction.dot(Vector3.LEFT) > 0.99,
			"camera mouse projection resolves the expected world attack direction")
	var clicked_attack_directions: Array[Vector3] = []
	player.attack_requested.connect(func(_card: CardData, direction: Vector3) -> void:
		clicked_attack_directions.append(direction)
	)
	player.facing_direction = Vector3.LEFT
	player._move_direction = Vector3.RIGHT
	runtime.deck.hand[0] = CardCatalog.find_by_id(&"punch")
	runtime.deck.changed.emit()
	_request_card_play(runtime, 0)
	check.call(clicked_attack_directions == [Vector3.LEFT],
		"direct click releases its attack along the character's facing direction")
	check.call(int(encounter._combat_vfx.call("active_effect_count")) > 0,
		"resolved player attack creates its procedural paper sweep")
	var buttons: Array[Node] = runtime.get_node("HandView").find_children("*", "Button", true, false)
	check.call(buttons.size() == Deck.HAND_SIZE, "main scene has four hand buttons")
	if buttons.size() != Deck.HAND_SIZE:
		main.queue_free()
		return
	runtime.deck.hand[0] = CardCatalog.find_by_id(&"roll")
	runtime.deck.hand[1] = CardCatalog.find_by_id(&"front_kick")
	runtime.deck.hand[2] = CardCatalog.find_by_id(&"punch")
	runtime.deck.changed.emit()
	var energy_before: float = runtime.energy.current_energy
	_request_card_play(runtime, 0)
	check.call(runtime.deck.discard_pile.has(CardCatalog.find_by_id(&"roll")), "accepted Roll is discarded after action preflight")
	check.call(player.action_state_machine.state == ActionStateMachineScript.State.ROLL, "accepted Roll starts the movement state")
	var energy_after_roll: float = runtime.energy.current_energy
	check.call(is_equal_approx(energy_after_roll, energy_before - 3.0), "Roll spends exactly its report cost")
	_request_card_play(runtime, 1)
	check.call(runtime.deck.discard_pile.has(CardCatalog.find_by_id(&"front_kick")), "Spinning Kick is accepted as a Roll insert")
	check.call(player.action_state_machine.state == ActionStateMachineScript.State.ROLL, "inserted Kick leaves Roll movement active")
	check.call(is_equal_approx(runtime.energy.current_energy, energy_after_roll - 2.0), "inserted Kick spends its report cost")
	_request_card_play(runtime, 2)
	check.call(runtime.deck.card_in_slot(2) == CardCatalog.find_by_id(&"punch"), "Spinning Kick in Roll rejects later cards without discarding them")
	check.call(is_equal_approx(runtime.energy.current_energy, energy_after_roll - 2.0), "post-Kick card rejection spends no energy")
	var visual: SoulGuideVisual = player.get_node("SoulGuideModel") as SoulGuideVisual
	check.call(visual.get_full_clip() == &"roll" and visual.get_upper_clip() == &"lantern_whirl", "inserted Kick layers over Roll's full-body clip")
	var position_before_roll: Vector3 = player.global_position
	for _physics_step: int in range(8):
		await tree.physics_frame
	check.call(player.global_position.distance_to(position_before_roll) > 0.25, "Roll moves the character through PlayerController physics")
	for _physics_step: int in range(60):
		if player.action_state_machine.state != ActionStateMachineScript.State.ROLL:
			break
		await tree.physics_frame
	check.call(player.action_state_machine.state == ActionStateMachineScript.State.LOCKED,
			"Spinning Kick stays locked after Roll movement ends (state=%d, %.3f s left)" % [
				player.action_state_machine.state, player.action_state_machine.state_time_left])
	var locked_energy: float = runtime.energy.current_energy
	runtime.deck.hand[0] = CardCatalog.find_by_id(&"roll")
	runtime.deck.changed.emit()
	var locked_discard_count: int = runtime.deck.discard_pile.size()
	_request_card_play(runtime, 0)
	check.call(runtime.deck.card_in_slot(0) == CardCatalog.find_by_id(&"roll"), "post-Roll Kick rejects Roll without discarding it")
	check.call(runtime.deck.discard_pile.size() == locked_discard_count, "rejected Roll leaves the discard pile unchanged")
	check.call(is_equal_approx(runtime.energy.current_energy, locked_energy), "rejected Roll spends no energy")
	_request_card_play(runtime, 2)
	check.call(runtime.deck.card_in_slot(2) == CardCatalog.find_by_id(&"punch"), "post-Roll Kick lock keeps the attack card")
	check.call(is_equal_approx(runtime.energy.current_energy, locked_energy), "post-Roll Kick lock spends no energy")
	for _physics_step: int in range(60):
		if player.action_state_machine.state == ActionStateMachineScript.State.IDLE:
			break
		await tree.physics_frame
	check.call(player.action_state_machine.state == ActionStateMachineScript.State.IDLE, "inserted Kick unlocks at its 0.8 s action end")
	runtime.energy.restore(10.0)
	runtime.deck.hand[0] = CardCatalog.find_by_id(&"roll")
	runtime.deck.hand[1] = CardCatalog.find_by_id(&"jet_jump")
	runtime.deck.changed.emit()
	_request_card_play(runtime, 0)
	var roll_direction: Vector3 = player.action_state_machine.action_direction
	_request_card_play(runtime, 1)
	check.call(player.action_state_machine.state == ActionStateMachineScript.State.AIR_MOVE,
			"Jet Jump takes over Roll through the main card route")
	check.call(player.action_state_machine.action_direction.is_equal_approx(roll_direction),
			"Jet Jump through Roll keeps the locked direction")
	check.call(player.velocity.y > 0.0, "Jet Jump through Roll applies its upward impulse")
	runtime.energy.restore(10.0)
	runtime.deck.hand[0] = CardCatalog.find_by_id(&"roll")
	runtime.deck.hand[2] = CardCatalog.find_by_id(&"blink")
	runtime.deck.changed.emit()
	_request_card_play(runtime, 0)
	var blink_start: Vector3 = player.global_position
	var blink_direction: Vector3 = player.action_state_machine.action_direction
	_request_card_play(runtime, 2)
	check.call(player.action_state_machine.state == ActionStateMachineScript.State.IDLE,
			"Short Blink takes over Roll through the main card route")
	check.call(player.action_state_machine.action_direction.is_equal_approx(blink_direction),
			"Short Blink through Roll keeps the locked direction")
	await tree.physics_frame
	var blink_displacement: Vector3 = player.global_position - blink_start
	check.call(blink_displacement.dot(blink_direction) > 0.5, "Short Blink through Roll moves along the locked direction")
	runtime.energy.restore(10.0)
	runtime.deck.hand[0] = CardCatalog.find_by_id(&"roll")
	runtime.deck.hand[1] = CardCatalog.find_by_id(&"dash_slash")
	runtime.deck.changed.emit()
	player.global_position = Vector3.ZERO
	player.velocity = Vector3.ZERO
	player.facing_direction = Vector3.RIGHT
	_request_card_play(runtime, 0)
	var dash_start: Vector3 = player.global_position
	var dash_direction: Vector3 = player.action_state_machine.action_direction
	_request_card_play(runtime, 1)
	check.call(player.action_state_machine.state == ActionStateMachineScript.State.DASH,
			"Dash Punch takes over Roll through the main card route")
	check.call(is_equal_approx(player.action_state_machine.movement_speed_mps,
			CardCatalog.find_by_id(&"dash_slash").horizontal_speed_mps), "Roll to Dash Punch uses its authored speed")
	for _physics_step: int in range(5):
		await tree.physics_frame
	var dash_displacement: Vector3 = player.global_position - dash_start
	check.call(dash_displacement.dot(dash_direction) > 0.2,
			"Dash Punch through Roll moves in the locked direction (move=%s, dir=%s, dot=%.3f)" % [
				dash_displacement, dash_direction, dash_displacement.dot(dash_direction)])
	for _physics_step: int in range(30):
		if player.action_state_machine.state == ActionStateMachineScript.State.IDLE:
			break
		await tree.physics_frame
	player.global_position = Vector3(-6.0, 0.0, 1.2)
	player.velocity = Vector3.ZERO
	var camera_rig: Node3D = main.get_node("CameraRig") as Node3D
	camera_rig.global_position = Vector3(-6.0, 0.0, 1.2)
	await tree.process_frame
	var target_card: CardData = CardCatalog.find_by_id(&"cursor_blink")
	teleport_resolutions.clear()
	runtime.deck.hand[0] = target_card
	runtime.deck.changed.emit()
	runtime.energy.restore(10.0)
	var target_energy_before: float = runtime.energy.current_energy
	var target_discard_before: int = runtime.deck.discard_pile.size()
	runtime._try_begin_targeting(0)
	var hand_view: HandView = runtime.get_node("HandView") as HandView
	check.call(hand_view._targeted_slot == 0 and hand_view._aim_cursor != null,
		"Cursor Blink enters the target step through the action router")
	check.call(runtime.deck.card_in_slot(0) == target_card
		and is_equal_approx(runtime.energy.current_energy, target_energy_before)
		and runtime.deck.discard_pile.size() == target_discard_before,
		"target confirmation is required before spending or discarding Cursor Blink")
	if camera != null:
		var target_world_position: Vector3 = player.global_position + Vector3(0.0, 0.0, -2.5)
		var target_screen_position: Vector2 = camera.unproject_position(target_world_position)
		var projected_destination: Variant = player.project_mouse_to_ground(target_screen_position)
		check.call(projected_destination is Vector3, "cursor screen point projects to a ground destination")
		hand_view._end_card_interaction()
		runtime._try_play_card(0, target_screen_position)
		check.call(hand_view._targeted_slot == -1
			and runtime.deck.discard_pile.has(target_card)
			and is_equal_approx(runtime.energy.current_energy, target_energy_before - float(target_card.energy_cost)),
			"ground-target request commits Cursor Blink through the main route")
		for physics_step: int in range(2):
			if not player._has_pending_teleport:
				break
			await tree.physics_frame
		if projected_destination is Vector3:
			var teleport_error_m: float = player.global_position.distance_to(projected_destination)
			check.call(teleport_error_m < 0.15,
				"Cursor Blink moves the player to the clicked ground point (error %.3f m)" % teleport_error_m)
		check.call(teleport_resolutions.size() == 1
			and teleport_resolutions[0][2] == &"cursor_blink",
			"Cursor Blink reports its resolved source and collision-limited destination")
		check.call(int(encounter._combat_vfx.call("active_effect_count")) >= 3,
			"Cursor Blink creates two endpoint rings and a spirit-thread trail")
	main.queue_free()
	await tree.process_frame


## Sends a test card request through CardRuntime without synthesizing OS mouse events.
## Args:
##   runtime: active card runtime connected to the main-scene action router.
##   slot: zero-based hand slot to play.
## Side effects: requests the card with an invalid aim point so tests use movement/facing fallback.
static func _request_card_play(runtime: CardRuntime, slot: int) -> void:
	runtime._try_play_card(slot, Vector2(-1.0, -1.0))
