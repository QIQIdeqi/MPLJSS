extends SceneTree
## See 05_Art/ArtSource/HD2D/Alchemy/README.md. Godot 4.7.2, no editor state needed.

const ICON := Vector2i(32, 32)
const TOOL := Vector2i(48, 48)
const TRAY := Vector2i(56, 44)
var _dst: String
var _errors := 0


func _initialize() -> void:
	var project := ProjectSettings.globalize_path("res://")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--alchemy-root="):
			project = arg.trim_prefix("--alchemy-root=").replace("\\", "/")
	var src := project.path_join("../../05_Art/ArtSource/HD2D/Alchemy").simplify_path()
	_dst = project.path_join("art/hd2d/alchemy")
	var materials := Image.load_from_file(src.path_join("ingredients.png"))
	var tools := Image.load_from_file(src.path_join("instruments.png"))
	var bench := Image.load_from_file(src.path_join("bench.png"))
	var pot := Image.load_from_file(project.path_join("art/hd2d/ui/cauldron.png"))
	for sheet in [materials, tools, pot, bench]:
		if not sheet or sheet.is_empty():
			push_error("Workbench source not found")
			quit(1)
			return
		sheet.convert(Image.FORMAT_RGBA8)
	if DirAccess.make_dir_recursive_absolute(_dst) != OK:
		push_error("Cannot write to " + _dst)
		quit(1)
		return
	var icons := _cut(materials, [0, 314, 626, 940, 1254], [0, 313, 625, 944, 1254], ICON)
	# The weighing pan extends a little further right than the other rows.
	var items := _cut(tools, [0, 391, 722, 1074, 1448], [0, 360, 700, 1086], TOOL)
	var trays := Image.create_empty(TRAY.x * 4, TRAY.y * 4, false, Image.FORMAT_RGBA8)
	var pan := items.get_region(Rect2i(0, TOOL.y, TOOL.x, TOOL.y))
	for i in 16:
		var index := Vector2i(i % 4, i / 4)
		var pos := TRAY * index
		# The front lip remains in front of each ingredient.
		trays.blit_rect(pan, Rect2i(0, 12, 48, 26), pos + Vector2i(4, 18))
		trays.blend_rect(icons, Rect2i(ICON * index, ICON), pos + Vector2i(12, 2))
		trays.blend_rect(pan, Rect2i(0, 26, 48, 8), pos + Vector2i(4, 32))
	bench.resize(320, 146, Image.INTERPOLATE_LANCZOS)
	_posterize(bench)
	_save(icons, "ingredients")
	_save(items, "instruments")
	_save(trays, "trays")
	_save(_sprite(pot, Vector2i(112, 112)), "furnace")
	_save(bench, "bench")
	print("HD2D_WORKBENCH_BAKE errors=", _errors)
	quit(1 if _errors else 0)


func _cut(source: Image, xs: Array, ys: Array, cell: Vector2i) -> Image:
	var sheet := Image.create_empty(cell.x * (xs.size() - 1), cell.y * (ys.size() - 1), false, Image.FORMAT_RGBA8)
	for row in ys.size() - 1:
		for col in xs.size() - 1:
			var area := Rect2i(xs[col], ys[row], xs[col + 1] - xs[col], ys[row + 1] - ys[row])
			var sprite := _sprite(source.get_region(area), cell)
			sheet.blit_rect(sprite, Rect2i(Vector2i.ZERO, cell), Vector2i(col, row) * cell)
	return sheet


func _sprite(image: Image, cell: Vector2i) -> Image:
	var sprite := Image.create_empty(cell.x, cell.y, false, Image.FORMAT_RGBA8)
	# The source's low-opacity ambient fringe must not influence the anchor.
	var pixels := image.get_data()
	for i in range(3, pixels.size(), 4):
		if pixels[i] < 138:
			pixels[i] = 0
	image.set_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8, pixels)
	var region := image.get_used_rect()
	if not region.has_area():
		_errors += 1
		push_error("Empty workbench cell")
		return sprite
	var cut := image.get_region(region)
	var factor := float(cell.x - 3) / maxi(cut.get_width(), cut.get_height())
	var extent := Vector2i((Vector2(cut.get_size()) * factor).round())
	cut.resize(extent.x, extent.y, Image.INTERPOLATE_LANCZOS)
	_posterize(cut)
	sprite.blit_rect(cut, Rect2i(Vector2i.ZERO, extent), (cell - extent) / 2)
	return sprite


func _posterize(image: Image) -> void:
	# Resolve antialiasing offline. Each 5-bit step expands back to sRGB.
	for y in image.get_height():
		for x in image.get_width():
			var p := image.get_pixel(x, y)
			if p.a < 0.50:
				image.set_pixel(x, y, Color.TRANSPARENT)
				continue
			image.set_pixel(x, y, Color(roundf(p.r * 31.0) / 31.0,
				roundf(p.g * 31.0) / 31.0, roundf(p.b * 31.0) / 31.0))


func _save(image: Image, name: String) -> void:
	if image.save_png(_dst.path_join(name + ".png")) != OK:
		_errors += 1
		push_error("Could not save " + name)
