extends SceneTree
## Headless unit tests for the movement foundation.
## Usage: Godot --headless --path . --script res://tests/run_tests.gd
## Exit code 0 when every check passes, 1 otherwise.

const BurstAbilityScript = preload("res://scripts/player/burst_ability.gd")
const PlayerControllerScript = preload("res://scripts/player/player_controller.gd")
const PhaseOneTests = preload("res://tests/phase1_tests.gd")
const ActionStateMachineTests = preload("res://tests/action_state_machine_tests.gd")
const SoulGuideRigTests = preload("res://tests/soul_guide_rig_tests.gd")
const StatusLanternTests = preload("res://tests/status_lantern_tests.gd")
const EnemyTests = preload("res://tests/enemy_tests.gd")

# _failures: number of failed checks so far.
var _failures: int = 0


## Runs all test groups and quits with the aggregated result.
## Side effects: awaits each test group and exits with the aggregated process status.
func _initialize() -> void:
	_test_burst_ability()
	_test_camera_relative_direction()
	_test_player_scene_loads()
	_test_card_art()
	await PhaseOneTests.run(Callable(self, "_check"))
	await StatusLanternTests.run(Callable(self, "_check"))
	await ActionStateMachineTests.run(Callable(self, "_check"), self)
	await SoulGuideRigTests.run(Callable(self, "_check"), self)
	await EnemyTests.run(Callable(self, "_check"), self)
	print("TESTS %s (%d failure(s))" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)


## Records one check.
## Args:
##   condition: the asserted condition.
##   label: human-readable name printed with the result.
## Side effects: prints the result and increments _failures on failure.
func _check(condition: bool, label: String) -> void:
	print(("  ok   " if condition else "  FAIL ") + label)
	if not condition:
		_failures += 1


## Burst: 1.8x for 3 s, 8 s cooldown measured from activation.
func _test_burst_ability() -> void:
	print("BurstAbility")
	var burst = BurstAbilityScript.new()
	_check(is_equal_approx(burst.current_multiplier(), 1.0), "inactive multiplier is 1.0")
	_check(burst.try_activate(), "first activation succeeds")
	_check(is_equal_approx(burst.current_multiplier(), 1.8), "active multiplier is 1.8")
	_check(not burst.try_activate(), "re-activation while cooling down fails")
	burst.tick(2.9)
	_check(burst.is_active(), "still active at 2.9 s")
	burst.tick(0.2)
	_check(not burst.is_active(), "inactive after 3.1 s")
	_check(is_equal_approx(burst.cooldown_remaining(), 4.9), "cooldown 4.9 s left at 3.1 s")
	burst.tick(4.8)
	_check(not burst.try_activate(), "not ready at 7.9 s")
	burst.tick(0.2)
	_check(burst.try_activate(), "ready again at 8.1 s")
	burst.tick(100.0)
	_check(burst.cooldown_remaining() == 0.0, "timers clamp at zero")


## Movement input is mapped relative to the fixed camera.
func _test_camera_relative_direction() -> void:
	print("compute_move_direction")
	# Game camera: pitched down 50 degrees, no yaw.
	var cam := Basis.from_euler(Vector3(deg_to_rad(-50.0), 0.0, 0.0))
	var fwd: Vector3 = PlayerControllerScript.compute_move_direction(Vector2(0, 1), cam)
	_check(fwd.is_equal_approx(Vector3(0, 0, -1)), "W moves toward -Z (up the screen): %s" % fwd)
	var right: Vector3 = PlayerControllerScript.compute_move_direction(Vector2(1, 0), cam)
	_check(right.is_equal_approx(Vector3(1, 0, 0)), "D moves toward +X: %s" % right)
	var diag: Vector3 = PlayerControllerScript.compute_move_direction(Vector2(1, 1).normalized(), cam)
	_check(is_equal_approx(diag.length(), 1.0) and is_zero_approx(diag.y), "diagonal stays unit length on the ground")
	_check(PlayerControllerScript.compute_move_direction(Vector2.ZERO, cam) == Vector3.ZERO, "no input gives zero")
	# A yawed camera rotates the mapping with it.
	var yawed := Basis.from_euler(Vector3(deg_to_rad(-50.0), deg_to_rad(90.0), 0.0))
	var yfwd: Vector3 = PlayerControllerScript.compute_move_direction(Vector2(0, 1), yawed)
	_check(yfwd.is_equal_approx(Vector3(-1, 0, 0)), "yawed camera: W moves toward -X: %s" % yfwd)
	# Straight-down camera falls back to the camera's up vector.
	var top := Basis.from_euler(Vector3(deg_to_rad(-90.0), 0.0, 0.0))
	var tfwd: Vector3 = PlayerControllerScript.compute_move_direction(Vector2(0, 1), top)
	_check(tfwd.is_equal_approx(Vector3(0, 0, -1)), "top-down camera: W still moves toward -Z: %s" % tfwd)


## The player scene instantiates with its model, shadow and collision.
func _test_player_scene_loads() -> void:
	print("player.tscn")
	var packed := load("res://scenes/player/player.tscn") as PackedScene
	_check(packed != null, "scene loads")
	if packed == null:
		return
	var player := packed.instantiate()
	_check(player.get_node_or_null("SoulGuideModel/Rig/Armature/Skeleton3D/LanternAttach/LanternLight") != null, "model has lantern light")
	_check(player.get_node_or_null("SoulGuideModel/Rig/Armature/Skeleton3D/Thread") != null, "model has cinnabar wrist knot")
	_check(player.get_node_or_null("SoulGuideModel/Rig/Armature/Skeleton3D/Pot") != null, "model has copper pot")
	_check(player.get_node_or_null("ContactShadow") != null, "player has contact shadow")
	player.free()


## Every card in the catalogue has imported artwork at the authored 2:3 size,
## and the card back and rare/upgraded overlay exist.
func _test_card_art() -> void:
	print("card art")
	# paths: one artwork per catalogue card, then the shared back and overlay.
	var paths: Array[String] = []
	for card: CardData in CardCatalog.all_cards():
		paths.append("res://assets/cards/card_%s.png" % card.card_id)
	_check(paths.size() == 14, "catalogue has 13 report cards and Cursor Blink to illustrate")
	paths.append("res://assets/cards/card_back.png")
	paths.append("res://assets/cards/card_overlay_rare.png")
	for path in paths:
		var texture := load(path) as Texture2D
		_check(texture != null, "%s loads" % path.get_file())
		if texture != null:
			_check(texture.get_size() == Vector2(600, 900), "%s is 600x900: %s" % [path.get_file(), texture.get_size()])
	var gallery := (load("res://scenes/debug/card_gallery.tscn") as PackedScene).instantiate()
	_check(gallery != null, "card gallery scene instantiates")
	if gallery != null:
		gallery.free()
