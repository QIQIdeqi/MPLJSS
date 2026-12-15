extends SceneTree
## Keep the large original outside the export. Use Godot's texture filtering
## for both the boot image and the matching native-size taskbar artwork.
const SOURCE := "res://../../05_Art/ArtSource/HD2D/06-rose-flask.png"
const DEST := "res://art/hd2d/ui/emblem.png"


func _initialize() -> void:
	var plate := Image.load_from_file(ProjectSettings.globalize_path(SOURCE))
	if not plate or plate.get_width() != plate.get_height():
		push_error("Expected a square rose flask plate.")
		quit(1)
		return
	plate.convert(Image.FORMAT_RGBA8)
	plate.fix_alpha_edges()
	plate.resize(192, 192, Image.INTERPOLATE_TRILINEAR)
	var err := plate.save_png(ProjectSettings.globalize_path(DEST))
	print("EMBLEM ", plate.get_size(), " ", error_string(err))
	quit(int(err != OK))
