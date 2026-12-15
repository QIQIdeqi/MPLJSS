extends "res://tools/hd2d/alchemy/bake_workbench.gd"
## See 05_Art/ArtSource/HD2D/Runes. Use the same color and opacity rules as the forge.


func _initialize() -> void:
	var project := ProjectSettings.globalize_path("res://")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--runes-root="):
			project = arg.trim_prefix("--runes-root=").replace("\\", "/")
	var src := project.path_join("../../05_Art/ArtSource/HD2D/Runes").simplify_path()
	_dst = project.path_join("art/hd2d/runes")
	if DirAccess.make_dir_recursive_absolute(_dst) != OK:
		push_error("Cannot write to " + _dst)
		quit(1)
		return
	var first := Image.load_from_file(src.path_join("general.png"))
	var second := Image.load_from_file(src.path_join("special.png"))
	var bolt := Image.load_from_file(src.path_join("bolt.png"))
	for input in [first, second, bolt]:
		if not input or input.is_empty() or (input != bolt and input.get_size() != Vector2i(1254, 1254)):
			push_error("Missing or incompatible rune source")
			quit(1)
			return
		input.convert(Image.FORMAT_RGBA8)
	var atlas := Image.create_empty(4 * TOOL.x, 8 * TOOL.y, false, Image.FORMAT_RGBA8)
	var top := _cut(first, [0, 315, 628, 932, 1254], [0, 315, 626, 925], TOOL)
	# The horizontal arrow of Pierce extends beyond the first column.
	var middle := _cut(first, [0, 328, 628, 932, 1254], [925, 1254], TOOL)
	var bottom := _cut(second, [0, 315, 620, 929, 1254], [0, 315, 626, 945, 1254], TOOL)
	atlas.blit_rect(top, Rect2i(Vector2i.ZERO, top.get_size()), Vector2i.ZERO)
	atlas.blit_rect(middle, Rect2i(Vector2i.ZERO, middle.get_size()), Vector2i(0, 3 * TOOL.y))
	atlas.blit_rect(bottom, Rect2i(Vector2i.ZERO, bottom.get_size()), Vector2i(0, 4 * TOOL.y))
	if not _errors:
		_save(atlas, "runes")
		_save(_sprite(bolt, TOOL), "bolt")
	print("HD2D_RUNES_BAKE errors=", _errors)
	quit(1 if _errors else 0)
