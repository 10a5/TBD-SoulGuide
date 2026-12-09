extends Node3D
## Debug sheet: lays out Soul Guide models frozen at chosen moments of their clips.
##
## Rows are clips, columns are phases. A phase is a fraction of the clip length
## (0..1), or -1 for the clip's contact frame (SoulGuideClipLibrary). For review
## captures the defaults can be overridden with environment variables:
##   POSE_SHEET_CLIPS="roll,pot_slam"   POSE_SHEET_PHASES="0,0.3,-1,0.8"
##   POSE_SHEET_ZOOM=3.0 (orthographic camera size, m)   POSE_SHEET_FACING=90 (model yaw, deg)
##   POSE_SHEET_PITCH=-5 (camera pitch, deg; the game camera is -50)

## Model scene to instance per cell.
@export var model_scene: PackedScene
## Clips to show, one row each.
@export var clips: Array[StringName] = []
## Phases to show, one column each (fraction of length, or -1 = contact frame).
@export var phases: Array[float] = [-1.0]
## Distance between cells (m).
@export var spacing: Vector2 = Vector2(1.3, 1.6)
## Columns per row when only one phase is shown (wraps the clip list).
@export var wrap_columns: int = 7
## Model yaw in degrees (180 = facing the camera).
@export var facing_degrees: float = 180.0


## Reads overrides, then builds the grid.
## Side effects: instances models and labels as children.
func _ready() -> void:
	var env_clips: String = OS.get_environment("POSE_SHEET_CLIPS")
	if env_clips != "":
		clips.clear()
		for c in env_clips.split(","):
			clips.append(StringName(c.strip_edges()))
	var env_phases: String = OS.get_environment("POSE_SHEET_PHASES")
	if env_phases != "":
		phases.clear()
		for p in env_phases.split(","):
			phases.append(float(p))
	if OS.get_environment("POSE_SHEET_FACING") != "":
		facing_degrees = float(OS.get_environment("POSE_SHEET_FACING"))
	var camera := get_node_or_null("Camera3D") as Camera3D
	if camera != null and OS.get_environment("POSE_SHEET_ZOOM") != "":
		camera.size = float(OS.get_environment("POSE_SHEET_ZOOM"))
	if camera != null and OS.get_environment("POSE_SHEET_PITCH") != "":
		var pitch: float = deg_to_rad(float(OS.get_environment("POSE_SHEET_PITCH")))
		camera.rotation = Vector3(pitch, 0.0, 0.0)
		# Keep the camera 20 m back along its view axis from a point 0.6 m above the floor.
		camera.position = Vector3(0.0, 0.6, 0.0) + camera.basis.z * 20.0
	# cells: (clip, phase) pairs in reading order.
	var cells: Array = []
	for clip in clips:
		for phase in phases:
			cells.append([clip, phase])
	var columns: int = phases.size() if phases.size() > 1 else wrap_columns
	var rows: int = ceili(float(cells.size()) / float(columns))
	for i in cells.size():
		var col: int = i % columns
		var row: int = i / columns
		var origin := Vector3((col - (columns - 1) * 0.5) * spacing.x, 0.0, (row - (rows - 1) * 0.5) * spacing.y)
		_add_cell(cells[i][0], cells[i][1], origin)


## Instances one frozen model with a label.
## Args:
##   clip: clip name; phase: fraction of the clip (or -1 = contact); origin: cell position (m).
## Side effects: adds the model and a Label3D; stops the model's AnimationTree after it is ready.
func _add_cell(clip: StringName, phase: float, origin: Vector3) -> void:
	var model: Node3D = model_scene.instantiate()
	model.position = origin
	model.rotation_degrees = Vector3(0.0, facing_degrees, 0.0)
	add_child(model)
	var tree := model.get_node("Rig/AnimationTree") as AnimationTree
	var player := model.get_node("Rig/AnimationPlayer") as AnimationPlayer
	tree.active = false
	var length: float = player.get_animation(clip).length
	var t: float = SoulGuideClipLibrary.contact_s(clip) if phase < 0.0 else phase * length
	player.play(clip)
	player.seek(clampf(t, 0.0, length), true)
	player.pause()
	var label := Label3D.new()
	label.text = "%s %s" % [clip, "contact" if phase < 0.0 else "%.2f" % phase]
	label.font_size = 24
	label.pixel_size = 0.004
	label.modulate = Color(0.91, 0.867, 0.78)
	label.outline_modulate = Color(0.2, 0.153, 0.137)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = origin + Vector3(0.0, 0.0, 0.5)
	add_child(label)
