class_name CameraRig
extends Node3D
## Fixed-angle orthographic follow camera (Visual Style Guide: top-down view with
## a mild three-quarter elevation). The rig's origin follows the target on the
## ground plane; the child Camera3D keeps a constant pitch and distance, so the
## view never rotates and camera-relative input stays stable.

## Node the camera follows (normally the player).
@export var target: Node3D
## Follow smoothing rate (1/s). Higher values track the target more tightly.
@export var follow_rate: float = 6.0
## Vertical follow weight: 0 ignores jumps (calmer image), 1 tracks height fully.
@export var vertical_follow: float = 0.25


## Snaps the rig to the target so the first frame is already framed.
## Side effects: sets global_position.
func _ready() -> void:
	if target:
		global_position = _desired_position()


## Smoothly moves the rig toward the target.
## Args:
##   delta: frame time in seconds.
## Side effects: changes global_position.
func _process(delta: float) -> void:
	if target == null:
		return
	# weight: frame-rate independent exponential smoothing factor in [0, 1].
	var weight := 1.0 - exp(-follow_rate * delta)
	global_position = global_position.lerp(_desired_position(), weight)


## Returns: the point the rig should sit on, i.e. the target's ground position
##   with only part of its jump height applied.
func _desired_position() -> Vector3:
	var p := target.global_position
	return Vector3(p.x, p.y * vertical_follow, p.z)
