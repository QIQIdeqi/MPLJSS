extends SceneTree
## Run after tests/hd2d_regions_frames.gd with the same HD_FRAMES directory.
## Bake the real, HUD-free 3D view. Neither the level catalog nor terrain textures change.

const OUT := "res://art/hd2d/regions/previews"
const VIEWS := {
	"greyford_01": ["greyford_01", Rect2i(0, 20, 1280, 640)],
	"trade_road_02": ["trade_road_02", Rect2i(0, 12, 1280, 640)],
	"manor_03": ["manor_03_boss-low", Rect2i(80, 0, 1120, 560)],
	"pilgrimage_04": ["pilgrimage_04", Rect2i(0, 26, 1280, 640)],
	"capital_05": ["capital_05-verge", Rect2i(0, 12, 1280, 640)],
	"greyford_wilds": ["wilds-bridge-x-pinch", Rect2i(120, 100, 1040, 520)],
}

func _initialize() -> void:
	var frames := OS.get_environment("HD_FRAMES")
	var world := frames.path_join("world")
	if frames.is_empty() or not DirAccess.dir_exists_absolute(world):
		push_error("HD_FRAMES must contain a world/ folder from hd2d_regions_frames.gd.")
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT)) != OK:
		push_error("Cannot create " + OUT)
		quit(1)
		return
	for id in VIEWS:
		var source := world.path_join(String(VIEWS[id][0]) + ".png")
		var capture := Image.load_from_file(source)
		var rect: Rect2i = VIEWS[id][1]
		if capture == null or capture.get_size() != Vector2i(1280, 720) or not Rect2i(Vector2i.ZERO, capture.get_size()).encloses(rect):
			push_error("Expected a 1280x720 world capture at " + source)
			quit(1)
			return
		var art := capture.get_region(rect)
		art.convert(Image.FORMAT_RGB8)
		art.resize(960, 480, Image.INTERPOLATE_LANCZOS)
		if art.save_png(OUT.path_join("%s.png" % id)) != OK:
			push_error("Cannot save preview for " + id)
			quit(1)
			return
	print("Saved %d destination previews from %s" % [VIEWS.size(), world])
	# Audit the full set without shipping the proof sheets.
	var sheet := Image.create_empty(1280, 720, false, Image.FORMAT_RGB8)
	var index := 0
	var files := DirAccess.get_files_at(world)
	files.sort()
	for filename in files:
		if filename.get_extension() != "png":
			continue
		var shot := Image.load_from_file(world.path_join(filename))
		if shot == null:
			continue
		shot.convert(Image.FORMAT_RGB8)
		shot.resize(320, 180, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(shot, Rect2i(0, 0, 320, 180), Vector2i(index % 4, floori(index / 4.0) % 4) * Vector2i(320, 180))
		index += 1
		if index % 16 == 0:
			sheet.save_png(frames.path_join("contact-%d.png" % floori((index - 1) / 16.0)))
			sheet.fill(Color.BLACK)
	if index % 16 != 0:
		sheet.save_png(frames.path_join("contact-%d.png" % floori(index / 16.0)))
	quit()
