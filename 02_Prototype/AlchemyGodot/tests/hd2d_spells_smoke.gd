extends SceneTree
## Run with -- --migration-test. Add --spell-proof=<path.png> for a contact sheet.
## Isolated, stocked profile. Test every unknown and known recipe in the V0.3 furnace.

const ICONS := preload("res://scripts/hd2d/spell_icons.gd")
const CATALOG := ICONS.CATALOG
const DATA := preload("res://data/skills/skill_data.gd")
const FORGE := preload("res://scripts/alchemy/quality_workshop.gd")
const STORE := preload("res://scripts/run/profile_store.gd")
const UI := preload("res://scenes/workbench_ui.tscn")
var _checks := 0
var _errors := 0
var _proof: Image
var _path := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not "--migration-test" in args:
		push_error("Use -- --migration-test")
		quit(2)
		return
	for arg in args:
		if arg.begins_with("--spell-proof="):
			_path = arg.trim_prefix("--spell-proof=").replace("\\", "/")
	_run.call_deferred()


func _check(valid: bool, label: String) -> void:
	_checks += 1
	if not valid:
		_errors += 1
		push_error("HD2D_SPELLS " + label)


func _run() -> void:
	var base := DATA.ids()
	base.sort()
	var all := CATALOG.ids()
	all.sort()
	_check(base.size() == 200 and base == all, "20 base and 180 additive outcomes")
	var cached := ICONS.texture(&"sk_soul_needle")
	await _exercise()
	_check(cached == ICONS.texture(&"sk_soul_needle"), "cached skill icon")
	if not _path.is_empty():
		_check(_proof != null and _proof.save_png(_path) == OK, "write proof in HD2D mode")
	print("HD2D_SPELLS checks=%d failures=%d" % [_checks, _errors])
	quit(1 if _errors else 0)


func _exercise() -> void:
	var blank := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	var fallback := ImageTexture.create_from_image(blank)
	_check(ICONS.texture(&"", fallback) == fallback and ICONS.texture(&"missing") == null, "unknown fallback")
	_check(ICONS.glyph(&"missing") == null and ICONS.flask(&"missing") == null, "unknown skill does not reuse another mark or flask")
	_check_shared_art()
	if not _path.is_empty():
		_proof = Image.create_empty(1120, 3840, false, Image.FORMAT_RGBA8)
		_proof.fill(Color("10222d"))
	var atlas: Image
	if DisplayServer.get_name() != "headless":
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var first := ICONS.texture(&"sk_fireball") as AtlasTexture
		atlas = first.atlas.get_image()
		_check(atlas != null and not atlas.is_empty(), "shared rack rendered")
	var seen := {}
	var cells := {}
	var painted := {}
	for id: String in CATALOG.ids():
		var icon := ICONS.texture(id, fallback) as AtlasTexture
		_check(icon != null and ICONS.texture(id) == icon, "art and cache " + id)
		if not icon:
			continue
		_check(not cells.has(icon.region) and icon.region.size == Vector2.ONE*ICONS.CROP, "one rack cell per recipe " + id)
		cells[icon.region] = id
		var piece := ICONS.glyph(id).get_image()
		var area := piece.get_used_rect()
		var key := hash(piece.get_data())
		_check(piece.get_size() == Vector2i(48, 48) and icon.filter_clip and not seen.has(key), "unique " + id)
		seen[key] = id
		_check(piece.detect_alpha() != Image.ALPHA_NONE and area.has_area() and area.position.x > 0
			and area.position.y > 0 and area.end.x < 48 and area.end.y < 48, "crisp margin " + id)
		if atlas:
			piece = atlas.get_region(Rect2i(icon.region))
			var hash_3d := hash(piece.get_data())
			_check(piece.get_used_rect().has_area() and not painted.has(hash_3d), "distinct rendered rack medallion " + id)
			painted[hash_3d] = id
		if _proof:
			_add_proof(piece, id)
	_check(seen.size() == 200, "all cells")
	_check_discovery()


func _check_shared_art() -> void:
	var glyphs := {}
	var flasks := {}
	for id: String in CATALOG.ids():
		var glyph := ICONS.glyph(id) as AtlasTexture
		var flask := ICONS.flask(id) as Texture2D
		_check(glyph != null and flask != null and ICONS.glyph(id) == glyph and ICONS.flask(id) == flask, "shared graphics cache " + id)
		if not glyph or not flask:
			continue
		var mark := glyph.get_image()
		var bottle := flask.get_image()
		var used := bottle.get_used_rect()
		_check(mark.get_size() == Vector2i(48, 48) and mark.get_used_rect().has_area() and glyph.filter_clip, "glyph cell " + id)
		_check(bottle.get_size() == Vector2i(160, 160) and used.has_area() and used.position.x > 0
			and used.position.y > 0 and used.end.x < 160 and used.end.y < 160, "flask with room for highlights " + id)
		glyphs[hash(mark.get_data())] = id
		flasks[hash(bottle.get_data())] = id
	_check(glyphs.size() == 200 and flasks.size() == 200, "all 200 marks and flasks are distinct")


func _check_discovery() -> void:
	var profile := STORE.new()
	profile.setup(ConfigFile.new())
	for id in preload("res://data/materials/material_data.gd").ids():
		profile.material_inventory[id] = 10
	var view = UI.instantiate()
	root.add_child(view)
	view.setup(null, profile)
	view.open()
	var forecast := view.get_node("%Forecast") as Label
	for id: String in CATALOG.ids():
		var recipe := FORGE.recipe(id)
		var base := CATALOG.base_id(id)
		if base == id:
			view._choose_potion("")
			view._drop_on_tray(0,recipe.main)
			view._drop_on_tray(1,recipe.aux)
			_check(view.selected_skill == id and not profile.has_crafted_skill(id)
				and forecast.text == "？？？" and not CATALOG.title(id) in forecast.tooltip_text, "sealed recipe " + id)
		profile.record_crafted_skill(id)
		view._fill_known_recipe(id)
		var index: int = view.forecast.options.find(id)
		# V0.3 lists each modifier result on its own hoverable card.
		var shown := forecast.text == CATALOG.title(id)
		if base != id:
			shown = index >= 0 and view.modifier_info[index].visible and view.modifier_info[index].tooltip_text.begins_with(CATALOG.title(id)+"\n")
		_check(view.selected_skill == base and view.brew_potion == recipe.potion and index >= 0 and shown,
				"revealed recipe " + id)
	view.close()
	view.free()


func _add_proof(piece: Image, id: String) -> void:
	var column := (CATALOG.number(id) - 1) % 10
	var row := floori((CATALOG.number(id)-1) / 10.0)
	var center := Vector2i(column * 112 + 56, row * 192)
	for side: int in [96, 48, 28]:
		var sample := piece.duplicate() as Image
		sample.resize(side, side, Image.INTERPOLATE_NEAREST)
		var y := 3 if side == 96 else (104 if side == 48 else 158)
		_proof.blend_rect(sample, Rect2i(0, 0, side, side), center + Vector2i(-side / 2, y))
