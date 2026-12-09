class_name EnergyPool
extends RefCounted
## Tracks card energy and regenerates it continuously.

signal changed(current_energy: float, maximum_energy: float)

const DEFAULT_MAX_ENERGY: float = 10.0
const DEFAULT_REGEN_PER_SECOND: float = 2.0
const ENERGY_EPSILON: float = 0.00001

var current_energy: float
var max_energy: float
var regen_per_second: float


## Creates an energy pool with report-default capacity and regeneration.
## Args:
##   initial_energy: initial value, clamped to the configured maximum.
##   maximum_energy: capacity in energy points.
##   regeneration_per_second: regenerated energy points per second.
func _init(
	initial_energy: float = DEFAULT_MAX_ENERGY,
	maximum_energy: float = DEFAULT_MAX_ENERGY,
	regeneration_per_second: float = DEFAULT_REGEN_PER_SECOND
) -> void:
	max_energy = maxf(0.0, maximum_energy)
	regen_per_second = maxf(0.0, regeneration_per_second)
	current_energy = clampf(initial_energy, 0.0, max_energy)


## Checks whether a nonnegative cost can be paid right now.
## Args:
##   amount: requested energy points.
## Returns: true when the current pool covers the amount.
func can_spend(amount: float) -> bool:
	return amount >= 0.0 and current_energy + ENERGY_EPSILON >= amount


## Spends energy only when the full requested amount is available.
## Args:
##   amount: energy points to spend.
## Returns: true when spending succeeds, otherwise false with no state change.
## Side effects: updates current_energy and emits changed on success.
func try_spend(amount: float) -> bool:
	if not can_spend(amount):
		return false
	current_energy = maxf(0.0, current_energy - amount)
	changed.emit(current_energy, max_energy)
	return true


## Regenerates energy in proportion to elapsed time.
## Args:
##   delta: elapsed time in seconds.
## Side effects: clamps energy at capacity and emits changed when it increases.
func tick(delta: float) -> void:
	if delta <= 0.0 or current_energy >= max_energy:
		return
	var previous_energy: float = current_energy
	current_energy = minf(max_energy, current_energy + regen_per_second * delta)
	if not is_equal_approx(previous_energy, current_energy):
		changed.emit(current_energy, max_energy)


## Restores energy up to the configured capacity.
## Args:
##   amount: energy points to restore; negative values are ignored.
## Side effects: emits changed only when the current value changes.
func restore(amount: float) -> void:
	if amount <= 0.0:
		return
	var previous_energy: float = current_energy
	current_energy = minf(max_energy, current_energy + amount)
	if not is_equal_approx(previous_energy, current_energy):
		changed.emit(current_energy, max_energy)
