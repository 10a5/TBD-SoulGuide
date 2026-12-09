extends RefCounted
## Focused checks for the live fill math used by the status lantern HUD.

const StatusLanternsScript = preload("res://scripts/ui/status_lanterns.gd")


## Runs the fill-normalization checks through the shared test reporter.
## Args:
##   check: callable accepting a condition and its display label.
static func run(check: Callable) -> void:
	_test_normalized_fill(check)


## Checks empty, partial, full, overfilled and invalid-capacity meter values.
## Args:
##   check: shared test reporter.
static func _test_normalized_fill(check: Callable) -> void:
	print("StatusLanterns")
	check.call(is_zero_approx(StatusLanternsScript.normalized_fill(0.0, 10.0)), "empty meter has no lit cells")
	check.call(is_equal_approx(StatusLanternsScript.normalized_fill(2.5, 10.0), 0.25), "partial meter preserves its fill fraction")
	check.call(is_equal_approx(StatusLanternsScript.normalized_fill(10.0, 10.0), 1.0), "full meter fills all ten cells")
	check.call(is_equal_approx(StatusLanternsScript.normalized_fill(14.0, 10.0), 1.0), "stacked shield fills the lantern's ten-cell gauge")
	check.call(is_zero_approx(StatusLanternsScript.normalized_fill(-2.0, 10.0)), "negative meter amount draws empty")
	check.call(is_zero_approx(StatusLanternsScript.normalized_fill(5.0, 0.0)), "zero capacity draws empty")
