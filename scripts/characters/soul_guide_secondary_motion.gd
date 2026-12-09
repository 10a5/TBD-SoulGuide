class_name SoulGuideSecondaryMotion
extends SkeletonModifier3D
## Procedural secondary motion layered on top of the Soul Guide's animation clips.
##
## Runs after the AnimationTree has posed the skeleton. The lantern hangs plumb from
## the pole tip and swings as a damped pendulum driven by the tip's world-space
## acceleration, so pole swings, rolls and walking all move it without per-clip keys.
## Cloth helpers (hood tail, wrap flap, pot cord) follow the same swing at lower strength.
## Presentation only: never moves the character body.

## Bone the pendulum rotates; its rest axis toward `lantern_tip_bone` is the hanging axis.
@export var lantern_bone: StringName = &"lantern"
## Child bone whose head marks the bottom of the lantern (defines the hanging axis).
@export var lantern_tip_bone: StringName = &"lantern_tassel"
## Pendulum stiffness (1/s^2). Higher = faster, tighter swing.
@export var lantern_stiffness: float = 38.0
## Pendulum damping (1/s). Higher = settles sooner.
@export var lantern_damping: float = 5.5
## Swing gained per unit of pole-tip acceleration (rad/s^2 per m/s^2). Higher = swings further.
@export var lantern_inertia: float = 0.45
## Largest swing angle (rad).
@export var lantern_max_angle: float = 0.6
## Idle sway amplitude (rad) and rate (Hz) that keeps a still lantern alive.
@export var idle_sway_angle: float = 0.03
@export var idle_sway_rate_hz: float = 0.35
## Cloth helpers and the share of the lantern swing each follows (0..1, higher = follows more).
@export var follower_bones: Dictionary = {&"hood_tail": 0.6, &"wrap_flap": 0.5, &"pot_cord": 0.4}

# _pendulum: lantern swing state.
# _axis_local: hanging axis in the lantern bone's local frame (unit vector).
# _prev_pivot / _prev_velocity: pole-tip world position (m) and velocity (m/s) last step.
# _history: number of valid previous samples (acceleration needs two).
# _sway_phase: idle sway oscillator phase (rad).
var _pendulum: PendulumSpring = PendulumSpring.new()
var _axis_local: Vector3 = Vector3.DOWN
var _prev_pivot: Vector3 = Vector3.ZERO
var _prev_velocity: Vector3 = Vector3.ZERO
var _history: int = 0
var _sway_phase: float = 0.0


## Copies the exported tuning into the pendulum and reads the lantern's hanging axis.
## Side effects: configures _pendulum and _axis_local.
func _ready() -> void:
	_pendulum.stiffness = lantern_stiffness
	_pendulum.damping = lantern_damping
	_pendulum.inertia = lantern_inertia
	_pendulum.max_angle = lantern_max_angle
	_cache_axis()


## Re-reads the hanging axis when the skeleton changes.
## Args:
##   _old_skeleton / _new_skeleton: previous and new parent skeletons.
func _skeleton_changed(_old_skeleton: Skeleton3D, _new_skeleton: Skeleton3D) -> void:
	_cache_axis()
	_history = 0


## Returns: the current lantern swing angle (rad), for tests and debugging.
func get_swing_angle() -> Vector2:
	return _pendulum.angle


## Integrates the pendulum and rewrites the lantern and follower bone poses.
## Args:
##   delta: frame time (s).
## Side effects: sets global poses of the lantern and follower bones on the skeleton.
func _process_modification_with_delta(delta: float) -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null or delta <= 0.0:
		return
	var lantern: int = skeleton.find_bone(lantern_bone)
	if lantern < 0:
		return
	var pose: Transform3D = skeleton.get_bone_global_pose(lantern)
	var to_world: Transform3D = skeleton.global_transform
	# pivot: pole tip in world space (m); accel: its horizontal acceleration (m/s^2).
	var pivot: Vector3 = to_world * pose.origin
	var accel := Vector2.ZERO
	if _history >= 1:
		var velocity: Vector3 = (pivot - _prev_pivot) / delta
		if _history >= 2:
			var a3: Vector3 = (velocity - _prev_velocity) / delta
			accel = Vector2(a3.x, a3.z)
		_prev_velocity = velocity
	_prev_pivot = pivot
	_history = mini(_history + 1, 2)

	_sway_phase = wrapf(_sway_phase + TAU * idle_sway_rate_hz * delta, 0.0, TAU)
	var sway := Vector2(sin(_sway_phase), sin(_sway_phase + 1.3) * 0.7) * idle_sway_angle
	_pendulum.step(delta, accel, sway)

	# hang_skel: wanted hanging direction in skeleton space; down_skel: plumb direction.
	var to_skel: Basis = to_world.basis.orthonormalized().inverse()
	var hang_skel: Vector3 = (to_skel * _pendulum.hang_direction()).normalized()
	var down_skel: Vector3 = (to_skel * Vector3.DOWN).normalized()
	var current: Vector3 = (pose.basis * _axis_local).normalized()
	var turn := Quaternion(current, hang_skel) if not current.is_equal_approx(hang_skel) else Quaternion.IDENTITY
	skeleton.set_bone_global_pose(lantern, Transform3D(Basis(turn) * pose.basis, pose.origin))

	var swing := Quaternion(down_skel, hang_skel) if not down_skel.is_equal_approx(hang_skel) else Quaternion.IDENTITY
	for bone_name: StringName in follower_bones:
		var bone: int = skeleton.find_bone(bone_name)
		if bone < 0:
			continue
		var share: float = follower_bones[bone_name]
		var follower: Transform3D = skeleton.get_bone_global_pose(bone)
		var offset: Quaternion = Quaternion.IDENTITY.slerp(swing, share)
		skeleton.set_bone_global_pose(bone, Transform3D(Basis(offset) * follower.basis, follower.origin))


## Reads the lantern's hanging axis (head -> tip head) from the rest pose.
## Side effects: sets _axis_local; keeps the default when the bones are missing.
func _cache_axis() -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null:
		return
	var lantern: int = skeleton.find_bone(lantern_bone)
	var tip: int = skeleton.find_bone(lantern_tip_bone)
	if lantern < 0 or tip < 0:
		push_error("SoulGuideSecondaryMotion: bones %s / %s not found" % [lantern_bone, lantern_tip_bone])
		return
	var rest: Transform3D = skeleton.get_bone_global_rest(lantern)
	var tip_rest: Transform3D = skeleton.get_bone_global_rest(tip)
	_axis_local = (rest.basis.inverse() * (tip_rest.origin - rest.origin)).normalized()
