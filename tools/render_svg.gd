extends SceneTree
## Rasterises every SVG in a source folder to PNG with Godot's own SVG renderer
## (ThorVG), so the PNGs match what the engine would draw from the same SVG.
##
## Usage:
##   Godot --headless --path . --script res://tools/render_svg.gd -- \
##       <source_dir> <output_dir> [scale=2.0]
## Exit code 0 when every file was written, 1 otherwise.


## Reads the arguments, renders each *.svg and quits with the result.
## Side effects: writes <output_dir>/<name>.png for every <source_dir>/<name>.svg.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("usage: -- <source_dir> <output_dir> [scale=N]")
		quit(1)
		return
	# source_dir / output_dir: absolute or res:// folders.
	# render_scale: SVG user units -> pixels multiplier.
	var source_dir: String = args[0]
	var output_dir: String = args[1]
	var render_scale := 2.0
	for extra in args.slice(2):
		if extra.begins_with("scale="):
			render_scale = float(extra.trim_prefix("scale="))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_dir))
	var files := DirAccess.get_files_at(source_dir)
	# failures: files that could not be parsed or written.
	var failures := 0
	var written := 0
	for file_name in files:
		if not file_name.ends_with(".svg"):
			continue
		var svg := FileAccess.get_file_as_string(source_dir.path_join(file_name))
		var image := Image.new()
		var err := image.load_svg_from_string(svg, render_scale)
		if err != OK:
			push_error("cannot rasterise %s (error %d)" % [file_name, err])
			failures += 1
			continue
		var out_path := output_dir.path_join(file_name.get_basename() + ".png")
		err = image.save_png(out_path)
		if err != OK:
			push_error("cannot write %s (error %d)" % [out_path, err])
			failures += 1
			continue
		written += 1
		print("rendered %s %s" % [out_path, image.get_size()])
	print("RENDER %d written, %d failed" % [written, failures])
	quit(0 if failures == 0 else 1)
