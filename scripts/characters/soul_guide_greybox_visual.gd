class_name SoulGuideGreyboxVisual
extends Node3D
## Procedural secondary motion for the Soul Guide greybox model.
##
## The model has no skeleton yet, so this script layers restrained motion on the
## part pivots: idle breathing, a weighted walk bob, a forward lean, and damped
## pendulum swing for the lantern, hood tail and shoulder flap. The controller
## calls set_motion_state() every physics frame; the visual never moves the body.

## Breathing cycles per second while idle.
@export var breath_rate_hz: float = 0.7
## Vertical breathing scale amplitude (fraction of torso height).
@export var breath_amount: float = 0.015
## Footsteps per second at full walking speed.
@export var stride_rate_hz: float = 2.2
## Vertical body bob at full speed, in metres.
@export var stride_bob: float = 0.03
## Maximum forward lean at full speed, in degrees.
@export var max_lean_degrees: float = 8.0
## Pendulum stiffness of the lantern (higher = faster, tighter swing).
@export var lantern_stiffness: float = 38.0
## Pendulum damping of the lantern (higher = settles sooner).
@export var lantern_damping: float = 5.5
## Lantern swing speed (rad/s) gained per 1 m/s change in horizontal velocity.
@export var lantern_inertia: float = 0.45
## Largest lantern swing angle, in radians.
@export var lantern_max_angle: float = 0.6

@onready var _body: Node3D = $Body
@onready var _torso: Node3D = $Body/Torso
@onready var _head: Node3D = $Body/Torso/Head
@onready var _lantern_pivot: Node3D = $Body/Torso/LanternPivot
@onready var _hood_tail: Node3D = $Body/Torso/Head/HoodTail
@onready var _wrap_flap: Node3D = $Body/Torso/WrapFlap

# _speed_ratio: current horizontal speed / walking speed, smoothed (0 = still, 1 = walk, >1 burst).
# _airborne: true while the character is off the ground.
# _breath_phase / _stride_phase: oscillator phases in radians.
# _last_velocity: world velocity from the previous update, used to derive acceleration.
# _swing_angle / _swing_velocity: lantern pendulum state. x = rotation about the
#   model's local X axis (front/back swing), y = rotation about local Z (side swing).
var _speed_ratio: float = 0.0
var _airborne: bool = false
var _breath_phase: float = 0.0
var _stride_phase: float = 0.0
var _last_velocity: Vector3 = Vector3.ZERO
var _swing_angle: Vector2 = Vector2.ZERO
var _swing_velocity: Vector2 = Vector2.ZERO

# Rest transforms captured at startup so procedural offsets never accumulate.
var _torso_rest: Transform3D
var _head_rest: Transform3D
var _tail_rest: Transform3D
var _flap_rest: Transform3D


## Captures the rest pose of every animated pivot.
## Side effects: stores the transforms in the *_rest members.
func _ready() -> void:
	_torso_rest = _torso.transform
	_head_rest = _head.transform
	_tail_rest = _hood_tail.transform
	_flap_rest = _wrap_flap.transform


## Updates the motion inputs that drive the procedural animation.
## Args:
##   world_velocity: the character's current velocity in world space (m/s).
##   walk_speed: the character's base walking speed (m/s); used to normalise speed.
##   airborne: true when the character is not on the floor.
## Returns: nothing.
func set_motion_state(world_velocity: Vector3, walk_speed: float, airborne: bool) -> void:
	# horizontal_speed: ground-plane speed in m/s (vertical motion excluded).
	var horizontal_speed := Vector2(world_velocity.x, world_velocity.z).length()
	var target_ratio := horizontal_speed / maxf(walk_speed, 0.01)
	_speed_ratio = lerpf(_speed_ratio, target_ratio, 0.25)
	_airborne = airborne
	_update_lantern_drive(world_velocity)


## Advances the oscillators and applies the pose every rendered frame.
## Args:
##   delta: frame time in seconds.
## Side effects: rewrites the transforms of Body, Torso, Head, HoodTail and WrapFlap,
## and integrates the lantern pendulum.
func _process(delta: float) -> void:
	# moving_weight: 0 when still, 1 at walking speed or faster.
	var moving_weight := clampf(_speed_ratio, 0.0, 1.0)
	_breath_phase = wrapf(_breath_phase + TAU * breath_rate_hz * delta, 0.0, TAU)
	if not _airborne:
		_stride_phase = wrapf(_stride_phase + TAU * stride_rate_hz * maxf(_speed_ratio, 0.0) * delta, 0.0, TAU)

	# bob: abs(sin) gives one lift per footstep; suppressed while airborne.
	var bob := absf(sin(_stride_phase)) * stride_bob * moving_weight
	if _airborne:
		bob = 0.0
	_body.position.y = bob

	# Breathing fades out while walking so the two rhythms never fight.
	var breath := sin(_breath_phase) * breath_amount * (1.0 - moving_weight)
	var lean := deg_to_rad(max_lean_degrees) * moving_weight
	if _airborne:
		lean *= 0.4
	_torso.transform = _torso_rest * Transform3D(Basis(Vector3.RIGHT, -lean), Vector3.ZERO)
	_torso.scale = Vector3(1.0, 1.0 + breath, 1.0)

	# The head counter-tilts slightly against the lean, keeping the gaze level.
	var head_tilt := lean * 0.5 + sin(_breath_phase + 0.6) * 0.02 * (1.0 - moving_weight)
	_head.transform = _head_rest * Transform3D(Basis(Vector3.RIGHT, head_tilt), Vector3.ZERO)

	_integrate_lantern(delta)

	# Cloth follows the lantern swing at reduced strength for gentle secondary motion.
	var cloth_swing := _swing_angle * 0.6
	_hood_tail.transform = _tail_rest * Transform3D(Basis.from_euler(Vector3(cloth_swing.x, 0.0, cloth_swing.y)), Vector3.ZERO)
	_wrap_flap.transform = _flap_rest * Transform3D(Basis.from_euler(Vector3(cloth_swing.x * 0.8 + lean * 0.5, 0.0, cloth_swing.y * 0.5)), Vector3.ZERO)


## Converts the change in velocity into a push on the lantern pendulum.
## Args:
##   world_velocity: current world-space velocity (m/s).
## Side effects: adds to _swing_velocity and stores _last_velocity.
func _update_lantern_drive(world_velocity: Vector3) -> void:
	var physics_delta := 1.0 / float(Engine.physics_ticks_per_second)
	# local_accel: acceleration expressed in the model's frame (x = right, z = back).
	var world_accel := (world_velocity - _last_velocity) / physics_delta
	_last_velocity = world_velocity
	var local_accel := global_transform.basis.inverse() * world_accel
	# Pendulum bottom lags behind acceleration: accelerating forward (-Z) needs a
	# negative X rotation (bottom toward +Z); accelerating right (+X) needs a
	# negative Z rotation (bottom toward -X).
	_swing_velocity.x += local_accel.z * lantern_inertia * physics_delta
	_swing_velocity.y += -local_accel.x * lantern_inertia * physics_delta


## Integrates the damped lantern pendulum and applies its rotation.
## Args:
##   delta: frame time in seconds.
## Side effects: updates _swing_angle/_swing_velocity and the LanternPivot rotation.
func _integrate_lantern(delta: float) -> void:
	# A small idle sway keeps the lantern alive when the character stands still.
	var idle_sway := Vector2(sin(_breath_phase * 0.5) * 0.03, sin(_breath_phase * 0.5 + 1.3) * 0.02)
	var target := idle_sway
	# Semi-implicit Euler: update velocity from spring + damping, then angle.
	var spring_accel := -(_swing_angle - target) * lantern_stiffness - _swing_velocity * lantern_damping
	_swing_velocity += spring_accel * delta
	_swing_angle += _swing_velocity * delta
	_swing_angle = _swing_angle.clamp(Vector2(-lantern_max_angle, -lantern_max_angle), Vector2(lantern_max_angle, lantern_max_angle))
	# The lantern hangs from its pivot, so it stays upright against the torso lean.
	var lean_compensation := deg_to_rad(max_lean_degrees) * clampf(_speed_ratio, 0.0, 1.0)
	_lantern_pivot.rotation = Vector3(_swing_angle.x + lean_compensation, 0.0, _swing_angle.y)
