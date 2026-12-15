extends SceneTree
## Import the original four-up plate to a tight, transparent in-game atlas.
## Run from the Godot project with --headless --script res://tools/hd2d/bake_portraits.gd
const SIDE := 120
const SOURCE := "res://../../05_Art/ArtSource/HD2D/05-dialogue.png"
const ATLAS := "res://art/hd2d/ui/dialogue.png"


func _initialize() -> void:
	var input := Image.load_from_file(ProjectSettings.globalize_path(SOURCE))
	if not input or input.get_size() != Vector2i(1254, 1254):
		push_error("Expected the 1254 px village portrait plate.")
		quit(1)
		return
	input.convert(Image.FORMAT_RGBA8)
	var sheet := Image.create_empty(SIDE * 2, SIDE * 2, false, Image.FORMAT_RGBA8)
	for i: int in 4:
		var cell := Vector2i(i % 2, i / 2)
		var head := input.get_region(Rect2i(cell * 627, Vector2i(627, 627)))
		head.fix_alpha_edges()
		head.resize(SIDE, SIDE, Image.INTERPOLATE_TRILINEAR)
		# A hard pixel silhouette lets the illuminated faces hold up over dark UI.
		for y: int in SIDE:
			for x: int in SIDE:
				var c := head.get_pixel(x,y)
				head.set_pixel(x,y,Color(c,1.0) if c.a > .45 else Color.TRANSPARENT)
		sheet.blit_rect(head, Rect2i(0, 0, SIDE, SIDE), cell * SIDE)
	var err := sheet.save_png(ProjectSettings.globalize_path(ATLAS))
	print("DIALOGUE_ATLAS ", sheet.get_size(), " ", error_string(err))
	quit(0 if err == OK else 1)
