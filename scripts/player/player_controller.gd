class_name PlayerController
extends CharacterBody3D
## Basic, deck-independent control for the Soul Guide (gameplay report):
## camera-relative WASD/arrow movement, Space to jump, Q for the speed burst.
## Movement cards use get_action_direction(); attacks use the projected mouse aim.

const TETHER_BREAK_STATIONARY_S: float = 0.6
const TETHER_BREAK_STAGGER_S: float = 0.25
const ENEMY_IMPULSE_DECELERATION_MPS2: float = 8.0

## Base walking speed in m/s.
@export var walk_speed: float = 4.5
## Horizontal acceleration toward the target velocity on the ground, in m/s^2.
@export var ground_acceleration: float = 30.0
## Horizontal acceleration while airborne (reduced air control), in m/s^2.
@export var air_acceleration: float = 12.0
## Initial upward speed of a jump, in m/s.
@export var jump_velocity: float = 5.6
## Downward acceleration, in m/s^2 (stronger than real gravity for snappy jumps).
@export var gravity: float = 16.0
## Turning speed of the model toward the facing direction, in radians per second.
@export var turn_speed: float = 12.0
## Maximum height (m) above the floor at which the contact shadow is still shown.
@export var contact_shadow_max_height: float = 4.0

## Emitted when the speed burst starts; the HUD can listen to this.
signal burst_started
signal card_action_started(card: CardData, direction: Vector3)
signal card_action_finished(card_id: StringName)
signal attack_requested(card: CardData, direction: Vector3)
signal teleport_resolved(source_position: Vector3, destination_position: Vector3, card_id: StringName)
signal shield_changed(current_points: float)
signal enemy_ability_received(ability: EnemyData.Ability, strength: float, duration_s: float, source_position: Vector3)
signal enemy_damage_received(remaining_damage: float)

@onready var _visual: SoulGuideVisual = $SoulGuideModel
@onready var _contact_shadow: Node3D = $ContactShadow

# burst: the Q mobility ability (timers and multiplier).
# facing_direction: unit vector on the XZ plane the character last moved toward.
# _move_direction: unit (or zero) camera-relative input direction for this frame.
var burst := BurstAbility.new()
var action_state_machine: ActionStateMachine = ActionStateMachine.new()
var facing_direction: Vector3 = Vector3.FORWARD
var _move_direction: Vector3 = Vector3.ZERO
# _pending_teleport_displacement: horizontal target offset applied on the next physics step (m).
var _pending_teleport_displacement: Vector3 = Vector3.ZERO
# _has_pending_teleport: distinguishes a requested stay-in-place teleport from no request.
var _has_pending_teleport: bool = false
# _pending_teleport_card_id: action that requested the next physics-step displacement.
var _pending_teleport_card_id: StringName = &""
# _attack_facing_direction: most recent card aim shown by the model (unit vector on XZ).
# _attack_facing_time_left: time the model keeps presenting that aim after the attack starts (s).
var _attack_facing_direction: Vector3 = Vector3.FORWARD
var _attack_facing_time_left: float = 0.0
# Enemy status timers and values remain here because PlayerController owns all movement.
var _slow_time_left_s: float = 0.0
var _slow_speed_multiplier: float = 1.0
var _tether_time_left_s: float = 0.0
var _tether_stationary_time_s: float = 0.0
var _tether_pull_speed_mps: float = 0.0
var _tether_source_position: Vector3 = Vector3.ZERO
# _pull_time_left_s / _pull_source_position: Desire's temporary pull window and target (s, m).
var _pull_time_left_s: float = 0.0
var _pull_speed_mps: float = 0.0
var _pull_source_position: Vector3 = Vector3.ZERO
# _enemy_stagger_time_left_s: movement lock left after a tether breaks from stillness (s).
var _enemy_stagger_time_left_s: float = 0.0
var _enemy_impulse_velocity: Vector3 = Vector3.ZERO


## Converts 2D input into a world-space direction relative to the camera.
## Args:
##   input: x = right, y = forward (as returned by Input.get_vector); length <= 1.
##   camera_basis: the active camera's global basis.
## Returns: a direction on the XZ plane whose length equals the input length
##   (clamped to 1), or Vector3.ZERO when there is no input.
static func compute_move_direction(input: Vector2, camera_basis: Basis) -> Vector3:
	if input.is_zero_approx():
		return Vector3.ZERO
	# cam_forward / cam_right: camera axes flattened onto the ground plane.
	var cam_forward := Vector3(-camera_basis.z.x, 0.0, -camera_basis.z.z)
	var cam_right := Vector3(camera_basis.x.x, 0.0, camera_basis.x.z)
	if cam_forward.is_zero_approx():
		# Camera looks straight down: use its up vector as "forward" on screen.
		cam_forward = Vector3(camera_basis.y.x, 0.0, camera_basis.y.z)
	cam_forward = cam_forward.normalized()
	cam_right = cam_right.normalized()
	var direction := cam_right * input.x + cam_forward * input.y
	return direction.limit_length(1.0)


## Returns: the direction a card action should use this frame: the current
##   movement input if there is any, otherwise the last facing direction.
func get_action_direction() -> Vector3:
	if not _move_direction.is_zero_approx():
		return _move_direction.normalized()
	return facing_direction


## Converts a world-space aim point into a horizontal attack direction.
## Args:
##   origin: character world position.
##   aim_point: projected mouse point in world space.
##   fallback_direction: direction used when aim_point is too close to origin.
## Returns: a normalized XZ direction, falling back to facing or Vector3.FORWARD.
static func compute_aim_direction(
	origin: Vector3,
	aim_point: Vector3,
	fallback_direction: Vector3
) -> Vector3:
	var aim_direction: Vector3 = aim_point - origin
	aim_direction.y = 0.0
	if aim_direction.length_squared() > 0.0001:
		return aim_direction.normalized()
	var fallback: Vector3 = Vector3(fallback_direction.x, 0.0, fallback_direction.z)
	if fallback.length_squared() > 0.0001:
		return fallback.normalized()
	return Vector3.FORWARD


## Projects a screen position onto the character's ground plane for card aiming.
## Args:
##   screen_position: mouse position in viewport coordinates, or a negative point to use fallback.
## Returns: the XZ attack direction, falling back to the character's facing if projection fails.
func get_mouse_aim_direction(screen_position: Vector2) -> Vector3:
	var aim_point: Variant = project_mouse_to_ground(screen_position)
	if not (aim_point is Vector3):
		return facing_direction
	return compute_aim_direction(global_position, aim_point, facing_direction)


## Projects a viewport point onto the player's current ground-height plane.
## Args:
##   screen_position: pointer position in viewport pixels.
## Returns: the projected world point, or null when no camera ray intersects the plane.
func project_mouse_to_ground(screen_position: Vector2) -> Variant:
	if screen_position.x < 0.0 or screen_position.y < 0.0:
		return null
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return null
	var ray_origin: Vector3 = camera.project_ray_origin(screen_position)
	var ray_direction: Vector3 = camera.project_ray_normal(screen_position)
	var ground_plane: Plane = Plane(Vector3.UP, global_position.y)
	return ground_plane.intersects_ray(ray_origin, ray_direction)


## Connects action notifications and applies the model's initial facing.
## Side effects: connects state-machine signals and sets facing_direction from model yaw.
func _ready() -> void:
	action_state_machine.card_action_started.connect(_on_card_action_started)
	action_state_machine.card_action_finished.connect(_on_card_action_finished)
	action_state_machine.attack_requested.connect(_on_attack_requested)
	action_state_machine.shield_changed.connect(_on_shield_changed)
	facing_direction = -_visual.global_transform.basis.z
	facing_direction.y = 0.0
	facing_direction = facing_direction.normalized()


## Checks stagger and action-state rules before the runtime spends energy or discards a card.
## Args:
##   card: card resource selected by the player.
## Returns: true when the action can start in the current state.
func can_accept_card(card: CardData) -> bool:
	if _enemy_stagger_time_left_s > 0.0:
		return false
	return action_state_machine.can_accept_card(card)


## Checks action state and confirms that a required world target can be projected.
## Args:
##   card: selected card whose action is being preflighted.
##   screen_position: target pointer position in viewport pixels.
## Returns: true when the action accepts the card and any required target is valid.
func can_accept_card_at_screen_position(card: CardData, screen_position: Vector2) -> bool:
	if not can_accept_card(card):
		return false
	if card.activation_mode != CardData.ActivationMode.GROUND_TARGET:
		return true
	return project_mouse_to_ground(screen_position) is Vector3


## Receives an enemy hit or non-damaging status while preserving Roll evasion.
## Args:
##   enemy_data: authored enemy values and emotion ability.
##   source_position: enemy world position for directional effects.
##   apply_ability_effect: whether to apply the enemy's ability as well as damage.
## Returns: true when the attack connected and was resolved.
## Side effects: may consume shield, record damage, apply movement status, and emit ability signals.
func receive_enemy_attack(
	enemy_data: EnemyData,
	source_position: Vector3,
	apply_ability_effect: bool = true
) -> bool:
	if enemy_data == null or action_state_machine.state == ActionStateMachine.State.ROLL:
		return false
	var ability_is_non_damaging: bool = apply_ability_effect and enemy_data.ability in [
		EnemyData.Ability.TETHER,
		EnemyData.Ability.PULL,
	]
	if not ability_is_non_damaging:
		var remaining_damage: float = action_state_machine.absorb_damage(enemy_data.damage)
		if remaining_damage > 0.0:
			enemy_damage_received.emit(remaining_damage)
	if apply_ability_effect:
		_apply_enemy_movement_effect(enemy_data.ability, enemy_data.ability_strength, enemy_data.ability_duration_s, source_position)
		enemy_ability_received.emit(enemy_data.ability, enemy_data.ability_strength, enemy_data.ability_duration_s, source_position)
	return true


## Starts an accepted card action and queues movement for the physics owner.
## Args:
##   card: card resource accepted by the action router.
##   aim_screen_position: viewport mouse position used for attack aiming.
## Returns: true when the action starts, otherwise false without movement changes.
## Side effects: stores a blink displacement or applies a jump velocity impulse.
func begin_card_action(
	card: CardData,
	aim_screen_position: Vector2 = Vector2(-1.0, -1.0)
) -> bool:
	var target_position: Vector3 = Vector3.ZERO
	if card.activation_mode == CardData.ActivationMode.GROUND_TARGET:
		var projected_target: Variant = project_mouse_to_ground(aim_screen_position)
		if not (projected_target is Vector3):
			return false
		target_position = projected_target
	var movement_direction: Vector3 = get_action_direction()
	var attack_direction: Vector3 = get_mouse_aim_direction(aim_screen_position)
	if not action_state_machine.begin_card(card, movement_direction, is_on_floor(), attack_direction):
		return false
	if card.card_id == &"shield":
		return true
	var uses_attack_aim: bool = card.category in [&"attack", &"hybrid"]
	var action_direction: Vector3 = attack_direction if uses_attack_aim else action_state_machine.action_direction
	if card.activation_mode == CardData.ActivationMode.GROUND_TARGET:
		action_direction = compute_aim_direction(global_position, target_position, facing_direction)
	facing_direction = action_direction
	if uses_attack_aim:
		_attack_facing_direction = attack_direction
		_attack_facing_time_left = maxf(card.duration_s, 0.35)
	match card.card_id:
		&"blink":
			_pending_teleport_displacement = action_direction * card.distance_m
			_pending_teleport_card_id = card.card_id
			_has_pending_teleport = true
		&"jet_jump", &"airborne_slash":
			velocity.y = maxf(velocity.y, card.vertical_speed_mps)
		&"dive_slash":
			if is_on_floor():
				velocity.y = card.startup_vertical_speed_mps
			else:
				velocity.y = -card.vertical_speed_mps
		&"cursor_blink":
			_pending_teleport_displacement = target_position - global_position
			_pending_teleport_displacement.y = 0.0
			_pending_teleport_card_id = card.card_id
			_has_pending_teleport = true
	return true


## Reads input, integrates movement and drives the model.
## Args:
##   delta: physics step in seconds.
## Side effects: changes velocity/position, advances burst and card-action timers,
##   updates facing, the model rotation and contact shadow placement, and emits teleport resolution.
func _physics_process(delta: float) -> void:
	burst.tick(delta)
	if Input.is_action_just_pressed("burst") and burst.try_activate():
		burst_started.emit()

	var input := Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	var camera := get_viewport().get_camera_3d()
	var camera_basis := camera.global_transform.basis if camera else Basis.IDENTITY
	_move_direction = compute_move_direction(input, camera_basis)
	var action_owns_movement: bool = action_state_machine.owns_horizontal_movement()
	_update_enemy_movement_effects(delta)
	if _has_pending_teleport:
		var teleport_source: Vector3 = global_position
		if not _pending_teleport_displacement.is_zero_approx():
			move_and_collide(_pending_teleport_displacement)
		teleport_resolved.emit(teleport_source, global_position, _pending_teleport_card_id)
		velocity.x = 0.0
		velocity.z = 0.0
		_pending_teleport_displacement = Vector3.ZERO
		_pending_teleport_card_id = &""
		_has_pending_teleport = false
	elif action_owns_movement:
		var action_velocity: Vector3 = action_state_machine.horizontal_velocity_for_step(delta)
		velocity.x = action_velocity.x
		velocity.z = action_velocity.z
	else:
		# target_velocity: desired horizontal velocity for this frame (m/s).
		var target_velocity := _move_direction * walk_speed * burst.current_multiplier() * _slow_speed_multiplier
		target_velocity += _enemy_pull_velocity()
		target_velocity += _enemy_impulse_velocity
		if _enemy_stagger_time_left_s > 0.0:
			target_velocity = Vector3.ZERO
		var accel := ground_acceleration if is_on_floor() else air_acceleration
		var horizontal := Vector3(velocity.x, 0.0, velocity.z).move_toward(target_velocity, accel * delta)
		velocity.x = horizontal.x
		velocity.z = horizontal.z

	if is_on_floor():
		if not action_owns_movement and _enemy_stagger_time_left_s <= 0.0 and Input.is_action_just_pressed("jump"):
			velocity.y = jump_velocity
	else:
		if action_state_machine.state == ActionStateMachine.State.DIVE and action_state_machine.dive_descending:
			if action_state_machine.active_card != null:
				velocity.y = -action_state_machine.active_card.vertical_speed_mps
		else:
			velocity.y -= gravity * delta

	move_and_slide()
	if action_state_machine.state == ActionStateMachine.State.DIVE and action_state_machine.dive_descending and is_on_floor():
		action_state_machine.resolve_dive_landing()
	action_state_machine.advance(delta, is_on_floor(), velocity.y)

	if action_state_machine.state == ActionStateMachine.State.ROLL and action_state_machine.roll_attack_used:
		facing_direction = action_state_machine.roll_attack_direction
		_attack_facing_time_left = maxf(0.0, _attack_facing_time_left - delta)
	elif _attack_facing_time_left > 0.0:
		facing_direction = _attack_facing_direction
		_attack_facing_time_left = maxf(0.0, _attack_facing_time_left - delta)
	elif action_state_machine.owns_horizontal_movement():
		facing_direction = action_state_machine.action_direction
	elif not _move_direction.is_zero_approx():
		facing_direction = _move_direction.normalized()
	# Smoothly yaw the model toward the facing direction (model front is -Z).
	var target_yaw := atan2(-facing_direction.x, -facing_direction.z)
	_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw, clampf(turn_speed * delta, 0.0, 1.0))
	_visual.set_motion_state(velocity, walk_speed, not is_on_floor())
	_update_contact_shadow()


## Stores only movement-owned consequences of a successfully resolved enemy hit.
## Args:
##   ability: emotion ability associated with the hit.
##   strength: authored ability strength (speed fraction or impulse m/s by ability).
##   duration_s: remaining effect duration in seconds.
##   source_position: attacking ghost world position.
## Side effects: starts a temporary slow, tether, knockback or pull.
func _apply_enemy_movement_effect(
	ability: EnemyData.Ability,
	strength: float,
	duration_s: float,
	source_position: Vector3
) -> void:
	match ability:
		EnemyData.Ability.SLOW:
			_slow_time_left_s = maxf(_slow_time_left_s, duration_s)
			_slow_speed_multiplier = clampf(strength, 0.1, 1.0)
		EnemyData.Ability.KNOCKBACK:
			_enemy_impulse_velocity = compute_away_impulse(global_position, source_position, strength)
		EnemyData.Ability.TETHER:
			_tether_source_position = source_position
			_tether_pull_speed_mps = maxf(0.0, strength)
			_tether_time_left_s = maxf(_tether_time_left_s, duration_s)
			_tether_stationary_time_s = 0.0
		EnemyData.Ability.PULL:
			_pull_source_position = source_position
			_pull_speed_mps = maxf(0.0, strength)
			_pull_time_left_s = maxf(_pull_time_left_s, duration_s)


## Updates temporary enemy movement effects without moving the body outside physics ownership.
## Args:
##   delta: elapsed physics step in seconds.
## Side effects: expires statuses, breaks a stationary tether, starts a brief stagger, and fades knockback.
func _update_enemy_movement_effects(delta: float) -> void:
	if _enemy_stagger_time_left_s > 0.0:
		_enemy_stagger_time_left_s = maxf(0.0, _enemy_stagger_time_left_s - delta)
	if _slow_time_left_s > 0.0:
		_slow_time_left_s = maxf(0.0, _slow_time_left_s - delta)
		if _slow_time_left_s <= 0.0:
			_slow_speed_multiplier = 1.0
	if _tether_time_left_s > 0.0:
		_tether_time_left_s = maxf(0.0, _tether_time_left_s - delta)
		if _move_direction.is_zero_approx():
			_tether_stationary_time_s += delta
			if _tether_stationary_time_s >= TETHER_BREAK_STATIONARY_S:
				_tether_time_left_s = 0.0
				_enemy_stagger_time_left_s = maxf(_enemy_stagger_time_left_s, TETHER_BREAK_STAGGER_S)
		else:
			_tether_stationary_time_s = 0.0
	if _pull_time_left_s > 0.0:
		_pull_time_left_s = maxf(0.0, _pull_time_left_s - delta)
	_enemy_impulse_velocity = _enemy_impulse_velocity.move_toward(Vector3.ZERO, ENEMY_IMPULSE_DECELERATION_MPS2 * delta)


## Computes horizontal velocity toward an active loneliness tether or Desire pull.
## Returns: the sum of active pull speeds, or zero after both effects expire.
func _enemy_pull_velocity() -> Vector3:
	var pull_velocity: Vector3 = Vector3.ZERO
	if _tether_time_left_s > 0.0 and not _move_direction.is_zero_approx():
		var toward_tether: Vector3 = _tether_source_position - global_position
		toward_tether.y = 0.0
		if not toward_tether.is_zero_approx():
			pull_velocity += toward_tether.normalized() * _tether_pull_speed_mps
	if _pull_time_left_s > 0.0:
		var toward_pull: Vector3 = _pull_source_position - global_position
		toward_pull.y = 0.0
		if not toward_pull.is_zero_approx():
			pull_velocity += toward_pull.normalized() * _pull_speed_mps
	return pull_velocity


## Computes the horizontal knockback direction away from an origin.
## Args:
##   target_position: world point receiving the push.
##   source_position: world point producing the push.
##   strength_mps: impulse speed in metres per second.
## Returns: a horizontal impulse vector.
static func compute_away_impulse(target_position: Vector3, source_position: Vector3, strength_mps: float) -> Vector3:
	var away_direction: Vector3 = target_position - source_position
	away_direction.y = 0.0
	if away_direction.is_zero_approx():
		away_direction = Vector3.FORWARD
	return away_direction.normalized() * maxf(0.0, strength_mps)


## Forwards action start notifications to scene-level animation or combat listeners.
## Args:
##   card: card that began.
##   direction: locked world-space direction for the action.
## Side effects: starts the model's action clip and emits card_action_started from the player node.
func _on_card_action_started(card: CardData, direction: Vector3) -> void:
	_visual.play_card_action(card, action_state_machine.is_attack_inserted_in_roll(card))
	card_action_started.emit(card, direction)


## Forwards action completion notifications to scene-level listeners.
## Args:
##   card_id: stable ID of the action that ended.
## Side effects: tells the model the action ended and emits card_action_finished from the player node.
func _on_card_action_finished(card_id: StringName) -> void:
	_visual.finish_card_action(card_id)
	card_action_finished.emit(card_id)


## Exposes a resolved card attack to a future combat receiver.
## Args:
##   card: card resource containing the authored damage and reach values.
##   direction: locked world-space direction used by the attack.
## Side effects: emits attack_requested without mutating a target.
func _on_attack_requested(card: CardData, direction: Vector3) -> void:
	attack_requested.emit(card, direction)


## Forwards shield-pool changes from the action state machine.
## Args:
##   current_points: shield points remaining after an add or decay tick.
## Side effects: emits shield_changed from the player node.
func _on_shield_changed(current_points: float) -> void:
	shield_changed.emit(current_points)


## Keeps the soft contact shadow on the floor below the character.
## The shadow shrinks and fades with height, which makes jumps readable from
## the top-down camera.
## Side effects: moves/scales/hides the ContactShadow node (it is top_level).
func _update_contact_shadow() -> void:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP * 0.1
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * (contact_shadow_max_height + 0.1))
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		_contact_shadow.visible = false
		return
	_contact_shadow.visible = true
	# height: distance from the feet to the floor (m); size: 1 on the ground, 0.5 at max height.
	var height: float = global_position.y - hit.position.y
	var size := lerpf(1.0, 0.5, clampf(height / contact_shadow_max_height, 0.0, 1.0))
	_contact_shadow.global_position = hit.position + Vector3.UP * 0.02
	_contact_shadow.scale = Vector3(size, 1.0, size)
