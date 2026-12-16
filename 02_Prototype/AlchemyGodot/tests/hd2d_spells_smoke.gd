extends SceneTree
## Run with -- --migration-test. Add --spell-proof=<path.png> for a contact sheet.
## No real profile is loaded. Test every unknown and known recipe in the furnace.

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
	var initial := ICONS.DIRECTION.enabled()
	var base := DATA.ids()
	base.append_array(CATALOG.NEW_IDS)
	base.sort()
	var all := CATALOG.ids()
	all.sort()
	_check(base.size() == 48 and base == all, "40 base and 8 extended IDs")
	var cached := ICONS.texture(&"sk_soul_needle")
	_exercise(initial)
	if not ICONS.DIRECTION.forced():
		ICONS.DIRECTION.configure(not initial)
		_exercise(not initial)
		ICONS.DIRECTION.configure(initial)
		_check(cached == ICONS.texture(&"sk_soul_needle"), "mode restored")
	if not _path.is_empty():
		_check(_proof != null and _proof.save_png(_path) == OK, "write proof in HD2D mode")
	print("HD2D_SPELLS checks=%d failures=%d" % [_checks, _errors])
	quit(1 if _errors else 0)


func _exercise(hd: bool) -> void:
	var blank := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	var fallback := ImageTexture.create_from_image(blank)
	_check(ICONS.texture(&"", fallback) == fallback and ICONS.texture(&"missing") == null, "unknown fallback")
	_check(ICONS.glyph(&"missing") == null and ICONS.flask(&"missing") == null, "unknown skill does not reuse another mark or flask")
	for combo in DATA.CHAINS:
		_check(ICONS.texture(combo.id, fallback) == fallback, "combo keeps its art " + str(combo.id))
	_check_shared_art()
	if not hd:
		for id: String in CATALOG.ids():
			_check(ICONS.texture(id, fallback) == fallback and ICONS.texture(id) == null, "classic " + id)
		return
	if not _path.is_empty():
		_proof = Image.create_empty(1344, 768, false, Image.FORMAT_RGBA8)
		_proof.fill(Color("10222d"))
	var seen := {}
	for id: String in CATALOG.ids():
		var icon := ICONS.texture(id, fallback) as AtlasTexture
		_check(icon != null and ICONS.texture(id) == icon, "art and cache " + id)
		if not icon:
			continue
		var piece := icon.get_image()
		var area := piece.get_used_rect()
		var key := hash(piece.get_data())
		_check(piece.get_size() == Vector2i(48, 48) and icon.filter_clip and not seen.has(key), "unique " + id)
		seen[key] = id
		_check(piece.detect_alpha() == Image.ALPHA_BIT and area.has_area() and area.position.x > 0
			and area.position.y > 0 and area.end.x < 48 and area.end.y < 48, "crisp margin " + id)
		if _proof:
			_add_proof(piece, id)
	_check(seen.size() == 48, "all cells")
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
	_check(glyphs.size() == 48 and flasks.size() == 48, "all 48 marks and flasks are distinct in either art mode")


func _check_discovery() -> void:
	var profile := STORE.new()
	profile.setup(ConfigFile.new())
	var view = UI.instantiate()
	root.add_child(view)
	view.setup(null, profile)
	view.open()
	var forecast := view.get_node("%Forecast") as Label
	for id: String in CATALOG.ids():
		var recipe := FORGE.recipe(id)
		view._drop_on_tray(0, recipe.main)
		view._drop_on_tray(1, recipe.aux)
		_check(view.selected_skill == id and not profile.has_crafted_skill(id)
			and forecast.text == "？？？" and forecast.tooltip_text.is_empty(),
			"sealed recipe " + id)
		profile.record_crafted_skill(id)
		view._fill_known_recipe(id)
		_check(view.selected_skill == id and profile.has_crafted_skill(id) and forecast.text == CATALOG.title(id),
			"revealed recipe " + id)
	view.close()
	view.free()


func _add_proof(piece: Image, id: String) -> void:
	var column := CATALOG.recipe_index(id) - 1
	var row := ICONS.FAMILIES.find(CATALOG.family(id))
	var center := Vector2i(column * 112 + 56, row * 192)
	for side: int in [96, 48, 28]:
		var sample := piece.duplicate() as Image
		sample.resize(side, side, Image.INTERPOLATE_NEAREST)
		var y := 3 if side == 96 else (104 if side == 48 else 158)
		_proof.blend_rect(sample, Rect2i(0, 0, side, side), center + Vector2i(-side / 2, y))
