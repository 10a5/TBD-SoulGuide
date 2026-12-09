extends RefCounted
## Focused checks for the ten enemy models, combat geometry, and player status handling.

const EnemyEncounterScript = preload("res://scripts/enemies/enemy_encounter.gd")
const EnemyCatalogScript = preload("res://scripts/enemies/enemy_catalog.gd")
const EnemyIdleMotionScript = preload("res://scripts/enemies/enemy_idle_motion.gd")
const GhostEnemyScene: PackedScene = preload("res://scenes/enemies/ghost_enemy.tscn")
const PlayerScene: PackedScene = preload("res://scenes/player/player.tscn")
const MainScene: PackedScene = preload("res://scenes/main.tscn")


## Runs enemy asset and combat checks through the shared reporter.
## Args:
##   check: shared test reporter accepting condition and label.
##   tree: SceneTree used to add the player node for signal and physics-owned state checks.
## Side effects: instances enemy models and one temporary player node.
static func run(check: Callable, tree: SceneTree) -> void:
	_test_idle_motion_profiles(check)
	_test_catalog_and_models(check)
	_test_attack_geometry(check)
	await _test_player_hit_resolution(check, tree)
	await _test_ghost_scene(check, tree)
	await _test_main_encounter(check, tree)


## Verifies all ten emotion profiles use small, valid, state-aware accessory motions.
## Args:
##   check: shared test reporter.
## Side effects: none.
static func _test_idle_motion_profiles(check: Callable) -> void:
	print("Enemy accessory idle motion")
	var enemies: Array[EnemyData] = EnemyCatalogScript.all_enemies()
	for enemy: EnemyData in enemies:
		var channels: Array[EnemyIdleMotionScript.Channel] = EnemyIdleMotionScript.profile_for(enemy.enemy_id)
		check.call(channels.size() >= 2, "%s has multiple emotion-specific idle accents" % enemy.enemy_id)
		for channel: EnemyIdleMotionScript.Channel in channels:
			check.call(
				channel.amplitude_rad > 0.0
				and channel.amplitude_rad <= 0.14
				and channel.frequency_hz > 0.0
				and is_equal_approx(channel.rotation_axis.length(), 1.0),
				"%s/%s uses a restrained unit-axis motion profile" % [enemy.enemy_id, channel.pivot_name]
			)
	var sample_channel: EnemyIdleMotionScript.Channel = EnemyIdleMotionScript.profile_for(&"sorrow")[0]
	var peak_time_s: float = (PI * 0.5 - sample_channel.phase_rad) / (TAU * sample_channel.frequency_hz)
	check.call(is_equal_approx(
		EnemyIdleMotionScript.sample_angle(sample_channel, peak_time_s, 1.0),
		sample_channel.amplitude_rad
	), "idle motion reaches its authored angle at the sine peak")
	check.call(is_zero_approx(
		EnemyIdleMotionScript.sample_angle(sample_channel, peak_time_s, 0.0)
	), "zero state weight returns every accessory to its rest angle")
	check.call(EnemyIdleMotionScript.profile_for(&"missing").is_empty(), "unknown emotion has no idle motion profile")
	check.call(is_equal_approx(GhostEnemy.idle_motion_weight_for_state(GhostEnemy.State.APPROACH), 1.0),
		"approach shows the full emotion idle motion")
	check.call(GhostEnemy.idle_motion_weight_for_state(GhostEnemy.State.WIND_UP) < 1.0,
		"wind-up settles accessories before an attack")
	check.call(is_zero_approx(GhostEnemy.idle_motion_weight_for_state(GhostEnemy.State.ACTIVE)),
		"active attacks stop accessory motion")
	check.call(GhostEnemy.idle_motion_weight_for_state(GhostEnemy.State.RECOVERY) > 0.0,
		"recovery gently restores accessory motion")


## Confirms each authored enemy resource points to a loadable, visibly modelled GLB.
## Args:
##   check: shared test reporter.
## Side effects: instantiates each GLB scene briefly and frees it after inspection.
static func _test_catalog_and_models(check: Callable) -> void:
	print("EnemyCatalog and Blender models")
	var enemies: Array[EnemyData] = EnemyCatalogScript.all_enemies()
	check.call(enemies.size() == 10, "enemy catalog contains all ten emotions")
	var seen_ids: Dictionary = {}
	for enemy: EnemyData in enemies:
		check.call(not seen_ids.has(enemy.enemy_id), "%s has a unique stable ID" % enemy.enemy_id)
		seen_ids[enemy.enemy_id] = true
		check.call(enemy.max_health > 0.0 and enemy.damage > 0.0, "%s has positive combat values" % enemy.enemy_id)
		check.call(ResourceLoader.exists(enemy.model_path), "%s GLB exists at its authored path" % enemy.enemy_id)
		var model_scene: PackedScene = load(enemy.model_path) as PackedScene
		check.call(model_scene != null, "%s GLB imports as a scene" % enemy.enemy_id)
		if model_scene == null:
			continue
		var model: Node = model_scene.instantiate()
		var meshes: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
		check.call(meshes.size() >= 8, "%s GLB includes body and symbolic prop meshes" % enemy.enemy_id)
		for channel: EnemyIdleMotionScript.Channel in EnemyIdleMotionScript.profile_for(enemy.enemy_id):
			for part_name: StringName in channel.part_names:
				check.call(
					model.find_child(String(part_name), true, false) != null,
					"%s GLB includes idle motion part %s" % [enemy.enemy_id, part_name]
				)
		model.free()
	check.call(EnemyCatalogScript.find_by_id(&"missing") == null, "unknown enemy ID returns null")
	var ghost_scene: PackedScene = load("res://scenes/enemies/ghost_enemy.tscn") as PackedScene
	check.call(ghost_scene != null, "shared ghost combat scene loads")
	if ghost_scene != null:
		var ghost: GhostEnemy = ghost_scene.instantiate() as GhostEnemy
		check.call(ghost.get_node_or_null("Collision") != null, "ghost scene provides its combat collision")
		check.call(ghost.get_node_or_null("HealthBar/Fill") != null, "ghost scene provides its health display")
		ghost.free()


## Checks representative circle, locked-target, fan, and lunge attack shapes.
## Args:
##   check: shared test reporter.
## Side effects: none.
static func _test_attack_geometry(check: Callable) -> void:
	print("Enemy attack geometry")
	var origin: Vector3 = Vector3.ZERO
	var direction: Vector3 = Vector3.FORWARD
	var locked_point: Vector3 = Vector3(0.0, 0.0, -5.0)
	var sorrow: EnemyData = EnemyCatalogScript.find_by_id(&"sorrow")
	check.call(
		EnemyEncounterScript.enemy_attack_hits_player(sorrow, locked_point, origin, direction, locked_point),
		"Sorrow's tear can hit the locked landing point"
	)
	var dodged_point: Vector3 = locked_point + Vector3.RIGHT * (sorrow.attack_radius_m + 0.2)
	check.call(
		not EnemyEncounterScript.enemy_attack_hits_player(sorrow, dodged_point, origin, direction, locked_point),
		"Sorrow's tear misses a player who rolls outside the warned circle"
	)
	var envy: EnemyData = EnemyCatalogScript.find_by_id(&"envy")
	var close_point: Vector3 = Vector3(0.0, 0.0, -2.0)
	check.call(
		EnemyEncounterScript.enemy_attack_hits_player(envy, close_point, origin, direction, close_point),
		"Envy's lunge can hit a close player in its locked direction"
	)
	check.call(
		not EnemyEncounterScript.enemy_attack_hits_player(envy, Vector3(0.0, 0.0, 2.0), origin, direction, close_point),
		"Envy's lunge does not strike behind its locked direction"
	)
	var wrath: EnemyData = EnemyCatalogScript.find_by_id(&"wrath")
	var edge_point: Vector3 = Vector3(wrath.attack_radius_m - 0.1, 0.0, 0.0)
	var outside_point: Vector3 = Vector3(wrath.attack_radius_m + 0.2, 0.0, 0.0)
	check.call(
		EnemyEncounterScript.enemy_attack_hits_player(wrath, edge_point, origin, direction, edge_point),
		"Wrath's ground slam reaches points inside its radius"
	)
	check.call(
		not EnemyEncounterScript.enemy_attack_hits_player(wrath, outside_point, origin, direction, outside_point),
		"Wrath's ground slam misses points outside its radius"
	)
	var fear: EnemyData = EnemyCatalogScript.find_by_id(&"fear")
	var near_dart: Vector3 = locked_point + Vector3.RIGHT * (fear.attack_radius_m * 0.5)
	var far_dart: Vector3 = locked_point + Vector3.RIGHT * (fear.attack_radius_m + 0.2)
	check.call(
		EnemyEncounterScript.enemy_attack_hits_player(fear, near_dart, origin, direction, locked_point),
		"Fear's paper dart can hit close to its locked path"
	)
	check.call(
		not EnemyEncounterScript.enemy_attack_hits_player(fear, far_dart, origin, direction, locked_point),
		"Fear's paper dart misses outside its narrow path"
	)
	var shame: EnemyData = EnemyCatalogScript.find_by_id(&"shame")
	var angled_lane: Vector3 = direction.rotated(Vector3.UP, 0.45) * 4.0
	check.call(
		EnemyEncounterScript.enemy_attack_hits_player(shame, angled_lane, origin, direction, locked_point),
		"Shame's shard fan covers its outer marked lane"
	)
	var shard_gap_point: Vector3 = direction.rotated(Vector3.UP, 0.225) * 4.0
	check.call(
		not EnemyEncounterScript.enemy_attack_hits_player(shame, shard_gap_point, origin, direction, locked_point),
		"Shame's shard fan leaves a dodge gap between adjacent paper lanes"
	)
	check.call(
		not EnemyEncounterScript.enemy_attack_hits_player(shame, Vector3.RIGHT * 4.0, origin, direction, locked_point),
		"Shame's shard fan leaves a safe gap between lanes"
	)
	var greed: EnemyData = EnemyCatalogScript.find_by_id(&"greed")
	var greedy_target: Vector3 = Vector3(0.0, 0.0, -1.0)
	check.call(
		EnemyEncounterScript.enemy_attack_hits_player(greed, greedy_target, origin, direction, greedy_target),
		"Greed's bite reaches a player inside its close melee range"
	)
	var pride: EnemyData = EnemyCatalogScript.find_by_id(&"pride")
	check.call(
		EnemyEncounterScript.enemy_attack_hits_player(pride, greedy_target, origin, direction, greedy_target),
		"Pride's counter can reach the player it faced during its wind-up"
	)
	check.call(
		not EnemyEncounterScript.enemy_attack_hits_player(pride, Vector3(0.0, 0.0, 1.0), origin, direction, greedy_target),
		"Pride's counter does not hit behind its locked direction"
	)
	var loneliness: EnemyData = EnemyCatalogScript.find_by_id(&"loneliness")
	var tether_target: Vector3 = Vector3(0.0, 0.0, -4.0)
	var tether_side_step: Vector3 = tether_target + Vector3.RIGHT * (loneliness.attack_radius_m + 0.2)
	check.call(
		EnemyEncounterScript.enemy_attack_hits_player(loneliness, tether_target, origin, direction, tether_target),
		"Loneliness can connect its tether along the warned soul line"
	)
	check.call(
		not EnemyEncounterScript.enemy_attack_hits_player(loneliness, tether_side_step, origin, direction, tether_target),
		"Loneliness's tether misses after a lateral dodge out of its line"
	)
	var desire: EnemyData = EnemyCatalogScript.find_by_id(&"desire")
	var desire_target: Vector3 = Vector3(0.0, 0.0, -2.5)
	check.call(
		EnemyEncounterScript.enemy_attack_hits_player(desire, Vector3(0.0, 0.0, -2.0), origin, direction, desire_target),
		"Desire's thread reaches a player along its locked pull line"
	)
	check.call(
		not EnemyEncounterScript.enemy_attack_hits_player(desire, Vector3.RIGHT * 2.0, origin, direction, desire_target),
		"Desire's thread can be sidestepped before the follow-up slap"
	)
	var numbness: EnemyData = EnemyCatalogScript.find_by_id(&"numbness")
	check.call(
		EnemyEncounterScript.enemy_attack_hits_player(numbness, Vector3(0.0, 0.0, -6.5), origin, direction, locked_point),
		"Numbness's pulse reaches a grounded player inside its radius"
	)
	check.call(
		not EnemyEncounterScript.enemy_attack_hits_player(numbness, Vector3(0.0, 0.0, -7.5), origin, direction, locked_point),
		"Numbness's pulse misses outside its radius"
	)


## Verifies shield absorption, emotion effects, non-damaging pulls, and Roll immunity.
## Args:
##   check: shared test reporter.
##   tree: SceneTree that receives the temporary player node.
## Side effects: adds and removes a player node and applies test card actions to it.
static func _test_player_hit_resolution(check: Callable, tree: SceneTree) -> void:
	print("Enemy effects on PlayerController")
	var player: PlayerController = PlayerScene.instantiate() as PlayerController
	tree.root.add_child(player)
	await tree.process_frame
	player.set_physics_process(false)
	var damage_events: Array[float] = []
	player.enemy_damage_received.connect(func(amount: float) -> void:
		damage_events.append(amount)
	)
	var shield: CardData = CardCatalog.find_by_id(&"shield")
	var wrath: EnemyData = EnemyCatalogScript.find_by_id(&"wrath")
	player.action_state_machine.begin_card(shield, Vector3.FORWARD, true)
	check.call(player.receive_enemy_attack(wrath, Vector3.ZERO), "Wrath hit resolves outside Roll")
	check.call(is_equal_approx(player.action_state_machine.shield_points, 2.0), "Shield absorbs eight points from Wrath's hit")
	check.call(damage_events.is_empty(), "fully shielded Wrath hit sends no leftover damage")
	var sorrow: EnemyData = EnemyCatalogScript.find_by_id(&"sorrow")
	player.action_state_machine.shield_points = 0.0
	check.call(player.receive_enemy_attack(sorrow, Vector3.ZERO), "Sorrow hit resolves outside Roll")
	check.call(is_equal_approx(player._slow_speed_multiplier, 0.65), "Sorrow applies its authored movement slow")
	check.call(is_equal_approx(player._slow_time_left_s, 2.0), "Sorrow slow lasts for its authored duration")
	var tether: EnemyData = EnemyCatalogScript.find_by_id(&"loneliness")
	var damage_count_before_tether: int = damage_events.size()
	check.call(player.receive_enemy_attack(tether, Vector3.LEFT), "Loneliness tether connects outside Roll")
	check.call(damage_events.size() == damage_count_before_tether, "Loneliness tether applies no direct damage")
	player._update_enemy_movement_effects(0.61)
	check.call(player._enemy_stagger_time_left_s > 0.0, "standing still breaks the tether and briefly staggers")
	check.call(not player.can_accept_card(CardCatalog.find_by_id(&"punch")), "tether-break stagger briefly locks cards")
	var desire: EnemyData = EnemyCatalogScript.find_by_id(&"desire")
	var damage_count_before_pull: int = damage_events.size()
	check.call(player.receive_enemy_attack(desire, Vector3.LEFT), "Desire's thread connects outside Roll")
	check.call(damage_events.size() == damage_count_before_pull, "Desire's thread pull does no damage before the slap")
	check.call(player._pull_time_left_s > 0.0, "Desire starts the authored follow-up pull window")
	player.action_state_machine.begin_card(CardCatalog.find_by_id(&"roll"), Vector3.FORWARD, true)
	var shield_before_roll_hit: float = player.action_state_machine.shield_points
	check.call(not player.receive_enemy_attack(wrath, Vector3.ZERO), "Roll avoids an incoming enemy attack")
	check.call(is_equal_approx(player.action_state_machine.shield_points, shield_before_roll_hit), "Roll avoidance consumes no shield")
	player.queue_free()
	await tree.process_frame


## Confirms the shared ghost can mount a model and apply its runtime toon material.
## Args:
##   check: shared test reporter.
##   tree: SceneTree that receives the temporary player and enemy nodes.
## Side effects: creates one Sorrow ghost and one player, then frees both.
static func _test_ghost_scene(check: Callable, tree: SceneTree) -> void:
	print("GhostEnemy scene integration")
	var player: PlayerController = PlayerScene.instantiate() as PlayerController
	var ghost: GhostEnemy = GhostEnemyScene.instantiate() as GhostEnemy
	tree.root.add_child(player)
	tree.root.add_child(ghost)
	await tree.process_frame
	player.set_physics_process(false)
	ghost.set_physics_process(false)
	ghost.configure(EnemyCatalogScript.find_by_id(&"sorrow"), player)
	var model_mount: Node3D = ghost.get_node("ModelMount") as Node3D
	check.call(model_mount.get_child_count() == 1, "ghost mounts one selected Blender model")
	var model_meshes: Array[Node] = model_mount.find_children("*", "MeshInstance3D", true, false)
	check.call(model_meshes.size() >= 8, "mounted Blender model keeps its body and carried prop meshes")
	check.call(ghost._idle_motion_tracks.size() == 2, "Sorrow mounts its two accessory motion pivots")
	if not ghost._idle_motion_tracks.is_empty():
		var tear_track: GhostEnemy.AccessoryMotionTrack = ghost._idle_motion_tracks[0]
		var peak_time_s: float = (
			PI * 0.5 - tear_track.channel.phase_rad
		) / (TAU * tear_track.channel.frequency_hz)
		ghost._elapsed_s = peak_time_s
		ghost._idle_motion_blend_weight = 1.0
		ghost._update_accessory_motion(0.0)
		var expected_transform: Transform3D = tear_track.rest_transform * Transform3D(
			Basis(tear_track.channel.rotation_axis, tear_track.channel.amplitude_rad),
			Vector3.ZERO
		)
		check.call(
			tear_track.node.transform.is_equal_approx(expected_transform)
			and not tear_track.node.transform.is_equal_approx(tear_track.rest_transform),
			"Sorrow's carried tear pivots around its rest pose during idle"
		)
	ghost.state = GhostEnemy.State.ACTIVE
	ghost._idle_motion_blend_weight = 1.0
	ghost._update_accessory_motion(0.1)
	check.call(ghost._idle_motion_blend_weight < 1.0 and ghost._idle_motion_blend_weight > 0.0,
		"attack windows settle accessory motion smoothly instead of snapping")
	check.call(ghost.current_health == ghost.data.max_health, "ghost health initializes from its EnemyData resource")
	check.call((ghost.get_node("HealthBar/Fill") as MeshInstance3D).material_override is ShaderMaterial, "ghost health bar uses the Paper Theatre shader")
	ghost.configure(EnemyCatalogScript.find_by_id(&"pride"), player)
	await tree.process_frame
	ghost.state = GhostEnemy.State.GUARD
	ghost.is_guarding = true
	ghost.facing_direction = Vector3.FORWARD
	player.global_position = Vector3(0.0, 0.0, 1.0)
	var punch: CardData = CardCatalog.find_by_id(&"punch")
	ghost.receive_card_hit(punch, player.global_position)
	check.call(ghost.state == GhostEnemy.State.STUNNED, "Pride's open back can be punished during its guard")
	ghost.state = GhostEnemy.State.GUARD
	ghost.is_guarding = true
	player.global_position = Vector3(0.0, 0.0, -1.0)
	ghost.receive_card_hit(punch, player.global_position)
	check.call(ghost.state == GhostEnemy.State.WIND_UP and ghost._telegraph.visible, "Pride's frontal guard shows a counter warning")
	var circle_warning_material: ShaderMaterial = ghost._telegraph.material_override as ShaderMaterial
	check.call(ghost._telegraph.mesh is ArrayMesh
		and circle_warning_material.get_shader_parameter("pigment_color") == Color("#E5AA61"),
		"area warning uses a flat gold paper-ink ring over its ink backing")
	ghost.configure(EnemyCatalogScript.find_by_id(&"fear"), player)
	await tree.process_frame
	ghost.global_position = Vector3.ZERO
	player.global_position = Vector3(0.0, 0.0, -4.0)
	ghost._begin_wind_up()
	check.call(ghost._trajectory_telegraph.visible and not ghost._telegraph.visible, "Fear marks its locked projectile path")
	var warning_base_scale: Vector3 = ghost._trajectory_telegraph.scale
	ghost._state_time_left_s = ghost.data.windup_s * 0.5
	ghost._update_telegraph_pulse()
	var warning_material: ShaderMaterial = ghost._trajectory_telegraph.material_override as ShaderMaterial
	check.call(ghost._trajectory_telegraph.scale.x > warning_base_scale.x
		and float(warning_material.get_shader_parameter("opacity")) > 0.8,
		"enemy telegraph tightens and gains pigment as its wind-up approaches impact")
	ghost.configure(EnemyCatalogScript.find_by_id(&"loneliness"), player)
	await tree.process_frame
	ghost._begin_wind_up()
	ghost._enter_active_state()
	var tether_line_start: Vector3 = ghost._trajectory_telegraph.global_position
	player.global_position = Vector3(2.0, 0.0, -4.0)
	ghost._update_active_tether_telegraph()
	check.call(
		ghost._trajectory_telegraph.visible and not ghost._trajectory_telegraph.global_position.is_equal_approx(tether_line_start),
		"Loneliness keeps its soul line attached to the moving player"
	)
	ghost.configure(EnemyCatalogScript.find_by_id(&"shame"), player)
	await tree.process_frame
	ghost._begin_wind_up()
	var visible_fan_lanes: int = 0
	for marker: MeshInstance3D in ghost._fan_telegraphs:
		if marker.visible:
			visible_fan_lanes += 1
	check.call(visible_fan_lanes == 3 and not ghost._telegraph.visible, "Shame marks three separate paper lanes")
	player.queue_free()
	ghost.queue_free()
	await tree.process_frame


## Confirms the main courtyard owns a live two-ghost opening wave.
## Args:
##   check: shared test reporter.
##   tree: SceneTree that receives the temporary main scene.
## Side effects: instantiates the gameplay scene, checks shield-gain feedback, then frees it.
static func _test_main_encounter(check: Callable, tree: SceneTree) -> void:
	print("Main enemy encounter integration")
	var main: Node3D = MainScene.instantiate() as Node3D
	tree.root.add_child(main)
	await tree.process_frame
	var encounter: EnemyEncounter = main.get_node("EnemyEncounter") as EnemyEncounter
	var player: PlayerController = main.get_node("Player") as PlayerController
	player.set_physics_process(false)
	check.call(encounter._combat_vfx != null,
		"enemy encounter owns the shared impact and teleport VFX manager")
	var enemies: Array[GhostEnemy] = []
	for child: Node in encounter.get_children():
		var ghost_child: GhostEnemy = child as GhostEnemy
		if ghost_child != null:
			enemies.append(ghost_child)
	check.call(enemies.size() == 2, "main scene starts the first two-enemy encounter wave")
	check.call(encounter._wave_number == 0, "main encounter starts with the first authored wave")
	if not enemies.is_empty():
		var ghost: GhostEnemy = enemies[0]
		ghost.set_physics_process(false)
		ghost.configure(EnemyCatalogScript.find_by_id(&"desire"), player)
		ghost.global_position = Vector3(0.0, 0.0, -2.0)
		player.global_position = Vector3.ZERO
		var damage_events: Array[float] = []
		player.enemy_damage_received.connect(func(amount: float) -> void:
			damage_events.append(amount)
		)
		var effects_before_pull: int = int(encounter._combat_vfx.call("active_effect_count"))
		encounter._on_enemy_attack_resolved(ghost, player.global_position, Vector3.FORWARD)
		check.call(is_equal_approx(encounter._desire_slap_time_left_s, 0.32), "Desire starts its authored physics-timed follow-up")
		check.call(int(encounter._combat_vfx.call("active_effect_count")) > effects_before_pull,
			"a landed enemy pull creates a celadon status impact mark")
		encounter._physics_process(0.16)
		check.call(is_equal_approx(encounter._desire_slap_time_left_s, 0.16), "Desire follow-up advances by physics delta")
		player.global_position = Vector3(0.0, 0.0, -1.0)
		encounter._physics_process(0.16)
		check.call(damage_events.size() == 1, "Desire's delayed slap hits inside its follow-up radius")
		ghost.global_position = Vector3.ZERO
		var target_position: Vector3 = Vector3(0.0, 0.0, -4.0)
		var wall: StaticBody3D = StaticBody3D.new()
		var wall_collision: CollisionShape3D = CollisionShape3D.new()
		var wall_shape: BoxShape3D = BoxShape3D.new()
		wall_shape.size = Vector3(1.0, 2.0, 0.5)
		wall_collision.shape = wall_shape
		wall.add_child(wall_collision)
		wall.position = Vector3(0.0, 0.72, -2.0)
		main.add_child(wall)
		await tree.physics_frame
		check.call(not encounter._has_attack_line_of_sight(ghost, target_position), "level walls stop a ranged enemy attack")
		var shield_card: CardData = CardCatalog.find_by_id(&"shield")
		var effects_before_shield: int = int(encounter._combat_vfx.call("active_effect_count"))
		check.call(player.begin_card_action(shield_card), "Generate Shield starts through the player action route")
		check.call(int(encounter._combat_vfx.call("active_effect_count")) == effects_before_shield + 1,
			"successful Generate Shield creates one rising celadon ward effect")
		player.action_state_machine.absorb_damage(1.0)
		check.call(int(encounter._combat_vfx.call("active_effect_count")) == effects_before_shield + 1,
			"shield loss does not replay the shield-gain effect")
	main.queue_free()
	await tree.process_frame
