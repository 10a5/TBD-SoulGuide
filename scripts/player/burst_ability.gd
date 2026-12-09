class_name BurstAbility
extends RefCounted
## Deck-independent mobility ability bound to Q (see gameplay report):
## a 3-second burst of 1.8x movement speed with an 8-second cooldown.
## The cooldown starts when the burst is activated, so the next burst becomes
## available 5 seconds after the current one ends.

## Movement speed multiplier while the burst is active.
var speed_multiplier: float = 1.8
## Burst duration in seconds.
var duration: float = 3.0
## Cooldown in seconds, measured from activation.
var cooldown: float = 8.0

# _active_left: seconds of burst remaining (0 = inactive).
# _cooldown_left: seconds until the burst can be activated again (0 = ready).
var _active_left: float = 0.0
var _cooldown_left: float = 0.0


## Starts the burst if it is off cooldown.
## Returns: true if the burst started, false if it was still cooling down.
## Side effects: resets the active and cooldown timers on success.
func try_activate() -> bool:
	if _cooldown_left > 0.0:
		return false
	_active_left = duration
	_cooldown_left = cooldown
	return true


## Advances both timers.
## Args:
##   delta: elapsed time in seconds.
## Side effects: decreases the timers, clamping at zero.
func tick(delta: float) -> void:
	_active_left = maxf(_active_left - delta, 0.0)
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)


## Returns: true while the burst is active.
func is_active() -> bool:
	return _active_left > 0.0


## Returns: the multiplier to apply to movement speed right now (1.0 when inactive).
func current_multiplier() -> float:
	return speed_multiplier if is_active() else 1.0


## Returns: seconds until the burst is ready again (0 when ready); intended for the HUD.
func cooldown_remaining() -> float:
	return _cooldown_left
