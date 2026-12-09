class_name EnemyIdleMotion
extends RefCounted
## Defines emotion-specific accessory pivots for rigid enemy meshes.


class Channel extends RefCounted:
	## Child node names grouped under this motion pivot.
	var pivot_name: StringName = &""
	var part_names: Array[StringName] = []
	## Pivot origin in the imported model's local coordinates (m).
	var pivot_origin: Vector3 = Vector3.ZERO
	## Local pivot axis and authored oscillation values (rad, cycles/s, rad).
	var rotation_axis: Vector3 = Vector3.FORWARD
	var amplitude_rad: float = 0.0
	var frequency_hz: float = 0.0
	var phase_rad: float = 0.0


	## Stores one accessory group and its gentle idle motion.
	## Args:
	##   selected_pivot_name: stable runtime node name for this pivot.
	##   selected_part_names: model mesh nodes attached to this pivot.
	##   selected_pivot_origin: hinge point in model-local metres.
	##   selected_rotation_axis: local unit axis around which the parts sway.
	##   selected_amplitude_rad: maximum angular offset in radians.
	##   selected_frequency_hz: oscillation cycles per second.
	##   selected_phase_rad: starting phase offset in radians.
	func _init(
		selected_pivot_name: StringName,
		selected_part_names: Array[StringName],
		selected_pivot_origin: Vector3,
		selected_rotation_axis: Vector3,
		selected_amplitude_rad: float,
		selected_frequency_hz: float,
		selected_phase_rad: float = 0.0
	) -> void:
		pivot_name = selected_pivot_name
		part_names = selected_part_names.duplicate()
		pivot_origin = selected_pivot_origin
		rotation_axis = (
			selected_rotation_axis.normalized()
			if not selected_rotation_axis.is_zero_approx()
			else Vector3.FORWARD
		)
		amplitude_rad = maxf(selected_amplitude_rad, 0.0)
		frequency_hz = maxf(selected_frequency_hz, 0.0)
		phase_rad = selected_phase_rad


const PROFILE_DATA: Dictionary = {
	&"sorrow": [
		{
			"pivot_name": &"SorrowTearPendulum",
			"part_names": [&"SorrowTearDrop", &"SorrowTearTrail", &"SorrowTearBasin", &"SorrowBasinWater"],
			"pivot_origin": Vector3(0.49, 1.18, 0.0),
			"rotation_axis": Vector3.FORWARD,
			"amplitude_rad": 0.075,
			"frequency_hz": 0.42,
			"phase_rad": 0.3,
		},
		{
			"pivot_name": &"SorrowHoodSway",
			"part_names": [&"SorrowDroopHood"],
			"pivot_origin": Vector3(-0.20, 1.76, 0.0),
			"rotation_axis": Vector3.FORWARD,
			"amplitude_rad": 0.028,
			"frequency_hz": 0.22,
		},
	],
	&"envy": [
		{
			"pivot_name": &"EnvySplitCrest",
			"part_names": [&"EnvyCrestL", &"EnvyCrestR"],
			"pivot_origin": Vector3(0.0, 1.94, 0.0),
			"rotation_axis": Vector3.FORWARD,
			"amplitude_rad": 0.045,
			"frequency_hz": 0.38,
			"phase_rad": 0.8,
		},
		{
			"pivot_name": &"EnvyJadeEyeFlick",
			"part_names": [&"EnvyJadeEye", &"EnvyEyeCore"],
			"pivot_origin": Vector3(0.50, 1.14, 0.0),
			"rotation_axis": Vector3.UP,
			"amplitude_rad": 0.075,
			"frequency_hz": 0.72,
			"phase_rad": 1.2,
		},
	],
	&"wrath": [
		{
			"pivot_name": &"WrathBrokenBrowQuiver",
			"part_names": [&"WrathBrokenBrowL", &"WrathBrokenBrowR"],
			"pivot_origin": Vector3(0.0, 1.92, 0.0),
			"rotation_axis": Vector3.FORWARD,
			"amplitude_rad": 0.024,
			"frequency_hz": 1.0,
			"phase_rad": 0.6,
		},
		{
			"pivot_name": &"WrathCenserRattle",
			"part_names": [&"WrathCenserBody", &"WrathCenserFoot", &"WrathCenserCrack"],
			"pivot_origin": Vector3(0.50, 1.08, 0.0),
			"rotation_axis": Vector3.FORWARD,
			"amplitude_rad": 0.07,
			"frequency_hz": 0.68,
			"phase_rad": 1.7,
		},
	],
	&"fear": [
		{
			"pivot_name": &"FearPaperEarFlick",
			"part_names": [&"FearPaperEarL", &"FearPaperEarR"],
			"pivot_origin": Vector3(0.0, 1.88, 0.0),
			"rotation_axis": Vector3.FORWARD,
			"amplitude_rad": 0.065,
			"frequency_hz": 1.08,
			"phase_rad": 2.0,
		},
		{
			"pivot_name": &"FearHollowBellSwing",
			"part_names": [&"FearBellHandle", &"FearHollowBell", &"FearBellLip"],
			"pivot_origin": Vector3(0.50, 1.20, 0.0),
			"rotation_axis": Vector3.FORWARD,
			"amplitude_rad": 0.095,
			"frequency_hz": 0.78,
			"phase_rad": 0.8,
		},
	],
	&"greed": [
		{
			"pivot_name": &"GreedCoinSway0",
			"part_names": [&"GreedCoin0"],
			"pivot_origin": Vector3(-0.45, 1.08, 0.0),
			"rotation_axis": Vector3.FORWARD,
			"amplitude_rad": 0.095,
			"frequency_hz": 0.46,
		},
		{
			"pivot_name": &"GreedCoinSway1",
			"part_names": [&"GreedCoin1"],
			"pivot_origin": Vector3(0.50, 1.13, 0.0),
			"rotation_axis": Vector3.FORWARD,
			"amplitude_rad": 0.11,
			"frequency_hz": 0.53,
			"phase_rad": 2.1,
		},
		{
			"pivot_name": &"GreedCoinSway2",
			"part_names": [&"GreedCoin2"],
			"pivot_origin": Vector3(0.50, 0.82, 0.0),
			"rotation_axis": Vector3.FORWARD,
			"amplitude_rad": 0.13,
			"frequency_hz": 0.61,
			"phase_rad": 4.2,
		},
	],
	&"shame": [
		{
			"pivot_name": &"ShameVeilBreath",
			"part_names": [&"ShameFoldedVeil", &"ShameVeilEdgeL", &"ShameVeilEdgeR"],
			"pivot_origin": Vector3(0.0, 1.58, 0.0),
			"rotation_axis": Vector3.FORWARD,
			"amplitude_rad": 0.032,
			"frequency_hz": 0.34,
			"phase_rad": 0.5,
		},
		{
			"pivot_name": &"ShamePaperMirrorTilt",
			"part_names": [&"ShamePaperMirror", &"ShameMirrorCrack"],
			"pivot_origin": Vector3(0.49, 0.94, 0.0),
			"rotation_axis": Vector3.UP,
			"amplitude_rad": 0.075,
			"frequency_hz": 0.49,
			"phase_rad": 1.4,
		},
	],
	&"pride": [
		{
			"pivot_name": &"PrideFanBreath",
			"part_names": [&"PrideFanRibL", &"PrideFanRibR", &"PrideFanCloth"],
			"pivot_origin": Vector3(0.44, 0.76, 0.0),
			"rotation_axis": Vector3.UP,
			"amplitude_rad": 0.065,
			"frequency_hz": 0.24,
			"phase_rad": 0.4,
		},
		{
			"pivot_name": &"PrideHeadPoise",
			"part_names": [&"PrideHead", &"PrideFaceFold"],
			"pivot_origin": Vector3(0.0, 1.58, 0.0),
			"rotation_axis": Vector3.RIGHT,
			"amplitude_rad": 0.018,
			"frequency_hz": 0.2,
			"phase_rad": 1.5,
		},
	],
	&"loneliness": [
		{
			"pivot_name": &"LonelinessLanternPendulum",
			"part_names": [&"LonelinessLanternHandle", &"LonelinessEmptyLantern", &"LonelinessTetherLine"],
			"pivot_origin": Vector3(0.49, 1.12, 0.0),
			"rotation_axis": Vector3.FORWARD,
			"amplitude_rad": 0.12,
			"frequency_hz": 0.42,
		},
		{
			"pivot_name": &"LonelinessTasselSway",
			"part_names": [&"LonelinessSingleTassel", &"LonelinessTasselWeight"],
			"pivot_origin": Vector3(0.14, 1.88, 0.0),
			"rotation_axis": Vector3.FORWARD,
			"amplitude_rad": 0.09,
			"frequency_hz": 0.57,
			"phase_rad": 1.1,
		},
	],
	&"desire": [
		{
			"pivot_name": &"DesireRibbonOrbit",
			"part_names": [&"DesireOpenRibbonCrown"],
			"pivot_origin": Vector3(0.0, 1.84, 0.0),
			"rotation_axis": Vector3.UP,
			"amplitude_rad": 0.035,
			"frequency_hz": 0.32,
			"phase_rad": 0.5,
		},
		{
			"pivot_name": &"DesireThreadKnotTug",
			"part_names": [&"DesireCinnabarThread", &"DesireThreadKnot"],
			"pivot_origin": Vector3(0.55, 0.99, 0.0),
			"rotation_axis": Vector3.FORWARD,
			"amplitude_rad": 0.075,
			"frequency_hz": 0.7,
			"phase_rad": 2.4,
		},
	],
	&"numbness": [
		{
			"pivot_name": &"NumbnessPorcelainDrift",
			"part_names": [&"NumbnessPorcelainWeight", &"NumbnessWeightSeam"],
			"pivot_origin": Vector3(0.51, 0.86, 0.0),
			"rotation_axis": Vector3.FORWARD,
			"amplitude_rad": 0.042,
			"frequency_hz": 0.16,
			"phase_rad": 0.5,
		},
		{
			"pivot_name": &"NumbnessSealStillness",
			"part_names": [&"NumbnessSealedCap", &"NumbnessSealBand"],
			"pivot_origin": Vector3(0.0, 1.78, 0.0),
			"rotation_axis": Vector3.FORWARD,
			"amplitude_rad": 0.012,
			"frequency_hz": 0.13,
			"phase_rad": 1.3,
		},
	],
}


## Creates the typed idle-motion channels for one authored emotion ghost.
## Args:
##   enemy_id: stable emotion identifier from EnemyData.
## Returns: independent channels describing the ghost's accessory pivots.
static func profile_for(enemy_id: StringName) -> Array[Channel]:
	var channels: Array[Channel] = []
	var raw_profile: Variant = PROFILE_DATA.get(enemy_id, [])
	if not raw_profile is Array:
		return channels
	for raw_channel: Variant in raw_profile:
		if not raw_channel is Dictionary:
			continue
		var channel_data: Dictionary = raw_channel
		var part_names: Array[StringName] = []
		for raw_part_name: Variant in channel_data.get("part_names", []):
			part_names.append(StringName(raw_part_name))
		channels.append(
			Channel.new(
				StringName(channel_data.get("pivot_name", &"")),
				part_names,
				channel_data.get("pivot_origin", Vector3.ZERO),
				channel_data.get("rotation_axis", Vector3.FORWARD),
				float(channel_data.get("amplitude_rad", 0.0)),
				float(channel_data.get("frequency_hz", 0.0)),
				float(channel_data.get("phase_rad", 0.0))
			)
		)
	return channels


## Samples one smooth local rotation at the requested time and state weight.
## Args:
##   channel: authored accessory motion values.
##   elapsed_s: running enemy presentation time in seconds.
##   motion_weight: blended influence from zero to one.
## Returns: a local angular offset in radians.
static func sample_angle(channel: Channel, elapsed_s: float, motion_weight: float) -> float:
	if channel == null:
		return 0.0
	var phase: float = TAU * channel.frequency_hz * elapsed_s + channel.phase_rad
	return sin(phase) * channel.amplitude_rad * clampf(motion_weight, 0.0, 1.0)
