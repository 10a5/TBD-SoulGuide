class_name PendulumSpring
extends RefCounted
## Damped two-axis pendulum used for the hanging lantern (small-angle model).
##
## angle.x tilts the hanging direction toward world +X, angle.y toward world +Z (rad).
## The bob lags behind the pivot's horizontal acceleration, then springs back to `target`.

## Spring stiffness toward the target angle (1/s^2). Higher = faster, tighter swing.
var stiffness: float = 38.0
## Velocity damping (1/s). Higher = settles sooner.
var damping: float = 5.5
## Angular acceleration per unit of pivot acceleration (rad/s^2 per m/s^2). Higher = swings further.
var inertia: float = 0.45
## Largest swing angle on each axis (rad).
var max_angle: float = 0.6
## Pivot accelerations above this are clamped (m/s^2), so teleports and clip cuts don't kick it.
var max_drive: float = 60.0

# angle: current tilt (rad); velocity: angular velocity (rad/s).
var angle: Vector2 = Vector2.ZERO
var velocity: Vector2 = Vector2.ZERO


## Advances the pendulum by one step (semi-implicit Euler).
## Args:
##   delta: step length (s); non-positive steps do nothing.
##   pivot_accel: horizontal acceleration of the pivot in world space, (x, z) in m/s^2.
##   target: resting tilt the spring pulls toward (rad), e.g. a small idle sway.
## Side effects: updates angle and velocity; angle is clamped to +-max_angle and the
##   velocity component pushing past the clamp is cleared.
func step(delta: float, pivot_accel: Vector2, target: Vector2 = Vector2.ZERO) -> void:
	if delta <= 0.0:
		return
	var drive: Vector2 = pivot_accel.limit_length(max_drive)
	var accel: Vector2 = -(angle - target) * stiffness - velocity * damping - drive * inertia
	velocity += accel * delta
	angle += velocity * delta
	for axis in 2:
		if absf(angle[axis]) > max_angle:
			angle[axis] = signf(angle[axis]) * max_angle
			if signf(velocity[axis]) == signf(angle[axis]):
				velocity[axis] = 0.0


## Returns: the unit hanging direction in world space for the current angle
##   (straight down when the angle is zero).
func hang_direction() -> Vector3:
	return Vector3(sin(angle.x), -1.0, sin(angle.y)).normalized()
