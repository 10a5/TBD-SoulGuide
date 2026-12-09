class_name ActionStateMachine
extends RefCounted
## Owns card-action transitions and timers; PlayerController applies its motion.

enum State { IDLE, LOCKED, ROLL, DASH, CHARGING, AIR_MOVE, DIVE }

# ROLL_ATTACK_CARD_IDS: immediate attack inserts still accepted during Dive.
const ROLL_ATTACK_CARD_IDS: Array[StringName] = [
	&"punch", &"slash", &"sweep", &"front_kick", &"shot"
]
# ROLL_OVERLAY_ATTACK_CARD_IDS: attacks that leave Roll's movement state active.
const ROLL_OVERLAY_ATTACK_CARD_IDS: Array[StringName] = [&"punch", &"slash", &"sweep", &"shot"]
const ATTACK_CARD_CATEGORIES: Array[StringName] = [&"attack", &"hybrid"]

signal card_action_started(card: CardData, direction: Vector3)
signal card_action_finished(card_id: StringName)
signal attack_requested(card: CardData, direction: Vector3)
signal shield_changed(current_points: float)

var state: State = State.IDLE
var active_card: CardData
var last_card_id: StringName = &""
var action_direction: Vector3 = Vector3.FORWARD
# roll_attack_direction: cursor aim kept separate from the Roll's locked travel vector.
var roll_attack_direction: Vector3 = Vector3.FORWARD
# roll_inserted_attack_direction: saved cursor aim for delayed Spinning Kick impact.
var roll_inserted_attack_direction: Vector3 = Vector3.FORWARD
# state_time_left: remaining duration of a timed action (s).
# movement_speed_mps: horizontal speed owned by the current card action (m/s).
var state_time_left: float = 0.0
var movement_speed_mps: float = 0.0
# roll_attack_used: whether the current Roll already accepted its one attack insert.
# jet_jump_used / airborne_slash_used: per-airborne-period card-use limits.
var roll_attack_used: bool = false
# roll_inserted_attack / timer: delayed Spinning Kick and its remaining time (s).
var roll_inserted_attack: CardData
var roll_inserted_attack_time_left: float = 0.0
var jet_jump_used: bool = false
var airborne_slash_used: bool = false
var dive_startup_time_left: float = 0.0
var dive_descending: bool = false
var shield_points: float = 0.0
var shield_decay_interval_s: float = 0.0
var shield_decay_points: int = 0

var _shield_decay_elapsed_s: float = 0.0
# _locked_attack_resolved: prevents an inserted Kick from firing twice when its timer
# and the remaining post-Roll lock end on the same physics tick.
var _locked_attack_resolved: bool = false


## Checks whether a card can begin in the current state, including Roll action chains.
## Args:
##   card: card resource requested by the hand.
## Returns: true when the action transition is legal and has no side effects.
func can_accept_card(card: CardData) -> bool:
	if card == null:
		return false
	if roll_inserted_attack != null:
		return false
	if state == State.LOCKED:
		return false
	if card.card_id == &"shield":
		return true
	if card.card_id == &"jet_jump" and jet_jump_used:
		return false
	if card.card_id == &"airborne_slash" and airborne_slash_used:
		return false
	if state == State.ROLL:
		return not (card.category in ATTACK_CARD_CATEGORIES and roll_attack_used)
	if state == State.DASH:
		return false
	if state == State.DIVE:
		return card.card_id in ROLL_ATTACK_CARD_IDS or card.card_id in [&"roll", &"blink"]
	if state == State.CHARGING:
		return card.category == &"movement"
	return true


## Starts an accepted card action and records its direction and timers.
## Args:
##   card: accepted card whose data drives the action.
##   direction: world-space movement direction on the XZ plane.
##   is_on_floor: whether the character is grounded when the card starts.
##   attack_direction: cursor aim direction for attack or hybrid cards.
## Returns: true when the card action is started, otherwise false with no changes.
## Side effects: updates action state and emits action, attack, or shield signals.
func begin_card(
	card: CardData,
	direction: Vector3,
	is_on_floor: bool,
	attack_direction: Vector3 = Vector3.ZERO
) -> bool:
	if not can_accept_card(card):
		return false
	var previous_state: State = state
	var normalized_direction: Vector3 = Vector3(direction.x, 0.0, direction.z).normalized()
	if normalized_direction.is_zero_approx():
		normalized_direction = Vector3.FORWARD
	var normalized_attack_direction: Vector3 = Vector3(attack_direction.x, 0.0, attack_direction.z).normalized()
	if normalized_attack_direction.is_zero_approx():
		normalized_attack_direction = normalized_direction
	var uses_attack_aim: bool = card.category in ATTACK_CARD_CATEGORIES
	if uses_attack_aim:
		normalized_direction = normalized_attack_direction
	if previous_state == State.ROLL:
		if uses_attack_aim:
			roll_attack_direction = normalized_attack_direction
		else:
			normalized_direction = action_direction
	if card.card_id == &"shield":
		_apply_shield(card)
		last_card_id = card.card_id
		card_action_started.emit(card, normalized_direction)
		return true
	if previous_state == State.CHARGING:
		_clear_action()
	elif previous_state == State.DIVE and card.card_id in [&"roll", &"blink"]:
		_clear_action()
	if previous_state == State.ROLL:
		if card.category in ATTACK_CARD_CATEGORIES:
			roll_attack_used = true
		last_card_id = card.card_id
		if card.card_id == &"front_kick":
			roll_inserted_attack = card
			roll_inserted_attack_time_left = card.duration_s
			roll_inserted_attack_direction = normalized_attack_direction
			card_action_started.emit(card, normalized_direction)
			return true
		if card.card_id in ROLL_OVERLAY_ATTACK_CARD_IDS:
			card_action_started.emit(card, normalized_direction)
			attack_requested.emit(card, normalized_direction)
			return true
		# finished_roll_id: current movement action being replaced by this card.
		var finished_roll_id: StringName = active_card.card_id if active_card != null else &""
		if finished_roll_id != &"":
			card_action_finished.emit(finished_roll_id)
	if previous_state == State.DIVE and card.card_id in ROLL_ATTACK_CARD_IDS:
		last_card_id = card.card_id
		card_action_started.emit(card, normalized_direction)
		attack_requested.emit(card, normalized_direction)
		return true

	active_card = card
	last_card_id = card.card_id
	action_direction = normalized_direction
	state_time_left = 0.0
	_reset_dive_setup()
	match card.card_id:
		&"roll":
			state = State.ROLL
			state_time_left = card.duration_s
			movement_speed_mps = card.distance_m / maxf(card.duration_s, 0.001)
			roll_attack_used = false
		&"front_kick":
			state = State.LOCKED
			state_time_left = card.duration_s
		&"charged_slash":
			state = State.CHARGING
			state_time_left = card.duration_s
		&"dash_slash":
			state = State.DASH
			state_time_left = card.duration_s
			movement_speed_mps = card.horizontal_speed_mps
		&"jet_jump", &"airborne_slash":
			state = State.AIR_MOVE
			state_time_left = card.duration_s
			movement_speed_mps = card.horizontal_speed_mps
			if card.card_id == &"jet_jump":
				jet_jump_used = true
			else:
				airborne_slash_used = true
		&"dive_slash":
			state = State.DIVE
			movement_speed_mps = card.horizontal_speed_mps
			if is_on_floor:
				dive_startup_time_left = card.startup_duration_s
				dive_descending = dive_startup_time_left <= 0.0
			else:
				dive_startup_time_left = 0.0
				dive_descending = true
		_:
			state = State.IDLE

	card_action_started.emit(card, normalized_direction)
	if card.card_id in [&"punch", &"slash", &"sweep", &"shot", &"dash_slash", &"airborne_slash"]:
		attack_requested.emit(card, normalized_direction)
	return true


## Advances timers, shield decay, and airborne-use resets by physics time.
## Args:
##   delta: elapsed physics time in seconds.
##   is_on_floor: whether the character ended the physics step grounded.
##   vertical_velocity_mps: character vertical velocity after collision movement.
## Side effects: may finish an action, resolve a delayed attack, or emit shield changes.
func advance(delta: float, is_on_floor: bool, vertical_velocity_mps: float) -> void:
	var elapsed_s: float = maxf(delta, 0.0)
	_advance_shield_decay(elapsed_s)
	if is_on_floor and vertical_velocity_mps <= 0.0 and state != State.DIVE:
		jet_jump_used = false
		airborne_slash_used = false
	if state == State.DIVE:
		if dive_startup_time_left > 0.0:
			dive_startup_time_left = maxf(0.0, dive_startup_time_left - elapsed_s)
			if dive_startup_time_left <= 0.0:
				dive_descending = true
		return
	if roll_inserted_attack != null:
		roll_inserted_attack_time_left = maxf(0.0, roll_inserted_attack_time_left - elapsed_s)
		if roll_inserted_attack_time_left <= 0.0:
			var inserted_card: CardData = roll_inserted_attack
			attack_requested.emit(inserted_card, roll_inserted_attack_direction)
			_locked_attack_resolved = state == State.LOCKED and active_card == inserted_card
			if not _locked_attack_resolved:
				card_action_finished.emit(inserted_card.card_id)
			roll_inserted_attack = null
			roll_inserted_attack_direction = Vector3.FORWARD
	if state == State.IDLE or state_time_left <= 0.0:
		return
	state_time_left = maxf(0.0, state_time_left - elapsed_s)
	if state_time_left > 0.0:
		return
	var finished_id: StringName = active_card.card_id if active_card != null else &""
	if state == State.ROLL and roll_inserted_attack != null:
		var remaining_kick_time_s: float = roll_inserted_attack_time_left
		var kick_card: CardData = roll_inserted_attack
		card_action_finished.emit(finished_id)
		state = State.LOCKED
		active_card = kick_card
		state_time_left = remaining_kick_time_s
		movement_speed_mps = 0.0
		return
	if state == State.LOCKED or state == State.CHARGING:
		if active_card != null and not _locked_attack_resolved:
			attack_requested.emit(active_card, action_direction)
	_clear_action()
	if finished_id != &"":
		card_action_finished.emit(finished_id)


## Returns the horizontal velocity owned by the current card action.
## Args:
##   delta: upcoming physics step in seconds, used to scale a partial final step.
## Returns: the action's world-space XZ velocity, or zero for non-moving states.
func horizontal_velocity_for_step(delta: float) -> Vector3:
	if not owns_horizontal_movement():
		return Vector3.ZERO
	# step_fraction: share of this physics tick remaining in a finite movement action.
	var step_fraction: float = 1.0
	if state in [State.ROLL, State.DASH, State.AIR_MOVE]:
		if delta <= 0.0:
			return Vector3.ZERO
		step_fraction = minf(delta, state_time_left) / delta
	return action_direction * movement_speed_mps * step_fraction


## Reports whether the current card action owns horizontal movement this step.
## Returns: true for roll, lock, dash, air movement, and dive states.
func owns_horizontal_movement() -> bool:
	return state in [State.LOCKED, State.ROLL, State.DASH, State.AIR_MOVE, State.DIVE]


## Reports whether this card was inserted into the currently active Roll.
## Args:
##   card: card to check against the accepted Roll insert.
## Returns: true while its one-shot should animate over the Roll pose.
func is_attack_inserted_in_roll(card: CardData) -> bool:
	return state == State.ROLL and card != null and roll_inserted_attack == card


## Completes a dive after the character collides with the floor.
## Side effects: emits the landing attack and clears the dive state and air-use flags.
func resolve_dive_landing() -> void:
	if state != State.DIVE or not dive_descending or active_card == null:
		return
	attack_requested.emit(active_card, action_direction)
	var finished_id: StringName = active_card.card_id
	_clear_action()
	jet_jump_used = false
	airborne_slash_used = false
	card_action_finished.emit(finished_id)


## Adds the card's shield value without interrupting the active action.
## Args:
##   card: shield card whose points and decay values are applied.
## Side effects: updates the shield pool and emits its new value.
func _apply_shield(card: CardData) -> void:
	if shield_points <= 0.0:
		_shield_decay_elapsed_s = 0.0
	shield_points += float(card.shield_points)
	shield_decay_interval_s = card.shield_decay_interval_s
	shield_decay_points = card.shield_decay_points
	shield_changed.emit(shield_points)


## Absorbs incoming damage with the current decaying shield stack.
## Args:
##   incoming_damage: damage in health points before shield absorption.
## Returns: damage remaining after shield points are consumed.
## Side effects: reduces shield_points and emits shield_changed when shield absorbs damage.
func absorb_damage(incoming_damage: float) -> float:
	var damage_left: float = maxf(0.0, incoming_damage)
	if damage_left <= 0.0 or shield_points <= 0.0:
		return damage_left
	var absorbed_damage: float = minf(shield_points, damage_left)
	shield_points = maxf(0.0, shield_points - absorbed_damage)
	damage_left -= absorbed_damage
	shield_changed.emit(shield_points)
	return damage_left


## Removes shield points at the interval authored by the shield card.
## Args:
##   delta: elapsed physics time in seconds.
## Side effects: decrements the shield pool and emits changes after decay ticks.
func _advance_shield_decay(delta: float) -> void:
	if shield_points <= 0.0 or shield_decay_interval_s <= 0.0 or shield_decay_points <= 0:
		return
	_shield_decay_elapsed_s += delta
	var ticks: int = floori((_shield_decay_elapsed_s + 0.000001) / shield_decay_interval_s)
	if ticks <= 0:
		return
	_shield_decay_elapsed_s = maxf(0.0, _shield_decay_elapsed_s - float(ticks) * shield_decay_interval_s)
	shield_points = maxf(0.0, shield_points - float(ticks * shield_decay_points))
	shield_changed.emit(shield_points)


## Clears the current timed state while leaving per-air-period flags intact.
## Side effects: resets the active card, timers, and action-owned movement values.
func _clear_action() -> void:
	state = State.IDLE
	active_card = null
	state_time_left = 0.0
	movement_speed_mps = 0.0
	dive_startup_time_left = 0.0
	dive_descending = false
	roll_inserted_attack = null
	roll_inserted_attack_time_left = 0.0
	_locked_attack_resolved = false


## Clears stale dive startup data before a new action is selected.
## Side effects: resets the dive wind-up timer and descent flag.
func _reset_dive_setup() -> void:
	dive_startup_time_left = 0.0
	dive_descending = false
