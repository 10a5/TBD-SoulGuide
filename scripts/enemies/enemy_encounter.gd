class_name EnemyEncounter
extends Node3D
## Spawns the ten emotion ghosts in five short courtyard waves and routes combat signals.

signal wave_started(wave_number: int, enemy_count: int)
signal encounter_completed

const GHOST_SCENE: PackedScene = preload("res://scenes/enemies/ghost_enemy.tscn")
const CombatVfxScript = preload("res://scripts/vfx/combat_vfx.gd")
const ATTACK_MASK: int = 2
const SHAME_FAN_ANGLES: Array[float] = [-0.45, 0.0, 0.45]
const SHAME_LANE_DOT_THRESHOLD: float = 0.987
const PROJECTILE_ABILITIES: Array[int] = [
	EnemyData.Ability.SLOW,
	EnemyData.Ability.RETREAT,
	EnemyData.Ability.SHARD_FAN,
	EnemyData.Ability.TETHER,
	EnemyData.Ability.PULL,
]

@export var player_path: NodePath = NodePath("../Player")
@export var card_runtime_path: NodePath = NodePath("../Cards")

var _player: PlayerController
var _card_runtime: CardRuntime
var _combat_vfx: Node3D
var _active_enemies: Array[GhostEnemy] = []
var _wave_number: int = -1
var _refill_slow_time_left_s: float = 0.0
var _wave_intermission_time_left_s: float = 0.0
var _desire_slap_enemy: GhostEnemy
var _desire_slap_time_left_s: float = 0.0

# WAVE_IDS: each pair introduces mixed melee and ranged pressure across the courtyard.
const WAVE_IDS: Array[Array] = [
	[&"sorrow", &"envy"],
	[&"wrath", &"fear"],
	[&"greed", &"shame"],
	[&"pride", &"loneliness"],
	[&"desire", &"numbness"],
]
const SPAWN_OFFSETS: Array[Vector3] = [
	Vector3(-4.2, 0.0, -2.0), Vector3(4.2, 0.0, -2.5),
	Vector3(-4.5, 0.0, 2.5), Vector3(4.5, 0.0, 2.5),
]


## Resolves scene-owned player and card systems, then connects combat and shield-visual signals.
## Side effects: begins the first two-ghost encounter wave.
func _ready() -> void:
	_player = get_node_or_null(player_path) as PlayerController
	_card_runtime = get_node_or_null(card_runtime_path) as CardRuntime
	if _player == null:
		push_error("EnemyEncounter requires a PlayerController at %s" % player_path)
		return
	if _card_runtime == null:
		push_error("EnemyEncounter requires a CardRuntime at %s" % card_runtime_path)
		return
	_combat_vfx = CombatVfxScript.new() as Node3D
	_combat_vfx.name = "CombatVfx"
	add_child(_combat_vfx)
	_player.card_action_started.connect(_on_player_card_action_started)
	_player.attack_requested.connect(_on_player_attack_requested)
	_player.teleport_resolved.connect(_on_player_teleport_resolved)
	_player.enemy_ability_received.connect(_on_player_enemy_ability_received)
	_spawn_next_wave()


## Advances card refill and next-wave intermission timers.
## Args:
##   delta: elapsed frame time in seconds.
## Side effects: restores normal deck refill and may spawn the next wave.
func _process(delta: float) -> void:
	if _refill_slow_time_left_s > 0.0:
		_refill_slow_time_left_s = maxf(0.0, _refill_slow_time_left_s - delta)
		if _refill_slow_time_left_s <= 0.0 and is_instance_valid(_card_runtime):
			_card_runtime.set_refill_rate_multiplier(1.0)
	if _wave_intermission_time_left_s > 0.0:
		_wave_intermission_time_left_s = maxf(0.0, _wave_intermission_time_left_s - delta)
		if _wave_intermission_time_left_s <= 0.0:
			_spawn_next_wave()


## Advances Desire's hit follow-up using the fixed physics timestep.
## Args:
##   delta: elapsed physics time in seconds.
## Side effects: deals the delayed slap and shows impact feedback if the player remains in range.
func _physics_process(delta: float) -> void:
	_update_desire_followup(delta)


## Shows the paper ward after a successful Generate Shield action.
## Args:
##   card: accepted card that began on the player.
##   _direction: locked world-space direction supplied by the action state machine.
## Side effects: adds one shield-gain effect when the card is Generate Shield.
func _on_player_card_action_started(card: CardData, _direction: Vector3) -> void:
	if card == null or card.card_id != &"shield" or _combat_vfx == null or _player == null:
		return
	_combat_vfx.call("play_shield_gain", _player.global_position)


## Applies an attack event to every enemy inside the card's authored hit shape.
## Args:
##   card: card resource resolving its damage and reach.
##   direction: locked world-space attack direction.
## Side effects: shows the player attack mark, hits matching ghosts, and respects walls for Single Shot.
func _on_player_attack_requested(card: CardData, direction: Vector3) -> void:
	if card == null or _player == null:
		return
	if card.card_id == &"shot":
		_hit_first_target_in_ray(card, direction)
		return
	_combat_vfx.call("play_player_attack", _player.global_position, direction, card)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var sphere: SphereShape3D = SphereShape3D.new()
	sphere.radius = _attack_radius(card)
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, _player.global_position + Vector3.UP * 0.72)
	query.collision_mask = ATTACK_MASK
	query.exclude = [_player.get_rid()]
	for result: Dictionary in space.intersect_shape(query, 32):
		var enemy: GhostEnemy = result.get("collider") as GhostEnemy
		if enemy == null:
			continue
		if _attack_hits_enemy(card, direction, _player.global_position, enemy.global_position):
			var was_guarding: bool = enemy.is_guarding
			if enemy.receive_card_hit(card, _player.global_position):
				var impact_direction: Vector3 = Vector3(direction.x, 0.0, direction.z).normalized()
				# impact_position: the enemy's player-facing surface, exposed to the oblique game camera (m).
				var impact_position: Vector3 = (
					enemy.global_position - impact_direction * 0.34 + Vector3.UP * 0.055
				)
				_combat_vfx.call(
					"play_card_impact",
					impact_position,
					was_guarding
				)


## Finds the first enemy along a ten-metre Single Shot ray, stopping at walls.
## Args:
##   card: Single Shot data containing its report range and damage.
##   direction: horizontal attack aim direction.
## Side effects: shows a wall-limited shot trace and damages one ghost when it is first on the ray.
func _hit_first_target_in_ray(card: CardData, direction: Vector3) -> void:
	var normalized_direction: Vector3 = Vector3(direction.x, 0.0, direction.z).normalized()
	if normalized_direction.is_zero_approx():
		return
	var origin: Vector3 = _player.global_position + Vector3.UP * 0.72
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		origin,
		origin + normalized_direction * card.range_m
	)
	query.collision_mask = 3
	query.exclude = [_player.get_rid()]
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	var trace_length_m: float = card.range_m
	if not hit.is_empty():
		var hit_position: Vector3 = hit.get("position", origin)
		var flat_hit_offset: Vector3 = hit_position - _player.global_position
		flat_hit_offset.y = 0.0
		trace_length_m = flat_hit_offset.length()
	_combat_vfx.call(
		"play_player_attack", _player.global_position, normalized_direction, card, trace_length_m
	)
	if hit.is_empty():
		return
	var enemy: GhostEnemy = hit.get("collider") as GhostEnemy
	if enemy != null:
		var was_guarding: bool = enemy.is_guarding
		if enemy.receive_card_hit(card, _player.global_position):
			var impact_position: Vector3 = enemy.global_position + Vector3.UP * 0.055
			if hit.get("position") is Vector3:
				impact_position = hit.get("position")
			_combat_vfx.call("play_card_impact", impact_position, was_guarding)


## Tests whether a ghost lies inside the card's authored forward arc or full-circle area.
## Args:
##   card: action card being resolved.
##   direction: horizontal aim direction captured when the card began.
##   enemy_position: ghost world position.
## Returns: true when the card's active area includes that ghost.
static func _attack_hits_enemy(
	card: CardData,
	direction: Vector3,
	attacker_position: Vector3,
	enemy_position: Vector3
) -> bool:
	var attack_direction: Vector3 = Vector3(direction.x, 0.0, direction.z).normalized()
	var to_enemy: Vector3 = enemy_position - attacker_position
	to_enemy.y = 0.0
	if attack_direction.is_zero_approx() or to_enemy.is_zero_approx():
		return true
	if card.card_id in [&"front_kick", &"dive_slash"]:
		return true
	var minimum_dot: float = -0.25 if card.card_id == &"sweep" else 0.05
	return attack_direction.dot(to_enemy.normalized()) >= minimum_dot


## Checks whether a target point is inside the current enemy's attack geometry.
## Args:
##   enemy: attacking ghost.
##   target_position: player's current world position.
##   attack_origin: enemy world position.
##   attack_direction: locked direction captured during wind-up.
##   locked_target_position: ground point shown by the telegraph.
## Returns: true when this attack shape can hit the current player position.
static func enemy_attack_hits_player(
	enemy: EnemyData,
	target_position: Vector3,
	attack_origin: Vector3,
	attack_direction: Vector3,
	locked_target_position: Vector3
) -> bool:
	if enemy == null:
		return false
	var toward_player: Vector3 = target_position - attack_origin
	toward_player.y = 0.0
	var attack_forward: Vector3 = Vector3(attack_direction.x, 0.0, attack_direction.z).normalized()
	var distance_m: float = toward_player.length()
	var locked_offset: Vector3 = locked_target_position - attack_origin
	locked_offset.y = 0.0
	match enemy.ability:
		EnemyData.Ability.SLOW:
			return locked_offset.length() <= enemy.attack_range_m and _horizontal_distance_to_segment(target_position, locked_target_position, locked_target_position) <= enemy.attack_radius_m
		EnemyData.Ability.RETREAT, EnemyData.Ability.PULL:
			return locked_offset.length() <= enemy.attack_range_m and _horizontal_distance_to_segment(target_position, attack_origin, locked_target_position) <= enemy.attack_radius_m
		EnemyData.Ability.TETHER:
			return locked_offset.length() <= enemy.attack_range_m and _horizontal_distance_to_segment(target_position, attack_origin, locked_target_position) <= enemy.attack_radius_m
		EnemyData.Ability.SHARD_FAN:
			if distance_m > enemy.attack_range_m:
				return false
			for angle: float in SHAME_FAN_ANGLES:
				var lane: Vector3 = attack_forward.rotated(Vector3.UP, angle)
				if lane.dot(toward_player.normalized()) > SHAME_LANE_DOT_THRESHOLD:
					return true
			return false
		EnemyData.Ability.REFILL_SLOW:
			return distance_m <= enemy.attack_range_m
		EnemyData.Ability.KNOCKBACK:
			return distance_m <= enemy.attack_radius_m
		_:
			if distance_m > enemy.attack_range_m:
				return false
			return toward_player.is_zero_approx() or attack_forward.dot(toward_player.normalized()) >= 0.05


## Measures horizontal distance from a point to a finite ground-plane segment.
## Args:
##   point: player's current world position.
##   segment_start: attack's world-space origin.
##   segment_end: wind-up locked world-space destination.
## Returns: shortest XZ distance in metres.
static func _horizontal_distance_to_segment(point: Vector3, segment_start: Vector3, segment_end: Vector3) -> float:
	var flat_point: Vector3 = Vector3(point.x, 0.0, point.z)
	var flat_start: Vector3 = Vector3(segment_start.x, 0.0, segment_start.z)
	var flat_end: Vector3 = Vector3(segment_end.x, 0.0, segment_end.z)
	var segment_direction: Vector3 = flat_end - flat_start
	var segment_length_squared: float = segment_direction.length_squared()
	if segment_length_squared <= 0.0001:
		return flat_point.distance_to(flat_start)
	var segment_fraction: float = clampf(
		(flat_point - flat_start).dot(segment_direction) / segment_length_squared,
		0.0,
		1.0
	)
	var closest_point: Vector3 = flat_start + segment_direction * segment_fraction
	return flat_point.distance_to(closest_point)


## Routes an enemy's active hit to the player and starts non-movement effects.
## Args:
##   enemy: source ghost whose attack just became active.
##   target_position: ground point locked during wind-up.
##   attack_direction: horizontal attack direction locked during wind-up.
## Side effects: resolves Roll evasion and status effects, and shows feedback for a landed hit.
func _on_enemy_attack_resolved(enemy: GhostEnemy, target_position: Vector3, attack_direction: Vector3) -> void:
	if enemy == null or _player == null or enemy.state == GhostEnemy.State.DEFEATED:
		return
	if not enemy_attack_hits_player(
		enemy.data,
		_player.global_position,
		enemy.global_position,
		attack_direction,
		target_position
	):
		return
	if enemy.data.ability == EnemyData.Ability.REFILL_SLOW and not _player.is_on_floor():
		return
	if enemy.data.ability in PROJECTILE_ABILITIES and not _has_attack_line_of_sight(enemy, target_position):
		return
	if enemy.data.ability == EnemyData.Ability.PULL:
		if _player.receive_enemy_attack(enemy.data, enemy.global_position):
			_combat_vfx.call(
				"play_enemy_impact",
				_player.global_position,
				false,
				enemy.global_position - _player.global_position
			)
			_desire_slap_enemy = enemy
			_desire_slap_time_left_s = enemy.data.ability_duration_s
		return
	var shield_before: float = _player.action_state_machine.shield_points
	if _player.receive_enemy_attack(enemy.data, enemy.global_position):
		var damaging_hit: bool = (
			enemy.data.ability not in [EnemyData.Ability.TETHER, EnemyData.Ability.PULL]
			and enemy.data.damage > shield_before
		)
		_combat_vfx.call(
			"play_enemy_impact",
			_player.global_position,
			damaging_hit,
			enemy.global_position - _player.global_position
		)


## Shows source and destination marks after the player resolves a collision-limited blink.
## Args:
##   source_position: player's world position before the blink displacement.
##   destination_position: actual position after the collision move.
##   card_id: stable identifier of Short Blink or Cursor Blink.
## Side effects: adds the transient endpoint rings and spirit-thread trail.
func _on_player_teleport_resolved(
	source_position: Vector3,
	destination_position: Vector3,
	card_id: StringName
) -> void:
	if card_id in [&"blink", &"cursor_blink"]:
		_combat_vfx.call("play_teleport", source_position, destination_position)


## Checks whether a ranged ability's locked shot is blocked by level geometry.
## Args:
##   enemy: source ghost excluded from the ray query.
##   target_position: wind-up locked ground point.
## Returns: true when no layer-one world collider blocks the attack.
func _has_attack_line_of_sight(enemy: GhostEnemy, target_position: Vector3) -> bool:
	var origin: Vector3 = enemy.global_position + Vector3.UP * 0.72
	var target: Vector3 = target_position + Vector3.UP * 0.72
	if origin.distance_squared_to(target) <= 0.0001:
		return true
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, target, 1)
	query.exclude = [enemy.get_rid(), _player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Resolves Desire's delayed slap once the pull window has elapsed.
## Args:
##   delta: elapsed frame time in seconds.
## Side effects: deals the follow-up hit if the player is close and not rolling.
func _update_desire_followup(delta: float) -> void:
	if _desire_slap_enemy == null:
		return
	if not is_instance_valid(_desire_slap_enemy) or _desire_slap_enemy.state == GhostEnemy.State.DEFEATED:
		_desire_slap_enemy = null
		_desire_slap_time_left_s = 0.0
		return
	_desire_slap_time_left_s = maxf(0.0, _desire_slap_time_left_s - delta)
	if _desire_slap_time_left_s > 0.0:
		return
	var offset: Vector3 = _player.global_position - _desire_slap_enemy.global_position
	offset.y = 0.0
	if offset.length() <= _desire_slap_enemy.data.followup_radius_m:
		if _player.receive_enemy_attack(_desire_slap_enemy.data, _desire_slap_enemy.global_position, false):
			_combat_vfx.call(
				"play_enemy_impact",
				_player.global_position,
				true,
				_desire_slap_enemy.global_position - _player.global_position
			)
	_desire_slap_enemy = null
	_desire_slap_time_left_s = 0.0


## Applies energy theft and card-refill interference after a landed enemy ability.
## Args:
##   ability: enemy ability that connected.
##   strength: authored energy cost or speed multiplier.
##   duration_s: effect duration in seconds.
##   source_position: enemy world position for movement-owned effects.
## Side effects: spends available energy or slows deck refill, then refreshes the hand display.
func _on_player_enemy_ability_received(
	ability: EnemyData.Ability,
	strength: float,
	duration_s: float,
	_source_position: Vector3
) -> void:
	if ability == EnemyData.Ability.STEAL_ENERGY:
		var theft: float = minf(maxf(strength, 0.0), _card_runtime.energy.current_energy)
		_card_runtime.energy.try_spend(theft)
	elif ability == EnemyData.Ability.REFILL_SLOW:
		_refill_slow_time_left_s = maxf(_refill_slow_time_left_s, duration_s)
		_card_runtime.set_refill_rate_multiplier(clampf(strength, 0.1, 1.0))


## Creates the next pair of ghosts and connects each local attack/defeat signal.
## Side effects: places the next wave around the player and emits wave_started.
func _spawn_next_wave() -> void:
	_wave_number += 1
	if _wave_number >= WAVE_IDS.size():
		encounter_completed.emit()
		return
	var enemy_ids: Array = WAVE_IDS[_wave_number]
	for index: int in range(enemy_ids.size()):
		var enemy_data: EnemyData = EnemyCatalog.find_by_id(enemy_ids[index])
		if enemy_data == null:
			push_error("Enemy catalog is missing encounter enemy '%s'." % enemy_ids[index])
			continue
		var enemy: GhostEnemy = GHOST_SCENE.instantiate() as GhostEnemy
		add_child(enemy)
		var offset: Vector3 = SPAWN_OFFSETS[index]
		enemy.global_position = _player.global_position + offset
		enemy.configure(enemy_data, _player)
		enemy.attack_resolved.connect(_on_enemy_attack_resolved)
		enemy.defeated.connect(_on_enemy_defeated)
		_active_enemies.append(enemy)
	wave_started.emit(_wave_number + 1, _active_enemies.size())


## Starts the next-wave intermission after the final ghost in a wave is defeated.
## Args:
##   enemy: ghost that reached zero health.
## Side effects: removes the ghost and schedules the next wave or completion.
func _on_enemy_defeated(enemy: GhostEnemy) -> void:
	_active_enemies.erase(enemy)
	enemy.queue_free()
	if _active_enemies.is_empty():
		if _wave_number + 1 >= WAVE_IDS.size():
			encounter_completed.emit()
		else:
			_wave_intermission_time_left_s = 1.2


## Computes a safe area radius for one action card.
## Args:
##   card: authored card data.
## Returns: area radius in metres, using card data when the action has an area.
static func _attack_radius(card: CardData) -> float:
	if card.radius_m > 0.0:
		return card.radius_m
	if card.card_id == &"dash_slash":
		return 2.1
	if card.category == &"hybrid":
		return 1.65
	return 1.45
