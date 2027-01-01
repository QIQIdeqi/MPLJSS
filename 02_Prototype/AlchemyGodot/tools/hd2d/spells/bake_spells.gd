extends "res://tools/hd2d/alchemy/bake_workbench.gd"
## Reuse the workbench's alpha, pixel grid and color quantization.
## See 05_Art/ArtSource/HD2D/Spells/README.md for layout and source provenance.

# The archived 4×3 sheets predate the live five-column potion catalogue.
# Always preserve the source format, even when the HUD icon grid changes.
const FAMILIES := ["star", "tide", "crystal", "aether"]
const GRID := Vector2i(4, 3)
const CELL := Vector2i(48, 48)


func _initialize() -> void:
	var project := ProjectSettings.globalize_path("res://")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--spells-root="):
			project = arg.trim_prefix("--spells-root=").replace("\\", "/")
	var src := project.path_join("../../05_Art/ArtSource/HD2D/Spells").simplify_path()
	_dst = project.path_join("art/hd2d/spells")
	if DirAccess.make_dir_recursive_absolute(_dst) != OK:
		push_error("Cannot write to " + _dst)
		quit(1)
		return
	var size := GRID * CELL
	var atlas := Image.create_empty(size.x, size.y * FAMILIES.size(), false, Image.FORMAT_RGBA8)
	for school in FAMILIES.size():
		var family: String = FAMILIES[school]
		var source := Image.load_from_file(src.path_join(family + ".png"))
		if not source or source.get_size() != Vector2i(1448, 1086):
			push_error("Missing or incompatible sheet for " + family)
			quit(1)
			return
		source.convert(Image.FORMAT_RGBA8)
		# The fire moth extends beyond the first 362 px column.
		var xs := [0, 379, 732, 1060, 1448] if family == "star" else [0, 367, 713, 1076, 1448]
		var ys := [0, 362, 709, 1086]
		# Preserve the charcoal folds and obsidian facets at 28 px on dark UI.
		if family == "star":
			_lift_midtones(source, Rect2i(xs[1], ys[1], xs[2] - xs[1], ys[2] - ys[1]), Color(0.36, 0.25, 0.11, 0))
		elif family == "crystal":
			_lift_midtones(source, Rect2i(xs[3], ys[1], xs[4] - xs[3], ys[2] - ys[1]), Color(0.14, 0.18, 0.25, 0))
		var strip := _cut(source, xs, ys, CELL)
		atlas.blit_rect(strip, Rect2i(Vector2i.ZERO, size), Vector2i(0, school * size.y))
	if not _errors:
		_save(atlas, "spells")
	print("HD2D_SPELLS_BAKE errors=", _errors)
	quit(1 if _errors else 0)


func _lift_midtones(source: Image, area: Rect2i, tint: Color) -> void:
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var p := source.get_pixel(x, y)
			var level := p.get_luminance()
			var weight := smoothstep(0.065, 0.32, level) * (1.0 - smoothstep(0.56, 0.92, level))
			source.set_pixel(x, y, (p + tint * weight).clamp())
