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
	var bolt := Image.load_from_file(src.path_join("bolt.png"))
	if not bolt or bolt.is_empty():
		push_error("Missing magic bolt source")
		quit(1)
		return
	bolt.convert(Image.FORMAT_RGBA8)
	_save(_sprite(bolt, TOOL), "bolt")
	print("HD2D_RUNES_BAKE errors=", _errors)
	quit(1 if _errors else 0)
