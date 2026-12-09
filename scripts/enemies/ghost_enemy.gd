class_name GhostEnemy
extends CharacterBody3D
## Moves one emotion ghost through approach, wind-up, active and recovery states.

signal attack_resolved(enemy: GhostEnemy, target_position: Vector3, attack_direction: Vector3)
signal defeated(enemy: GhostEnemy)
signal guard_counter_requested(enemy: GhostEnemy)

const PAPER_TOON: Shader = preload("res://shaders/paper_toon.gdshader")
const COMBAT_INK: Shader = preload("res://shaders/combat_ink.gdshader")
const CHARACTER_OUTLINE: Material = preload("res://materials/outline/outline_character.tres")
const PROP_OUTLINE: Material = preload("res://materials/outline/outline_prop.tres")
const EnemyIdleMotionScript = preload("res://scripts/enemies/enemy_idle_motion.gd")
const SHAME_FAN_ANGLES: Array[float] = [-0.45, 0.0, 0.45]

enum State { APPROACH, WIND_UP, ACTIVE, RECOVERY, GUARD, STUNNED, DEFEATED }


class AccessoryMotionTrack extends RefCounted:
	## Pivot node and transform used to apply one emotion-specific idle channel.
	var node: Node3D
	var channel: EnemyIdleMotionScript.Channel
	var rest_transform: Transform3D


@onready var _model_mount: Node3D = $ModelMount
@onready var _telegraph: MeshInstance3D = $Telegraph
@onready var _health_back: MeshInstance3D = $HealthBar/Back
@onready var _health_fill: MeshInstance3D = $HealthBar/Fill
@onready var _name_label: Label3D = $NameLabel

var data: EnemyData
var target: PlayerController
var state: State = State.APPROACH
var current_health: float = 0.0
var is_guarding: bool = false
var facing_direction: Vector3 = Vector3.FORWARD
var _state_time_left_s: float = 0.0
var _elapsed_s: float = 0.0
var _attack_target_position: Vector3 = Vector3.ZERO
var _attack_direction: Vector3 = Vector3.FORWARD
var _model_root: Node3D
var _guard_counter_windup: bool = false
var _windup_duration_s: float = 0.0
var _trajectory_telegraph: MeshInstance3D
var _fan_telegraphs: Array[MeshInstance3D] = []
var _telegraph_material: ShaderMaterial
var _telegraph_base_scale: Vector3 = Vector3.ONE
var _trajectory_base_scale: Vector3 = Vector3.ONE
var _fan_base_scales: Array[Vector3] = []
# _idle_motion_tracks: paired runtime pivots and authored channels for the mounted model.
var _idle_motion_tracks: Array[AccessoryMotionTrack] = []
var _idle_motion_blend_weight: float = 0.0


## Configures this ghost with its authored identity and encounter target.
## Args:
##   enemy_data: stable model, movement, health, and ability resource.
##   player_target: character followed and attacked by this ghost.
## Side effects: replaces no other scene state; resets health, name label, and selected model mesh.
func configure(enemy_data: EnemyData, player_target: PlayerController) -> void:
	data = enemy_data
	target = player_target
	current_health = data.max_health if data != null else 0.0
	if is_node_ready():
		_setup_enemy()


## Creates the selected model, applies project toon materials, and resets combat state.
## Side effects: instances the GLB library, hides other variants, and updates the health display.
func _ready() -> void:
	_setup_telegraph()
	_setup_health_bar()
	_setup_enemy()


## Advances movement, telegraphs, attacks, and floating presentation by physics time.
## Args:
##   delta: elapsed physics time in seconds.
## Side effects: moves the body and model, pulses warnings, resolves transitions and may emit attack signals.
func _physics_process(delta: float) -> void:
	if data == null or target == null or state == State.DEFEATED:
		return
	_elapsed_s += delta
	_update_hover_pose()
	_update_accessory_motion(delta)
	if state == State.STUNNED:
		_state_time_left_s = maxf(0.0, _state_time_left_s - delta)
		velocity.x = move_toward(velocity.x, 0.0, 10.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 10.0 * delta)
		move_and_slide()
		if _state_time_left_s <= 0.0:
			state = State.APPROACH
		return
	if state == State.WIND_UP:
		velocity.x = move_toward(velocity.x, 0.0, 18.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 18.0 * delta)
		_state_time_left_s = maxf(0.0, _state_time_left_s - delta)
		_update_telegraph_pulse()
		if _state_time_left_s <= 0.0:
			_enter_active_state()
		move_and_slide()
		return
	if state == State.ACTIVE:
		if data.ability == EnemyData.Ability.TETHER:
			_update_active_tether_telegraph()
		_state_time_left_s = maxf(0.0, _state_time_left_s - delta)
		if _state_time_left_s <= 0.0:
			state = State.RECOVERY
			_state_time_left_s = data.recovery_s
			is_guarding = false
			velocity.x = 0.0
			velocity.z = 0.0
			_hide_telegraphs()
		move_and_slide()
		return
	if state == State.RECOVERY:
		_state_time_left_s = maxf(0.0, _state_time_left_s - delta)
		velocity.x = move_toward(velocity.x, 0.0, 12.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 12.0 * delta)
		move_and_slide()
		if _state_time_left_s <= 0.0:
			state = State.APPROACH
		return
	if state == State.GUARD:
		_state_time_left_s = maxf(0.0, _state_time_left_s - delta)
		if _state_time_left_s <= 0.0:
			is_guarding = false
			state = State.RECOVERY
			_state_time_left_s = data.recovery_s
			_hide_telegraphs()
		move_and_slide()
		return
	_update_approach(delta)
	move_and_slide()


## Checks an incoming card against the active Pride guard, then applies authored card damage.
## Args:
##   card: card resource whose damage and radius determine the impact.
##   attacker_position: player's world position used to test frontal guard and hit direction.
## Returns: true when the hit was blocked or dealt damage.
## Side effects: lowers health, starts stagger or counter wind-up, and may emit defeated.
func receive_card_hit(card: CardData, attacker_position: Vector3) -> bool:
	if card == null or data == null or state == State.DEFEATED:
		return false
	if is_guarding and _is_attacker_in_front(attacker_position):
		guard_counter_requested.emit(self)
		_guard_counter_windup = true
		is_guarding = false
		state = State.WIND_UP
		_state_time_left_s = data.windup_s
		_attack_target_position = attacker_position
		_attack_direction = _horizontal_direction(global_position, attacker_position)
		facing_direction = _attack_direction
		_set_telegraph_at(attacker_position, data.attack_radius_m)
		return true
	current_health = maxf(0.0, current_health - float(card.damage))
	_update_health_bar()
	if current_health <= 0.0:
		state = State.DEFEATED
		visible = false
		set_physics_process(false)
		defeated.emit(self)
		return true
	state = State.STUNNED
	_state_time_left_s = 0.35
	velocity += _horizontal_direction(global_position, attacker_position) * 0.7
	return true


## Interrupts a wind-up or recovery when the combat router accepts a movement card.
## Side effects: opens a short stagger window for this enemy.
func cancel_action() -> void:
	if state in [State.WIND_UP, State.ACTIVE, State.RECOVERY, State.GUARD]:
		is_guarding = false
		_hide_telegraphs()
		state = State.STUNNED
		_state_time_left_s = 0.45


## Creates the shared ring and path markers used by attack wind-ups.
## Side effects: adds ink-backed gold warning meshes, then hides them until needed.
func _setup_telegraph() -> void:
	var ring_mesh: ArrayMesh = _make_annular_warning_mesh(0.405, 0.475, 40)
	_telegraph.mesh = ring_mesh
	_telegraph.top_level = true
	_telegraph.position.y = 0.07
	_telegraph.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_telegraph.visible = false
	_telegraph_material = _make_ink_material(Color("#E5AA61"), 0.84, 1)
	_telegraph.material_override = _telegraph_material
	var ring_back: MeshInstance3D = MeshInstance3D.new()
	ring_back.name = "InkRingUnderlay"
	ring_back.mesh = _make_annular_warning_mesh(0.35, 0.53, 40)
	ring_back.position.y = -0.012
	ring_back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring_back.material_override = _make_ink_material(Color("#332723"), 0.42, 0)
	_telegraph.add_child(ring_back)
	_trajectory_telegraph = _create_trajectory_telegraph("TrajectoryTelegraph")
	for lane_index: int in range(SHAME_FAN_ANGLES.size()):
		_fan_telegraphs.append(_create_trajectory_telegraph("FanTelegraph%d" % lane_index))
		_fan_base_scales.append(Vector3.ONE)


## Creates one translucent, ordered Paper Theatre material for warning marks.
## Args:
##   color: Wick Gold warning pigment or Night Ink Brown underlay.
##   opacity: starting alpha in the zero-to-one range.
##   render_priority: transparent draw order, with underlays before gold marks.
## Returns: an unlit combat-ink material with subtle paper fibre.
static func _make_ink_material(color: Color, opacity: float, render_priority: int) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = COMBAT_INK
	material.set_shader_parameter("pigment_color", color)
	material.set_shader_parameter("opacity", clampf(opacity, 0.0, 1.0))
	material.set_shader_parameter("fibre_strength", 0.018)
	material.render_priority = render_priority
	return material


## Builds a flat ground ring so its gold centerline stays visible over the ink backing.
## Args:
##   inner_radius_m: ring's inner radius in metres.
##   outer_radius_m: ring's outer radius in metres.
##   segments: number of quads around the ring.
## Returns: an ArrayMesh ring in the local XZ plane.
static func _make_annular_warning_mesh(
	inner_radius_m: float,
	outer_radius_m: float,
	segments: int
) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	var safe_inner_radius_m: float = maxf(inner_radius_m, 0.01)
	var safe_outer_radius_m: float = maxf(outer_radius_m, safe_inner_radius_m + 0.01)
	var safe_segments: int = maxi(segments, 3)
	for segment_index: int in range(safe_segments):
		var angle_start: float = TAU * float(segment_index) / float(safe_segments)
		var angle_end: float = TAU * float(segment_index + 1) / float(safe_segments)
		var vertex_base: int = vertices.size()
		vertices.append(Vector3(sin(angle_start) * safe_inner_radius_m, 0.0, -cos(angle_start) * safe_inner_radius_m))
		vertices.append(Vector3(sin(angle_start) * safe_outer_radius_m, 0.0, -cos(angle_start) * safe_outer_radius_m))
		vertices.append(Vector3(sin(angle_end) * safe_outer_radius_m, 0.0, -cos(angle_end) * safe_outer_radius_m))
		vertices.append(Vector3(sin(angle_end) * safe_inner_radius_m, 0.0, -cos(angle_end) * safe_inner_radius_m))
		for _vertex_index: int in range(4):
			normals.append(Vector3.UP)
		uvs.append(Vector2(0.0, 0.0))
		uvs.append(Vector2(1.0, 0.0))
		uvs.append(Vector2(1.0, 1.0))
		uvs.append(Vector2(0.0, 1.0))
		indices.append_array(PackedInt32Array([
			vertex_base, vertex_base + 2, vertex_base + 1,
			vertex_base, vertex_base + 3, vertex_base + 2,
		]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Creates a thin, gold paper strip used to show a projectile or soul-line path.
## Args:
##   node_name: stable child-node name for the path marker.
## Returns: a top-level mesh whose dimensions represent a one-metre line segment.
## Side effects: adds the marker with an ink underlay and a copied Paper Theatre material.
func _create_trajectory_telegraph(node_name: StringName) -> MeshInstance3D:
	var marker: MeshInstance3D = MeshInstance3D.new()
	marker.name = node_name
	var strip: BoxMesh = BoxMesh.new()
	strip.size = Vector3(0.1, 0.025, 1.0)
	marker.mesh = strip
	marker.top_level = true
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.material_override = _telegraph_material.duplicate() as ShaderMaterial
	var ink_underlay: MeshInstance3D = MeshInstance3D.new()
	ink_underlay.name = "InkPathUnderlay"
	var underlay_mesh: BoxMesh = BoxMesh.new()
	underlay_mesh.size = Vector3(0.26, 0.022, 1.0)
	ink_underlay.mesh = underlay_mesh
	ink_underlay.position.y = -0.014
	ink_underlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ink_underlay.material_override = _make_surface_material(Color("#332723"), 0.0, 1.0, 0.0)
	marker.add_child(ink_underlay)
	marker.visible = false
	add_child(marker)
	return marker


## Applies the Paper Theatre shader to the enemy's compact health bar.
## Side effects: replaces default mesh materials with ink and wick-gold surfaces.
func _setup_health_bar() -> void:
	var back_material: ShaderMaterial = _make_surface_material(Color("#332723"), 0.0, 1.0, 0.0)
	var fill_material: ShaderMaterial = _make_surface_material(Color("#E5AA61"), 0.0, 1.0, 0.0)
	_health_back.material_override = back_material
	_health_fill.material_override = fill_material


## Creates a small Paper Theatre shader material with a matched outline wobble pair.
## Args:
##   color: surface color from the approved palette.
##   wobble_amount: surface displacement in metres.
##   wobble_frequency: wobble cells per metre.
##   grain_strength: paper fibre contrast from 0 to 0.1.
## Returns: a matte project shader material with no specular highlight.
static func _make_surface_material(
	color: Color,
	wobble_amount: float,
	wobble_frequency: float,
	grain_strength: float
) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = PAPER_TOON
	material.set_shader_parameter("base_color", color)
	material.set_shader_parameter("rim_strength", 0.0)
	material.set_shader_parameter("wobble_amount", wobble_amount)
	material.set_shader_parameter("wobble_frequency", wobble_frequency)
	material.set_shader_parameter("grain_strength", grain_strength)
	return material


## Builds the selected ghost model and applies the project's paper-toon materials.
## Side effects: instantiates the GLB library and configures the name and health display.
func _setup_enemy() -> void:
	if data == null or _model_mount == null:
		return
	_idle_motion_tracks.clear()
	_idle_motion_blend_weight = 0.0
	if _model_mount.get_child_count() > 0:
		_model_mount.get_child(0).queue_free()
	_model_root = null
	var model_scene: PackedScene = load(data.model_path) as PackedScene
	if model_scene == null:
		push_error("Cannot load ghost model for '%s' at %s." % [data.enemy_id, data.model_path])
		return
	var model_instance: Node = model_scene.instantiate()
	_model_mount.add_child(model_instance)
	_model_root = model_instance as Node3D
	if _model_root == null:
		push_error("Ghost model root for '%s' is not a Node3D." % data.enemy_id)
		model_instance.queue_free()
		return
	if data.model_root_name != &"" and model_instance.name != data.model_root_name:
		push_warning("Ghost model '%s' loaded as '%s'." % [data.model_root_name, model_instance.name])
	_install_paper_materials(_model_root)
	_setup_idle_motion()
	_name_label.text = data.display_name
	_update_health_bar()
	state = State.APPROACH


## Replaces imported material slots with project Paper Theatre shader materials.
## Args:
##   root: selected enemy model hierarchy to shade.
## Side effects: assigns paper-toon materials with matched character or prop outline settings.
func _install_paper_materials(root: Node) -> void:
	for mesh_instance: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mesh_instance.mesh == null:
			continue
		for surface_index: int in range(mesh_instance.mesh.get_surface_count()):
			var imported_material: Material = mesh_instance.mesh.surface_get_material(surface_index)
			var imported_standard: StandardMaterial3D = imported_material as StandardMaterial3D
			var color: Color = imported_standard.albedo_color if imported_standard != null else Color("#E8DDC7")
			var is_character_surface: bool = _is_body_mesh(mesh_instance.name)
			var wobble_amount: float = 0.012 if is_character_surface else 0.03
			var wobble_frequency: float = 4.0 if is_character_surface else 0.9
			var paper_material: ShaderMaterial = _make_surface_material(color, wobble_amount, wobble_frequency, 0.045)
			paper_material.set_shader_parameter("rim_strength", 0.12)
			paper_material.next_pass = CHARACTER_OUTLINE if is_character_surface else PROP_OUTLINE
			mesh_instance.set_surface_override_material(surface_index, paper_material)


## Identifies large robe, hood, and head forms that need the character outline width.
## Args:
##   mesh_name: imported Blender mesh object name.
## Returns: true for a major silhouette mesh, otherwise false for a prop outline.
static func _is_body_mesh(mesh_name: StringName) -> bool:
	var lower_name: String = String(mesh_name).to_lower()
	var silhouette_terms: Array[String] = [
		"robe", "head", "veil", "hood", "crest", "brow", "paperear",
		"coincrown", "crown", "tassel", "ribbon", "sealedcap", "sealband"
	]
	for term: String in silhouette_terms:
		if term in lower_name:
			return true
	return false


## Keeps the floating body pose and turns the face toward the current target.
## Side effects: gently bobs and yaws the selected model without changing the physics body.
func _update_hover_pose() -> void:
	if _model_root == null:
		return
	_model_root.position.y = 0.035 + sin(_elapsed_s * 2.2) * 0.025
	if target != null and state not in [State.WIND_UP, State.ACTIVE, State.GUARD]:
		var direction: Vector3 = target.global_position - global_position
		direction.y = 0.0
		if direction.length_squared() > 0.0001:
			facing_direction = direction.normalized()
			_model_root.rotation.y = atan2(-facing_direction.x, -facing_direction.z)


## Builds rigid accessory pivots for the selected emotion without changing the Blender source mesh.
## Side effects: groups authored mesh pieces around their local hinge points and caches their idle channels.
func _setup_idle_motion() -> void:
	if data == null or _model_root == null:
		return
	for channel: EnemyIdleMotionScript.Channel in EnemyIdleMotionScript.profile_for(data.enemy_id):
		var motion_parts: Array[Node3D] = []
		for part_name: StringName in channel.part_names:
			var part: Node3D = _model_root.find_child(String(part_name), true, false) as Node3D
			if part == null:
				push_warning(
					"Idle motion '%s' for '%s' is missing model part '%s'."
					% [channel.pivot_name, data.enemy_id, part_name]
				)
				motion_parts.clear()
				break
			motion_parts.append(part)
		if motion_parts.size() != channel.part_names.size():
			continue
		var motion_pivot: Node3D = Node3D.new()
		motion_pivot.name = channel.pivot_name
		motion_pivot.position = channel.pivot_origin
		_model_root.add_child(motion_pivot)
		for part: Node3D in motion_parts:
			part.reparent(motion_pivot, true)
		var track: AccessoryMotionTrack = AccessoryMotionTrack.new()
		track.node = motion_pivot
		track.channel = channel
		track.rest_transform = motion_pivot.transform
		_idle_motion_tracks.append(track)


## Returns how strongly accessory idle motion should show in one combat state.
## Args:
##   state_value: GhostEnemy.State identifier.
## Returns: a zero-to-one animation weight; attacks and hit-stun settle the accessories.
static func idle_motion_weight_for_state(state_value: int) -> float:
	match state_value:
		State.APPROACH:
			return 1.0
		State.RECOVERY:
			return 0.5
		State.WIND_UP:
			return 0.12
		State.GUARD:
			return 0.08
		State.ACTIVE, State.STUNNED, State.DEFEATED:
			return 0.0
	return 0.0


## Blends each accessory around its stored rest pose using physics-frame time.
## Args:
##   delta: elapsed physics time in seconds.
## Side effects: updates the pivot rotations while settling them during attack windows.
func _update_accessory_motion(delta: float) -> void:
	var target_weight: float = idle_motion_weight_for_state(state)
	var blend_factor: float = 1.0 - exp(-10.0 * maxf(delta, 0.0))
	_idle_motion_blend_weight = lerpf(_idle_motion_blend_weight, target_weight, blend_factor)
	for track: AccessoryMotionTrack in _idle_motion_tracks:
		if not is_instance_valid(track.node):
			continue
		var motion_angle_rad: float = EnemyIdleMotionScript.sample_angle(
			track.channel, _elapsed_s, _idle_motion_blend_weight
		)
		var local_rotation: Transform3D = Transform3D(
			Basis(track.channel.rotation_axis, motion_angle_rad), Vector3.ZERO
		)
		track.node.transform = track.rest_transform * local_rotation


## Approaches, retreats, or begins an attack based on the authored role and range.
## Args:
##   delta: elapsed physics time in seconds.
## Side effects: sets horizontal velocity, changes state, and reveals the attack telegraph.
func _update_approach(delta: float) -> void:
	var to_target: Vector3 = target.global_position - global_position
	to_target.y = 0.0
	var distance_m: float = to_target.length()
	if distance_m > 0.0001:
		facing_direction = to_target / distance_m
	var move_direction: Vector3 = Vector3.ZERO
	if data.attack_style == EnemyData.AttackStyle.MELEE or data.attack_style == EnemyData.AttackStyle.GUARD:
		if distance_m > data.attack_range_m * 0.82:
			move_direction = facing_direction
	else:
		if distance_m > data.preferred_range_m + 1.1:
			move_direction = facing_direction
		elif distance_m < maxf(data.attack_range_m * 0.65, data.preferred_range_m - 1.25):
			move_direction = -facing_direction
	var move_velocity: Vector3 = move_direction * data.move_speed_mps
	velocity.x = move_toward(velocity.x, move_velocity.x, 12.0 * delta)
	velocity.z = move_toward(velocity.z, move_velocity.z, 12.0 * delta)
	var can_attack: bool = distance_m <= data.attack_range_m
	if data.attack_style == EnemyData.AttackStyle.RANGED:
		can_attack = distance_m <= data.attack_range_m and distance_m >= data.attack_range_m * 0.45
	if can_attack and move_direction.is_zero_approx():
		_begin_wind_up()


## Locks the current target position and starts the authored telegraph.
## Side effects: starts the wind-up timer and positions a ring, path, or fan marker.
func _begin_wind_up() -> void:
	state = State.WIND_UP
	_state_time_left_s = data.windup_s
	_windup_duration_s = maxf(data.windup_s, 0.001)
	_guard_counter_windup = false
	_attack_target_position = target.global_position
	_attack_target_position.y = 0.0
	_attack_direction = _horizontal_direction(global_position, target.global_position)
	facing_direction = _attack_direction
	var telegraph_position: Vector3 = global_position if data.ability in [EnemyData.Ability.KNOCKBACK, EnemyData.Ability.REFILL_SLOW] else _attack_target_position
	var telegraph_radius_m: float = data.attack_range_m if data.ability == EnemyData.Ability.REFILL_SLOW else data.attack_radius_m
	_set_telegraph_at(telegraph_position, telegraph_radius_m)


## Shows the attack's locked impact ring, path, or three-lane fan.
## Args:
##   world_position: ground point the attack is aimed at, or the enemy for area pulses.
##   radius_m: approximate impact radius in metres.
## Side effects: positions and reveals the scene-owned telegraph meshes.
func _set_telegraph_at(world_position: Vector3, radius_m: float) -> void:
	_hide_telegraphs()
	var lane_length: float = Vector2(
		_attack_target_position.x - global_position.x,
		_attack_target_position.z - global_position.z
	).length()
	lane_length = maxf(lane_length, 0.25)
	if data.ability == EnemyData.Ability.SHARD_FAN:
		for lane_index: int in range(_fan_telegraphs.size()):
			var lane_direction: Vector3 = _attack_direction.rotated(Vector3.UP, SHAME_FAN_ANGLES[lane_index]).normalized()
			_position_trajectory_telegraph(_fan_telegraphs[lane_index], lane_direction, lane_length)
			_fan_base_scales[lane_index] = _fan_telegraphs[lane_index].scale
			_fan_telegraphs[lane_index].visible = true
		return
	if data.ability in [EnemyData.Ability.RETREAT, EnemyData.Ability.TETHER, EnemyData.Ability.PULL]:
		_position_trajectory_telegraph(_trajectory_telegraph, _attack_direction, lane_length)
		_trajectory_base_scale = _trajectory_telegraph.scale
		_trajectory_telegraph.visible = true
		return
	_telegraph.global_position = Vector3(world_position.x, 0.07, world_position.z)
	_telegraph.scale = Vector3.ONE * maxf(radius_m / 0.44, 0.7)
	_telegraph_base_scale = _telegraph.scale
	_telegraph.visible = true


## Positions a one-metre strip between the enemy and its locked target.
## Args:
##   marker: trajectory mesh to position.
##   direction: normalized horizontal path direction.
##   length_m: path length in metres.
## Side effects: changes the marker transform, longitudinal scale and saved pulse baseline.
func _position_trajectory_telegraph(marker: MeshInstance3D, direction: Vector3, length_m: float) -> void:
	var midpoint: Vector3 = global_position + direction * length_m * 0.5
	marker.global_position = Vector3(midpoint.x, 0.045, midpoint.z)
	marker.global_rotation.y = atan2(-direction.x, -direction.z)
	marker.scale = Vector3(1.0, 1.0, length_m)
	if marker == _trajectory_telegraph:
		_trajectory_base_scale = marker.scale
	for lane_index: int in range(_fan_telegraphs.size()):
		if marker == _fan_telegraphs[lane_index]:
			_fan_base_scales[lane_index] = marker.scale


## Makes the warning pulse faster and more saturated as its locked hit approaches.
## Side effects: scales warning meshes and raises the wick-gold ink opacity.
func _update_telegraph_pulse() -> void:
	var windup_progress: float = 1.0 - clampf(
		_state_time_left_s / maxf(_windup_duration_s, 0.001),
		0.0,
		1.0
	)
	# pulse_phase: warning oscillation rate, increasing as the wind-up approaches impact.
	var pulse_phase: float = _elapsed_s * (8.0 + windup_progress * 16.0)
	# pulse_amount: restrained scale and pigment accent, combining oscillation with wind-up progress.
	var pulse_amount: float = sin(pulse_phase) * 0.035 + windup_progress * 0.045
	var size_multiplier: float = 1.0 + pulse_amount
	var warning_opacity: float = clampf(0.74 + windup_progress * 0.18 + pulse_amount * 0.8, 0.7, 1.0)
	if _telegraph.visible:
		_telegraph.scale = _telegraph_base_scale * size_multiplier
		_telegraph_material.set_shader_parameter("opacity", warning_opacity)
	if _trajectory_telegraph.visible:
		_trajectory_telegraph.scale = Vector3(
			_trajectory_base_scale.x * (1.0 + pulse_amount * 1.6),
			_trajectory_base_scale.y,
			_trajectory_base_scale.z
		)
		var trajectory_material: ShaderMaterial = _trajectory_telegraph.material_override as ShaderMaterial
		trajectory_material.set_shader_parameter("opacity", warning_opacity)
	for lane_index: int in range(_fan_telegraphs.size()):
		var marker: MeshInstance3D = _fan_telegraphs[lane_index]
		if not marker.visible:
			continue
		marker.scale = Vector3(
			_fan_base_scales[lane_index].x * (1.0 + pulse_amount * 1.6),
			_fan_base_scales[lane_index].y,
			_fan_base_scales[lane_index].z
		)
		var fan_material: ShaderMaterial = marker.material_override as ShaderMaterial
		fan_material.set_shader_parameter("opacity", warning_opacity)


## Keeps Loneliness's connected soul line attached to the moving player.
## Side effects: updates the active tether marker's direction, position, and length.
func _update_active_tether_telegraph() -> void:
	if target == null or not is_instance_valid(target):
		_hide_telegraphs()
		return
	var toward_target: Vector3 = target.global_position - global_position
	toward_target.y = 0.0
	if toward_target.length_squared() <= 0.0001:
		_hide_telegraphs()
		return
	var length_m: float = toward_target.length()
	_position_trajectory_telegraph(_trajectory_telegraph, toward_target / length_m, length_m)
	_trajectory_telegraph.visible = true


## Hides every ring, path and fan strip after the wind-up ends.
## Side effects: disables all telegraph mesh instances on this ghost.
func _hide_telegraphs() -> void:
	_telegraph.visible = false
	if _trajectory_telegraph != null:
		_trajectory_telegraph.visible = false
	for marker: MeshInstance3D in _fan_telegraphs:
		marker.visible = false


## Starts guard, counter, or damage-active timing after a completed wind-up.
## Side effects: emits the locked attack request once per active window.
func _enter_active_state() -> void:
	if data.ability == EnemyData.Ability.COUNTER_GUARD and not _guard_counter_windup:
		state = State.GUARD
		is_guarding = true
		_state_time_left_s = data.guard_duration_s
		_hide_telegraphs()
		return
	state = State.ACTIVE
	is_guarding = false
	_state_time_left_s = data.active_s
	if data.ability != EnemyData.Ability.TETHER:
		_hide_telegraphs()
	if data.ability == EnemyData.Ability.LUNGE:
		velocity = _attack_direction * data.ability_strength
	elif data.ability == EnemyData.Ability.RETREAT:
		var retreat_speed_mps: float = data.ability_strength / maxf(data.active_s, 0.001)
		velocity = -_attack_direction * retreat_speed_mps
	attack_resolved.emit(self, _attack_target_position, _attack_direction)


## Checks whether the attacker stands inside this ghost's frontal guard arc.
## Args:
##   attacker_position: world position of the player's CharacterBody3D.
## Returns: true when the attacker is within the 110-degree frontal arc.
func _is_attacker_in_front(attacker_position: Vector3) -> bool:
	var to_attacker: Vector3 = attacker_position - global_position
	to_attacker.y = 0.0
	return to_attacker.length_squared() > 0.0001 and facing_direction.dot(to_attacker.normalized()) > 0.34


## Returns the normalized horizontal direction between two world points.
## Args:
##   from_position: starting world position.
##   to_position: destination world position.
## Returns: a unit XZ direction, or Vector3.FORWARD for coincident points.
static func _horizontal_direction(from_position: Vector3, to_position: Vector3) -> Vector3:
	var direction: Vector3 = to_position - from_position
	direction.y = 0.0
	if direction.length_squared() <= 0.0001:
		return Vector3.FORWARD
	return direction.normalized()


## Updates the small world-space health bar after a card hit.
## Side effects: scales the health fill without changing its anchored left edge.
func _update_health_bar() -> void:
	if data == null or _health_fill == null:
		return
	var fraction: float = clampf(current_health / maxf(data.max_health, 0.001), 0.0, 1.0)
	_health_fill.scale.x = fraction
	_health_fill.position.x = -0.33 * (1.0 - fraction)
