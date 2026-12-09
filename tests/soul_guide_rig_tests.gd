extends RefCounted
## Checks for the skeletal Soul Guide: clip rules, pendulum, imported clips, scene paths
## and the layered playback driven by card actions.

const Library = preload("res://scripts/characters/soul_guide_clip_library.gd")
const PendulumScript = preload("res://scripts/characters/pendulum_spring.gd")
const MODEL_SCENE: String = "res://scenes/characters/soul_guide_rigged.tscn"
# TICK_S: one physics tick at the default 60 Hz; report timings must match within it.
const TICK_S: float = 1.0 / 60.0
const BONES: Array[String] = [
	"root", "pelvis", "spine", "chest", "neck", "head", "hood_tail", "hood_edge", "wrap_flap",
	"upper_arm.R", "lower_arm.R", "hand.R", "lantern_pole", "lantern", "lantern_tassel",
	"upper_arm.L", "lower_arm.L", "hand.L", "thread", "thigh.L", "shin.L", "foot.L",
	"thigh.R", "shin.R", "foot.R", "hem_front", "hem_back", "hem_L", "hem_R", "pot_cord", "pot",
]


## Runs every rig test group.
## Args:
##   check: shared reporter (condition, label).
##   tree: active SceneTree for the scene-based checks.
## Side effects: instances and frees temporary models.
static func run(check: Callable, tree: SceneTree) -> void:
	_test_card_clip_rules(check)
	_test_locomotion_rules(check)
	_test_pendulum(check)
	_test_imported_clips(check)
	await _test_model_scene(check, tree)
	await _test_layered_playback(check, tree)


## Every card has a clip, and each anchored clip's contact lands on the report timing.
static func _test_card_clip_rules(check: Callable) -> void:
	print("SoulGuideClipLibrary card clips")
	var cards: Array[CardData] = CardCatalog.all_cards()
	check.call(cards.size() == 14, "13 report cards plus Cursor Blink to present")
	for card in cards:
		var clip: StringName = Library.clip_for_card(card.card_id, true)
		check.call(Library.CLIPS.has(clip), "%s maps to a known clip (%s)" % [card.card_id, clip])
		var anchor: float = Library.gameplay_anchor_s(card, clip)
		if anchor <= 0.0:
			check.call(is_equal_approx(Library.playback_speed(clip, anchor), 1.0), "%s plays at authored speed" % clip)
			continue
		var contact_at: float = Library.contact_s(clip) / Library.playback_speed(clip, anchor)
		check.call(absf(contact_at - anchor) <= TICK_S, "%s contact at %.3f s matches %.3f s" % [clip, contact_at, anchor])
	var roll: CardData = CardCatalog.find_by_id(&"roll")
	check.call(is_equal_approx(Library.gameplay_anchor_s(roll, &"roll"), 0.44), "roll anchors to the report 0.44 s")
	var dive: CardData = CardCatalog.find_by_id(&"dive_slash")
	check.call(Library.clip_for_card(&"dive_slash", false) == &"dive_fall", "airborne Dive Slash skips the hop")
	check.call(is_equal_approx(Library.gameplay_anchor_s(dive, &"dive_hop"), 0.16), "dive hop anchors to startup 0.16 s")
	check.call(Library.gameplay_anchor_s(dive, &"dive_fall") == 0.0, "dive fall has no fixed timing")
	check.call(Library.gameplay_anchor_s(null, &"roll") == 0.0, "missing card gives no anchor")
	check.call(Library.clip_for_card(&"unknown", true) == &"", "unknown card has no clip")
	check.call(is_equal_approx(Library.playback_speed(&"roll", 0.001), Library.MAX_SPEED), "speed clamps at MAX_SPEED")
	check.call(is_equal_approx(Library.playback_speed(&"roll", 100.0), Library.MIN_SPEED), "speed clamps at MIN_SPEED")
	for id: StringName in [&"punch", &"slash", &"sweep", &"shot", &"shield"]:
		var c: StringName = Library.clip_for_card(id, true)
		check.call(Library.layer_of(c) == Library.Layer.UPPER, "%s (%s) plays over locomotion" % [id, c])
	for id: StringName in [&"roll", &"front_kick", &"charged_slash", &"dash_slash", &"jet_jump", &"airborne_slash", &"dive_slash", &"blink", &"cursor_blink"]:
		var c: StringName = Library.clip_for_card(id, true)
		check.call(Library.layer_of(c) == Library.Layer.FULL, "%s (%s) is a full-body clip" % [id, c])


## Locomotion choice, walk speed and landing / yield rules, including boundaries.
static func _test_locomotion_rules(check: Callable) -> void:
	print("SoulGuideClipLibrary locomotion")
	check.call(Library.locomotion_for(false, 0.0, 0.0) == &"idle", "still on the ground is idle")
	check.call(Library.locomotion_for(false, 0.0, Library.MOVING_RATIO) == &"idle", "ratio at the threshold stays idle")
	check.call(Library.locomotion_for(false, 0.0, 0.11) == &"walk", "ratio above the threshold walks")
	check.call(Library.locomotion_for(true, Library.RISE_SPEED_MPS + 0.01, 1.0) == &"jump_rise", "rising airborne")
	check.call(Library.locomotion_for(true, Library.RISE_SPEED_MPS, 1.0) == &"jump_fall", "apex counts as falling")
	check.call(Library.locomotion_for(true, -5.0, 0.0) == &"jump_fall", "falling airborne")
	check.call(is_equal_approx(Library.walk_speed_scale(1.8), 1.8), "burst walks 1.8x faster")
	check.call(is_equal_approx(Library.walk_speed_scale(0.1), 0.5), "slow drift clamps to 0.5x")
	check.call(Library.should_play_land(&""), "plain landing plays land")
	check.call(Library.should_play_land(&"jet_jump"), "landing after Jet Jump plays land")
	check.call(not Library.should_play_land(&"dive_fall"), "dive landing uses dive_land instead")
	check.call(not Library.should_play_land(&"roll"), "landing never interrupts a roll")
	check.call(not Library.should_yield_to_movement(0.25), "standing still keeps the recovery")
	check.call(Library.should_yield_to_movement(0.5), "moving fades the recovery out")


## Pendulum lags behind acceleration, clamps, ignores empty steps and settles.
static func _test_pendulum(check: Callable) -> void:
	print("PendulumSpring")
	var p: PendulumSpring = PendulumScript.new()
	p.step(TICK_S, Vector2.ZERO)
	check.call(p.angle == Vector2.ZERO, "no drive keeps the lantern still")
	check.call(p.hang_direction().is_equal_approx(Vector3.DOWN), "zero angle hangs straight down")
	p.step(0.0, Vector2(50.0, 0.0))
	check.call(p.angle == Vector2.ZERO and p.velocity == Vector2.ZERO, "zero delta does nothing")
	for i in 6:
		p.step(TICK_S, Vector2(20.0, 0.0))
	check.call(p.angle.x < 0.0 and is_zero_approx(p.angle.y), "accelerating toward +X swings the lantern toward -X")
	var a: PendulumSpring = PendulumScript.new()
	var b: PendulumSpring = PendulumScript.new()
	a.step(TICK_S, Vector2(0.0, 60.0))
	b.step(TICK_S, Vector2(0.0, 6000.0))
	check.call(a.angle.is_equal_approx(b.angle), "drive above max_drive is clamped")
	var c: PendulumSpring = PendulumScript.new()
	for i in 240:
		c.step(TICK_S, Vector2(5000.0, 0.0))
	check.call(absf(c.angle.x) <= c.max_angle + 1e-6, "swing never exceeds max_angle (%.3f)" % c.angle.x)
	for i in 600:
		c.step(TICK_S, Vector2.ZERO)
	check.call(c.angle.length() < 0.01, "swing settles after 10 s (%.4f rad)" % c.angle.length())


## The imported .glb contains every clip at the authored length and loop mode.
static func _test_imported_clips(check: Callable) -> void:
	print("soul_guide.glb clips")
	var packed := load("res://assets/models/soul_guide/soul_guide.glb") as PackedScene
	check.call(packed != null, "glb loads")
	if packed == null:
		return
	var scene: Node = packed.instantiate()
	var player := scene.get_node_or_null("AnimationPlayer") as AnimationPlayer
	check.call(player != null, "glb has an AnimationPlayer")
	if player != null:
		for clip: StringName in Library.CLIPS:
			var anim: Animation = player.get_animation(clip) if player.has_animation(clip) else null
			check.call(anim != null, "clip %s exists" % clip)
			if anim == null:
				continue
			check.call(absf(anim.length - Library.length_s(clip)) <= TICK_S * 0.5,
					"%s length %.3f s matches the table" % [clip, anim.length])
			var should_loop: bool = Library.layer_of(clip) == Library.Layer.LOCOMOTION or clip == &"dive_fall"
			check.call((anim.loop_mode != Animation.LOOP_NONE) == should_loop, "%s loop mode" % clip)
	scene.free()


## Scene contract: node paths, bones, project materials, lantern light and plumb lantern.
static func _test_model_scene(check: Callable, tree: SceneTree) -> void:
	print("soul_guide_rigged.tscn")
	var model: Node3D = (load(MODEL_SCENE) as PackedScene).instantiate()
	tree.root.add_child(model)
	await tree.process_frame
	var skeleton := model.get_node_or_null("Rig/Armature/Skeleton3D") as Skeleton3D
	check.call(skeleton != null, "model has Rig/Armature/Skeleton3D")
	if skeleton == null:
		model.queue_free()
		return
	for bone in BONES:
		check.call(skeleton.find_bone(bone) >= 0, "bone %s exists" % bone)
	for path in ["Rig/AnimationTree", "Rig/AnimationPlayer", "Rig/Armature/Skeleton3D/SecondaryMotion",
			"Rig/Armature/Skeleton3D/LanternAttach/LanternLight", "Rig/Armature/Skeleton3D/Thread",
			"Rig/Armature/Skeleton3D/Pot", "Rig/Armature/Skeleton3D/Lantern", "Rig/Armature/Skeleton3D/Hood"]:
		check.call(model.get_node_or_null(path) != null, "node %s exists" % path)
	var only_project_materials: bool = true
	for mesh: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", false, false):
		for i in mesh.mesh.get_surface_count():
			var mat: Material = mesh.get_active_material(i)
			if not (mat is ShaderMaterial) or not mat.resource_path.begins_with("res://materials/"):
				only_project_materials = false
				print("    %s surface %d uses %s" % [mesh.name, i, mat])
	check.call(only_project_materials, "every surface uses a project paper-toon material")
	# The light sits in the paper body, 0.24 m below the pole tip at rest (model space).
	var light := model.get_node("Rig/Armature/Skeleton3D/LanternAttach/LanternLight") as Node3D
	var light_local: Vector3 = model.global_transform.affine_inverse() * light.global_position
	check.call(light_local.distance_to(Vector3(0.30, 0.64, -0.536)) < 0.06, "lantern light inside the lantern body: %s" % light_local)

	# Freeze the strike's raised frame: the pole points up, yet the lantern must hang plumb.
	var anim_tree := model.get_node("Rig/AnimationTree") as AnimationTree
	var player := model.get_node("Rig/AnimationPlayer") as AnimationPlayer
	anim_tree.active = false
	player.play(&"pole_strike")
	player.seek(0.0, true)
	player.pause()
	# Headless frames are short, so wait real time for the pendulum to settle after the pose snap.
	await tree.create_timer(2.5).timeout
	# The attachment follows the modified lantern bone; its +Y is the bone's hanging axis
	# (child bone poses read outside the modifier pass are stale, so don't use the tassel).
	var attach := model.get_node("Rig/Armature/Skeleton3D/LanternAttach") as Node3D
	var hang: Vector3 = attach.global_basis.y.normalized()
	check.call(hang.angle_to(Vector3.DOWN) < 0.1, "lantern hangs plumb under a raised pole (%.3f rad)" % hang.angle_to(Vector3.DOWN))
	var lantern: Transform3D = skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("lantern"))
	var pole_tip_local: Vector3 = model.global_transform.affine_inverse() * lantern.origin
	check.call(pole_tip_local.y > 0.9, "pole_strike raises the pole tip above the head line: %s" % pole_tip_local)
	model.queue_free()
	await tree.process_frame


## Card actions drive the right layers: roll + inserted attack, shield cast, dive chain, yield.
static func _test_layered_playback(check: Callable, tree: SceneTree) -> void:
	print("SoulGuideVisual layered playback")
	var model: SoulGuideVisual = (load(MODEL_SCENE) as PackedScene).instantiate()
	tree.root.add_child(model)
	await tree.process_frame
	var skeleton := model.get_node("Rig/Armature/Skeleton3D") as Skeleton3D
	model.set_motion_state(Vector3.ZERO, 4.5, false)
	check.call(model.get_locomotion_clip() == &"idle", "starts idle")
	model.set_motion_state(Vector3(4.5, 0.0, 0.0), 4.5, false)
	for i in 10:
		model.set_motion_state(Vector3(4.5, 0.0, 0.0), 4.5, false)
	check.call(model.get_locomotion_clip() == &"walk", "walking speed switches to walk")
	model.set_motion_state(Vector3(0.0, 5.6, 0.0), 4.5, true)
	check.call(model.get_locomotion_clip() == &"jump_rise", "take-off switches to jump_rise")
	model.set_motion_state(Vector3.ZERO, 4.5, false)
	check.call(model.get_full_clip() == &"land", "touchdown plays land")

	model.play_card_action(CardCatalog.find_by_id(&"roll"))
	check.call(model.get_full_clip() == &"roll", "Roll card plays roll")
	model.play_card_action(CardCatalog.find_by_id(&"punch"))
	check.call(model.get_full_clip() == &"roll" and model.get_upper_clip() == &"thread_flick",
			"attack inserted into the roll plays on the upper layer over the roll")
	await tree.create_timer(0.6).timeout
	check.call(model.get_full_clip() == &"" and model.get_upper_clip() == &"", "roll and insert finish on their own")

	for i in 60:
		model.set_motion_state(Vector3.ZERO, 4.5, false)
	await tree.create_timer(0.3).timeout
	check.call(model.get_locomotion_clip() == &"idle", "stopping returns to idle")
	var thigh: int = skeleton.find_bone("thigh.L")
	var arm: int = skeleton.find_bone("upper_arm.R")
	var thigh_before: Quaternion = skeleton.get_bone_pose_rotation(thigh)
	var arm_before: Quaternion = skeleton.get_bone_pose_rotation(arm)
	model.play_card_action(CardCatalog.find_by_id(&"shield"))
	await tree.create_timer(0.2).timeout
	check.call(model.get_upper_clip() == &"cast_ward", "Shield plays the cast_ward spell")
	check.call(skeleton.get_bone_pose_rotation(arm).angle_to(arm_before) > 0.8, "cast raises the lantern arm")
	var thigh_delta: float = skeleton.get_bone_pose_rotation(thigh).angle_to(thigh_before)
	check.call(thigh_delta < 0.05, "cast leaves the legs to locomotion (%.3f rad)" % thigh_delta)
	await tree.create_timer(0.6).timeout

	model.play_card_action(CardCatalog.find_by_id(&"dive_slash"))
	check.call(model.get_full_clip() == &"dive_hop", "grounded Dive Slash starts with the hop")
	await tree.create_timer(0.3).timeout
	check.call(model.get_full_clip() == &"dive_fall", "hop chains into the looping dive_fall")
	await tree.create_timer(0.5).timeout
	check.call(model.get_full_clip() == &"dive_fall", "dive_fall holds until landing")
	model.finish_card_action(&"dive_slash")
	check.call(model.get_full_clip() == &"dive_land", "dive landing plays dive_land")

	model.play_card_action(CardCatalog.find_by_id(&"front_kick"))
	model.finish_card_action(&"front_kick")
	check.call(model.get_full_clip() == &"lantern_whirl", "recovery keeps playing while still")
	for i in 12:
		model.set_motion_state(Vector3(4.5, 0.0, 0.0), 4.5, false)
	# process_frame fires before nodes run _process, so wait two frames.
	await tree.process_frame
	await tree.process_frame
	check.call(model.get_full_clip() == &"", "moving after the lock fades the recovery out")
	model.queue_free()
	await tree.process_frame
