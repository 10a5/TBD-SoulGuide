class_name CombatVfx
extends Node3D
## Builds short-lived Paper Theatre marks for attacks, impacts and teleports.

const COMBAT_INK: Shader = preload("res://shaders/combat_ink.gdshader")
const COLOR_INK: Color = Color("#332723")
const COLOR_PAPER: Color = Color("#E8DDC7")
const COLOR_CINNABAR: Color = Color("#C85E46")
const COLOR_GOLD: Color = Color("#E5AA61")
const COLOR_CELADON: Color = Color("#82958A")
const COLOR_VIOLET: Color = Color("#81717A")
# Combat mark lifetimes in seconds; longer values keep paper strokes legible for more frames.
const ATTACK_MARK_DURATION_S: float = 0.32
const IMPACT_MARK_DURATION_S: float = 0.34
const TELEPORT_MARK_DURATION_S: float = 0.4
const SHIELD_GAIN_MARK_DURATION_S: float = 0.46


class EffectTrack extends RefCounted:
	## Holds the animation state for one transient effect root.
	var node: Node3D
	var duration_s: float
	var elapsed_s: float
	var origin: Vector3
	var rise_m: float
	var start_scale: Vector3
	var end_scale: Vector3
	var materials: Array[ShaderMaterial]
	# material_opacities: authored starting alpha for each layer, so ink stays darker than pigment.
	var material_opacities: Array[float]


var _active_effects: Array[EffectTrack] = []


## Fades and expands all active combat marks using frame time while preserving each layer's authored opacity.
## Args:
##   delta: elapsed frame time in seconds.
## Side effects: updates effect transforms and opacity, then frees completed effects.
func _process(delta: float) -> void:
	for effect_index: int in range(_active_effects.size() - 1, -1, -1):
		var effect: EffectTrack = _active_effects[effect_index]
		if not is_instance_valid(effect.node):
			_active_effects.remove_at(effect_index)
			continue
		effect.elapsed_s = minf(effect.duration_s, effect.elapsed_s + maxf(delta, 0.0))
		var progress: float = effect.elapsed_s / maxf(effect.duration_s, 0.001)
		var eased_progress: float = progress * progress * (3.0 - 2.0 * progress)
		effect.node.global_position = effect.origin + Vector3.UP * effect.rise_m * progress
		effect.node.scale = effect.start_scale.lerp(effect.end_scale, eased_progress)
		var fade_factor: float = 1.0 - smoothstep(0.42, 1.0, progress)
		for material_index: int in range(effect.materials.size()):
			var material: ShaderMaterial = effect.materials[material_index]
			material.set_shader_parameter(
				"opacity", effect.material_opacities[material_index] * fade_factor
			)
		if progress >= 1.0:
			effect.node.queue_free()
			_active_effects.remove_at(effect_index)


## Shows a paper sweep or projectile trace for a resolved player attack.
## Args:
##   origin: player's world position at the action contact frame.
##   direction: locked horizontal attack direction.
##   card: card resource describing the action and its authored area or range.
##   trace_length_m: optional wall-limited visual range override for Single Shot.
## Side effects: adds an animated ink-backed paper sweep or projectile trace to this VFX node.
func play_player_attack(
	origin: Vector3,
	direction: Vector3,
	card: CardData,
	trace_length_m: float = -1.0
) -> void:
	if card == null:
		return
	var flat_direction: Vector3 = Vector3(direction.x, 0.0, direction.z).normalized()
	if flat_direction.is_zero_approx():
		flat_direction = Vector3.FORWARD
	var effect_root: Node3D = Node3D.new()
	effect_root.name = "PlayerAttackMark"
	effect_root.rotation.y = atan2(-flat_direction.x, -flat_direction.z)
	var materials: Array[ShaderMaterial] = []
	var effect_start_scale: Vector3 = Vector3.ONE
	var effect_end_scale: Vector3 = Vector3.ONE
	if card.card_id == &"shot":
		var selected_trace_length: float = trace_length_m if trace_length_m > 0.0 else card.range_m
		var trace_length: float = maxf(selected_trace_length, 0.25)
		var trace_underlay: MeshInstance3D = _add_mesh(
			effect_root,
			_make_line_mesh(trace_length, 0.42),
			_make_material(COLOR_INK, 0.42)
		)
		var underlay_material: ShaderMaterial = trace_underlay.material_override as ShaderMaterial
		underlay_material.render_priority = 0
		trace_underlay.position.y = 0.085
		materials.append(trace_underlay.material_override as ShaderMaterial)
		var trace: MeshInstance3D = _add_mesh(
			effect_root, _make_line_mesh(trace_length, 0.22), _make_material(COLOR_PAPER, 0.82)
		)
		var paper_trace_material: ShaderMaterial = trace.material_override as ShaderMaterial
		paper_trace_material.render_priority = 1
		trace.position.y = 0.12
		materials.append(trace.material_override as ShaderMaterial)
		var trace_edge: MeshInstance3D = _add_mesh(
			effect_root, _make_line_mesh(trace_length, 0.07), _make_material(COLOR_GOLD, 0.92)
		)
		var gold_trace_material: ShaderMaterial = trace_edge.material_override as ShaderMaterial
		gold_trace_material.render_priority = 2
		trace_edge.position = Vector3(0.0, 0.145, -0.015)
		materials.append(trace_edge.material_override as ShaderMaterial)
	else:
		var radius_m: float = _attack_visual_radius(card)
		var arc_radians: float = TAU if card.card_id in [&"front_kick", &"dive_slash"] else _attack_arc(card.card_id)
		effect_start_scale = Vector3.ONE * 0.82
		effect_end_scale = Vector3(1.14, 1.0, 1.14)
		var ink_arc: MeshInstance3D = _add_mesh(
			effect_root,
			_make_annular_arc_mesh(radius_m, arc_radians, 0.56, 24),
			_make_material(COLOR_INK, 0.5)
		)
		var ink_arc_material: ShaderMaterial = ink_arc.material_override as ShaderMaterial
		ink_arc_material.render_priority = 0
		ink_arc.position.y = 0.055
		materials.append(ink_arc.material_override as ShaderMaterial)
		var gold_sweep: MeshInstance3D = _add_mesh(
			effect_root,
			_make_annular_arc_mesh(radius_m, arc_radians, 0.22, 24),
			_make_material(COLOR_GOLD, 0.94)
		)
		var sweep_material: ShaderMaterial = gold_sweep.material_override as ShaderMaterial
		sweep_material.render_priority = 1
		gold_sweep.position.y = 0.08
		materials.append(sweep_material)
		var paper_edge: MeshInstance3D = _add_mesh(
			effect_root,
			_make_annular_arc_mesh(radius_m + 0.13, arc_radians * 0.88, 0.09, 24),
			_make_material(COLOR_PAPER, 0.92)
		)
		var paper_edge_material: ShaderMaterial = paper_edge.material_override as ShaderMaterial
		paper_edge_material.render_priority = 2
		paper_edge.position.y = 0.105
		materials.append(paper_edge_material)
	_spawn_effect(
		effect_root,
		origin,
		ATTACK_MARK_DURATION_S,
		0.015,
		effect_start_scale,
		effect_end_scale,
		materials
	)


## Shows a brief cinnabar impact mark or a gold mark when an enemy blocks a card.
## Args:
##   world_position: target contact point; its XZ position anchors the camera-facing impact stamp.
##   blocked: whether the hit was intercepted by the enemy's guard.
## Side effects: adds an expanding ink-backed paper splat and pale edge ring on a camera-facing vertical plane.
func play_card_impact(world_position: Vector3, blocked: bool = false) -> void:
	var effect_root: Node3D = Node3D.new()
	effect_root.name = "CardImpactMark"
	var impact_color: Color = COLOR_GOLD if blocked else COLOR_CINNABAR
	var materials: Array[ShaderMaterial] = []
	# impact_anchor: target contact XZ position; the stamp sits at torso height to clear the target silhouette (m).
	var impact_anchor: Vector3 = Vector3(world_position.x, 0.0, world_position.z)
	var camera_facing_direction: Vector3 = Vector3.BACK
	if is_inside_tree():
		var active_camera: Camera3D = get_viewport().get_camera_3d()
		if active_camera != null:
			camera_facing_direction = active_camera.global_position - impact_anchor
			camera_facing_direction.y = 0.0
	if camera_facing_direction.is_zero_approx():
		camera_facing_direction = Vector3.BACK
	else:
		camera_facing_direction = camera_facing_direction.normalized()
	effect_root.rotation.y = atan2(-camera_facing_direction.x, -camera_facing_direction.z)
	var ink_splat: MeshInstance3D = _add_mesh(
		effect_root, _make_splat_mesh(0.42), _make_material(COLOR_INK, 0.52)
	)
	ink_splat.material_override.render_priority = 0
	ink_splat.rotation.x = PI * 0.5
	ink_splat.position.y = 0.045
	materials.append(ink_splat.material_override as ShaderMaterial)
	var splat: MeshInstance3D = _add_mesh(
		effect_root, _make_splat_mesh(0.34), _make_material(impact_color, 0.94)
	)
	splat.material_override.render_priority = 1
	splat.rotation.x = PI * 0.5
	splat.position.y = 0.065
	materials.append(splat.material_override as ShaderMaterial)
	var ring: MeshInstance3D = _add_mesh(
		effect_root,
		_make_annular_arc_mesh(0.46, TAU * 0.78, 0.07, 24),
		_make_material(COLOR_PAPER, 0.94)
	)
	ring.material_override.render_priority = 2
	ring.rotation.x = PI * 0.5
	ring.position.y = 0.085
	materials.append(ring.material_override as ShaderMaterial)
	_spawn_effect(
		effect_root,
		impact_anchor + Vector3.UP * 0.78,
		IMPACT_MARK_DURATION_S,
		0.012,
		Vector3.ONE * 0.78,
		Vector3.ONE * 1.34,
		materials
	)


## Marks a landed enemy attack with restrained damage or status-effect colour.
## Args:
##   world_position: player's world-space hit anchor used to place the camera-facing torso stamp.
##   damaging: true for damage, false for a non-damaging pull or tether.
##   source_direction: horizontal direction from the player toward the attacker.
## Side effects: adds an expanding ink-backed hit mark on a camera-facing vertical plane at torso height.
func play_enemy_impact(
	world_position: Vector3,
	damaging: bool,
	source_direction: Vector3 = Vector3.ZERO
) -> void:
	var flat_source_direction: Vector3 = Vector3(source_direction.x, 0.0, source_direction.z).normalized()
	# camera_facing_direction: horizontal direction toward the view, used to keep the decal in front of the silhouette.
	var camera_facing_direction: Vector3 = -flat_source_direction
	if is_inside_tree():
		var active_camera: Camera3D = get_viewport().get_camera_3d()
		if active_camera != null:
			camera_facing_direction = active_camera.global_position - world_position
			camera_facing_direction.y = 0.0
	if camera_facing_direction.is_zero_approx():
		camera_facing_direction = Vector3.BACK
	else:
		camera_facing_direction = camera_facing_direction.normalized()
	# impact_position: XZ anchor offset toward the camera-facing edge of the player (m).
	var impact_position: Vector3 = Vector3(
		world_position.x + camera_facing_direction.x * 0.42,
		0.0,
		world_position.z + camera_facing_direction.z * 0.42
	)
	var effect_root: Node3D = Node3D.new()
	effect_root.name = "EnemyImpactMark"
	effect_root.rotation.y = atan2(-camera_facing_direction.x, -camera_facing_direction.z)
	var impact_color: Color = COLOR_CINNABAR if damaging else COLOR_CELADON
	var materials: Array[ShaderMaterial] = []
	var ink_splat: MeshInstance3D = _add_mesh(
		effect_root, _make_splat_mesh(0.46), _make_material(COLOR_INK, 0.55)
	)
	ink_splat.material_override.render_priority = 0
	ink_splat.rotation.x = PI * 0.5
	ink_splat.position.y = 0.045
	materials.append(ink_splat.material_override as ShaderMaterial)
	var splat: MeshInstance3D = _add_mesh(
		effect_root, _make_splat_mesh(0.38), _make_material(impact_color, 0.94)
	)
	splat.material_override.render_priority = 1
	splat.rotation.x = PI * 0.5
	splat.position.y = 0.065
	materials.append(splat.material_override as ShaderMaterial)
	var ring: MeshInstance3D = _add_mesh(
		effect_root,
		_make_annular_arc_mesh(0.5, TAU * 0.72, 0.07, 24),
		_make_material(COLOR_GOLD, 0.94)
	)
	ring.material_override.render_priority = 2
	ring.rotation.x = PI * 0.5
	ring.position.y = 0.085
	materials.append(ring.material_override as ShaderMaterial)
	_spawn_effect(
		effect_root,
		impact_position + Vector3.UP * 0.78,
		IMPACT_MARK_DURATION_S,
		0.012,
		Vector3.ONE * 0.76,
		Vector3.ONE * 1.32,
		materials
	)


## Raises a celadon paper ward around the player when Generate Shield succeeds.
## Args:
##   world_position: player's world-space ground position at shield activation.
## Side effects: adds three expanding ink-backed guard rings that rise and fade around the player.
func play_shield_gain(world_position: Vector3) -> void:
	var effect_root: Node3D = Node3D.new()
	effect_root.name = "ShieldGainWard"
	var materials: Array[ShaderMaterial] = []
	# ring_radii_m: shrinking horizontal rings shape the rising paper layers like a protective shell.
	var ring_radii_m: Array[float] = [0.84, 0.7, 0.52]
	# ring_heights_m: local heights of the ward bands above the player's feet.
	var ring_heights_m: Array[float] = [0.12, 0.56, 0.98]
	for ring_index: int in range(ring_radii_m.size()):
		_add_shield_ring(
			effect_root,
			ring_radii_m[ring_index],
			ring_heights_m[ring_index],
			float(ring_index) * TAU / float(ring_radii_m.size()),
			materials
		)
	_spawn_effect(
		effect_root,
		world_position,
		SHIELD_GAIN_MARK_DURATION_S,
		0.22,
		Vector3.ONE * 0.72,
		Vector3.ONE * 1.08,
		materials
	)


## Connects the source and actual destination of a wall-limited blink.
## Args:
##   source_position: player position before the displacement.
##   destination_position: actual position after collision resolution.
## Side effects: adds departure and arrival rings plus a fading thread path when displacement is nonzero.
func play_teleport(source_position: Vector3, destination_position: Vector3) -> void:
	var displacement: Vector3 = destination_position - source_position
	displacement.y = 0.0
	var distance_m: float = displacement.length()
	if distance_m <= 0.08:
		_spawn_teleport_ring(source_position, 0.44, COLOR_VIOLET)
		return
	var direction: Vector3 = displacement / distance_m
	# source_endpoint: slight trailing offset keeps the departure seal visible around the character (m).
	var source_endpoint: Vector3 = source_position - direction * 0.14
	_spawn_teleport_ring(source_endpoint, 0.56, COLOR_VIOLET)
	_spawn_teleport_ring(destination_position, 0.64, COLOR_CELADON)
	var thread_root: Node3D = Node3D.new()
	thread_root.name = "TeleportThread"
	thread_root.rotation.y = atan2(-direction.x, -direction.z)
	var thread_underlay: MeshInstance3D = _add_mesh(
		thread_root,
		_make_line_mesh(distance_m, 0.28),
		_make_material(COLOR_INK, 0.42)
	)
	thread_underlay.material_override.render_priority = 0
	thread_underlay.position.y = 0.065
	var paper_thread: MeshInstance3D = _add_mesh(
		thread_root,
		_make_line_mesh(distance_m, 0.15),
		_make_material(COLOR_PAPER, 0.7)
	)
	paper_thread.material_override.render_priority = 1
	paper_thread.position.y = 0.09
	var thread: MeshInstance3D = _add_mesh(
		thread_root,
		_make_line_mesh(distance_m, 0.055),
		_make_material(COLOR_GOLD, 0.92)
	)
	thread.material_override.render_priority = 2
	thread.position.y = 0.115
	var materials: Array[ShaderMaterial] = [
		thread_underlay.material_override as ShaderMaterial,
		paper_thread.material_override as ShaderMaterial,
		thread.material_override as ShaderMaterial,
	]
	_spawn_effect(
		thread_root,
		source_position,
		TELEPORT_MARK_DURATION_S,
		0.015,
		Vector3.ONE,
		Vector3.ONE,
		materials
	)


## Returns the number of animated marks still owned by this node.
## Returns: count of active visual effects.
func active_effect_count() -> int:
	return _active_effects.size()


## Adds one mesh and its material to a temporary effect root.
## Args:
##   effect_root: node grouping the transient effect pieces.
##   mesh: procedural mesh to display.
##   material: Paper Theatre ink material for the mesh.
## Returns: the new mesh instance.
func _add_mesh(effect_root: Node3D, mesh: Mesh, material: ShaderMaterial) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	effect_root.add_child(instance)
	return instance


## Spawns a transform and opacity track for a transient effect.
## Args:
##   effect_root: node to animate and free.
##   origin: world-space start position.
##   duration_s: lifetime in seconds.
##   rise_m: vertical drift over the lifetime, in metres.
##   start_scale: initial world-facing scale.
##   end_scale: final world-facing scale.
##   materials: shader materials whose opacity should fade.
## Side effects: adds the root to the scene, captures authored layer opacity, and tracks its animation.
func _spawn_effect(
	effect_root: Node3D,
	origin: Vector3,
	duration_s: float,
	rise_m: float,
	start_scale: Vector3,
	end_scale: Vector3,
	materials: Array[ShaderMaterial]
) -> void:
	add_child(effect_root)
	effect_root.global_position = origin
	effect_root.scale = start_scale
	var material_opacities: Array[float] = []
	for material: ShaderMaterial in materials:
		material_opacities.append(float(material.get_shader_parameter("opacity")))
	var track: EffectTrack = EffectTrack.new()
	track.node = effect_root
	track.duration_s = duration_s
	track.elapsed_s = 0.0
	track.origin = origin
	track.rise_m = rise_m
	track.start_scale = start_scale
	track.end_scale = end_scale
	track.materials = materials
	track.material_opacities = material_opacities
	_active_effects.append(track)


## Creates one expanding, ink-backed pigment ring for a teleport endpoint.
## Args:
##   world_position: endpoint position in world space.
##   radius_m: authored visual radius in metres.
##   color: celadon or violet spirit pigment.
## Side effects: adds the endpoint ring and a wick-gold inner arc.
func _spawn_teleport_ring(world_position: Vector3, radius_m: float, color: Color) -> void:
	var ring_root: Node3D = Node3D.new()
	ring_root.name = "TeleportEndpoint"
	var materials: Array[ShaderMaterial] = []
	var ink_ring: MeshInstance3D = _add_mesh(
		ring_root,
		_make_annular_arc_mesh(radius_m, TAU * 0.78, 0.17, 28),
		_make_material(COLOR_INK, 0.44)
	)
	ink_ring.material_override.render_priority = 0
	ink_ring.position.y = 0.04
	materials.append(ink_ring.material_override as ShaderMaterial)
	var spirit_ring: MeshInstance3D = _add_mesh(
		ring_root,
		_make_annular_arc_mesh(radius_m, TAU * 0.76, 0.09, 28),
		_make_material(color, 0.88)
	)
	spirit_ring.material_override.render_priority = 1
	spirit_ring.position.y = 0.065
	materials.append(spirit_ring.material_override as ShaderMaterial)
	var gold_arc: MeshInstance3D = _add_mesh(
		ring_root,
		_make_annular_arc_mesh(radius_m * 0.62, TAU * 0.46, 0.035, 20),
		_make_material(COLOR_GOLD, 0.94)
	)
	gold_arc.material_override.render_priority = 2
	gold_arc.position.y = 0.09
	materials.append(gold_arc.material_override as ShaderMaterial)
	_spawn_effect(
		ring_root,
		world_position,
		TELEPORT_MARK_DURATION_S,
		0.12,
		Vector3.ONE * 0.58,
		Vector3.ONE * 1.4,
		materials
	)


## Adds one ink-backed celadon guard band and its rotating wick-gold accent.
## Args:
##   effect_root: grouped root node for the animated ward.
##   radius_m: ring center radius in metres.
##   height_m: local vertical position above the player's feet in metres.
##   accent_rotation_rad: yaw offset for the gold paper accent.
##   materials: shared opacity track receiving the ring's three materials.
## Side effects: adds the ring meshes below the ward root and records their materials for fading.
func _add_shield_ring(
	effect_root: Node3D,
	radius_m: float,
	height_m: float,
	accent_rotation_rad: float,
	materials: Array[ShaderMaterial]
) -> void:
	var ink_ring: MeshInstance3D = _add_mesh(
		effect_root,
		_make_annular_arc_mesh(radius_m, TAU * 0.88, 0.15, 24),
		_make_material(COLOR_INK, 0.48)
	)
	ink_ring.material_override.render_priority = 0
	ink_ring.position.y = height_m
	materials.append(ink_ring.material_override as ShaderMaterial)
	var celadon_ring: MeshInstance3D = _add_mesh(
		effect_root,
		_make_annular_arc_mesh(radius_m, TAU * 0.84, 0.085, 24),
		_make_material(COLOR_CELADON, 0.9)
	)
	celadon_ring.material_override.render_priority = 1
	celadon_ring.position.y = height_m + 0.025
	materials.append(celadon_ring.material_override as ShaderMaterial)
	var gold_mark: MeshInstance3D = _add_mesh(
		effect_root,
		_make_annular_arc_mesh(radius_m * 0.78, TAU * 0.3, 0.045, 12),
		_make_material(COLOR_GOLD, 0.94)
	)
	gold_mark.material_override.render_priority = 2
	gold_mark.position.y = height_m + 0.05
	gold_mark.rotation.y = accent_rotation_rad
	materials.append(gold_mark.material_override as ShaderMaterial)


## Builds a translucent material using the game's paper pigment shader.
## Args:
##   color: approved Paper Theatre palette colour.
##   opacity: starting alpha from zero to one.
## Returns: a matte unlit shader material with subtle paper fibre.
static func _make_material(color: Color, opacity: float) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = COMBAT_INK
	material.set_shader_parameter("pigment_color", color)
	material.set_shader_parameter("opacity", clampf(opacity, 0.0, 1.0))
	material.set_shader_parameter("fibre_strength", 0.025)
	return material


## Builds a tapered annular paper strip in the local XZ plane.
## Args:
##   radius_m: centre radius of the arc in metres.
##   arc_radians: angular span around local forward, in radians.
##   width_m: band width in metres.
##   segments: number of quads along the arc.
## Returns: an ArrayMesh whose local forward axis is -Z.
static func _make_annular_arc_mesh(
	radius_m: float,
	arc_radians: float,
	width_m: float,
	segments: int
) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	var inner_radius: float = maxf(radius_m - width_m * 0.5, 0.01)
	var outer_radius: float = radius_m + width_m * 0.5
	var safe_segments: int = maxi(segments, 3)
	for segment_index: int in range(safe_segments):
		var angle_start: float = -arc_radians * 0.5 + arc_radians * float(segment_index) / float(safe_segments)
		var angle_end: float = -arc_radians * 0.5 + arc_radians * float(segment_index + 1) / float(safe_segments)
		var vertex_base: int = vertices.size()
		vertices.append(Vector3(sin(angle_start) * inner_radius, 0.0, -cos(angle_start) * inner_radius))
		vertices.append(Vector3(sin(angle_start) * outer_radius, 0.0, -cos(angle_start) * outer_radius))
		vertices.append(Vector3(sin(angle_end) * outer_radius, 0.0, -cos(angle_end) * outer_radius))
		vertices.append(Vector3(sin(angle_end) * inner_radius, 0.0, -cos(angle_end) * inner_radius))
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


## Builds a simple forward ribbon for Single Shot or the teleport thread.
## Args:
##   length_m: ribbon length in metres.
##   width_m: ribbon width in metres.
## Returns: an ArrayMesh extending along local -Z.
static func _make_line_mesh(length_m: float, width_m: float) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	var half_width: float = maxf(width_m, 0.01) * 0.5
	var safe_length: float = maxf(length_m, 0.05)
	var vertices: PackedVector3Array = PackedVector3Array([
		Vector3(-half_width, 0.0, 0.0),
		Vector3(half_width, 0.0, 0.0),
		Vector3(half_width, 0.0, -safe_length),
		Vector3(-half_width, 0.0, -safe_length),
	])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0),
	])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Builds an irregular paper splash as a small radial polygon.
## Args:
##   radius_m: maximum splash radius in metres.
## Returns: a triangulated ArrayMesh with a hand-cut outer edge.
static func _make_splat_mesh(radius_m: float) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	var vertices: PackedVector3Array = PackedVector3Array([Vector3.ZERO])
	var normals: PackedVector3Array = PackedVector3Array([Vector3.UP])
	var uvs: PackedVector2Array = PackedVector2Array([Vector2(0.5, 0.5)])
	var indices: PackedInt32Array = PackedInt32Array()
	var radii: Array[float] = [0.82, 1.0, 0.69, 0.93, 0.74, 1.0, 0.72, 0.88, 0.66, 0.98, 0.77, 0.9]
	for point_index: int in range(radii.size()):
		var angle: float = TAU * float(point_index) / float(radii.size())
		var point_radius: float = radius_m * radii[point_index]
		vertices.append(Vector3(cos(angle) * point_radius, 0.0, sin(angle) * point_radius))
		normals.append(Vector3.UP)
		uvs.append(Vector2(0.5 + cos(angle) * 0.5, 0.5 + sin(angle) * 0.5))
		var next_point: int = 1 + ((point_index + 1) % radii.size())
		indices.append_array(PackedInt32Array([0, 1 + point_index, next_point]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Returns the visual reach of one player attack.
## Args:
##   card: action data whose radius may define the visible sweep.
## Returns: visual sweep radius in metres, preferring the authored card radius when available.
static func _attack_visual_radius(card: CardData) -> float:
	if card.radius_m > 0.0:
		return card.radius_m
	if card.card_id == &"dash_slash":
		return 2.1
	if card.card_id == &"airborne_slash":
		return 1.5
	return 1.3


## Returns the forward arc angle for one non-circular melee card.
## Args:
##   card_id: stable CardData identifier.
## Returns: angular span in radians.
static func _attack_arc(card_id: StringName) -> float:
	match card_id:
		&"punch":
			return 2.8
		&"slash", &"charged_slash":
			return 1.22
		&"sweep":
			return 1.9
		&"dash_slash", &"airborne_slash":
			return 1.3
		_:
			return 1.35
