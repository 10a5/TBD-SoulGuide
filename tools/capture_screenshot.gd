extends SceneTree
## Renders a scene for a number of frames and saves the viewport as a PNG.
## Used for visual review of look-dev without opening the editor.
##
## Usage:
##   Godot --path . --script res://tools/capture_screenshot.gd -- \
##       <scene_path> <output_png> [frames=90] [hold=<input_action>]
## "hold" keeps an input action pressed while rendering (e.g. hold=move_right),
## which lets the capture show the walking pose and the camera follow.

# _frames_left: frames still to render before the capture.
# _output_path: absolute or user path of the PNG to write.
var _frames_left: int = 90
var _output_path: String = ""


## Parses arguments, instantiates the scene and optionally presses an action.
## Side effects: adds the scene to the root; may quit early with exit code 1.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("usage: -- <scene_path> <output_png> [frames=N] [hold=action]")
		quit(1)
		return
	var packed := load(args[0]) as PackedScene
	if packed == null:
		push_error("cannot load scene: %s" % args[0])
		quit(1)
		return
	_output_path = args[1]
	for extra in args.slice(2):
		if extra.begins_with("frames="):
			_frames_left = int(extra.trim_prefix("frames="))
		elif extra.begins_with("hold="):
			Input.action_press(extra.trim_prefix("hold="))
	root.add_child(packed.instantiate())


## Counts down rendered frames, then saves the image and quits.
## Args:
##   _delta: frame time (unused).
## Returns: false to keep the main loop running until the capture is written.
func _process(_delta: float) -> bool:
	_frames_left -= 1
	if _frames_left > 0:
		return false
	var image := root.get_texture().get_image()
	var err := image.save_png(_output_path)
	if err != OK:
		push_error("failed to save %s (error %d)" % [_output_path, err])
		quit(1)
	else:
		print("saved ", _output_path, " ", image.get_size())
		quit(0)
	return false
