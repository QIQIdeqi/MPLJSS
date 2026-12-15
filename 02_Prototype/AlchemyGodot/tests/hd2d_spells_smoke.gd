extends SceneTree
## Run with -- --migration-test. Add --spell-proof=<path.png> for a contact sheet.
## No real profile is loaded. Test every unknown and known recipe in the furnace.

const ICONS := preload("res://scripts/hd2d/spell_icons.gd")
const CATALOG := ICONS.CATALOG
const DATA := preload("res://data/skills/skill_data.gd")
const FORGE := preload("res://scripts/alchemy/quality_workshop.gd")
const STORE := preload("res://scripts/run/profile_store.gd")
const UI := preload("res://scenes/workbench_ui.tscn")
const ART := preload("res://scripts/hd2d/alchemy_art.gd")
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
	for combo in DATA.CHAINS:
		_check(ICONS.texture(combo.id, fallback) == fallback, "combo keeps its art " + str(combo.id))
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


func _check_discovery() -> void:
	var profile := STORE.new()
	profile.setup(ConfigFile.new())
	var view = UI.instantiate()
	root.add_child(view)
	view.setup(null, profile)
	view.open()
	var forecast := view.get_node("%Forecast") as Label
	var seal := ART.instrument("sealed")
	for id: String in CATALOG.ids():
		var recipe := FORGE.recipe(id)
		view._drop_on_tray(0, recipe.main)
		view._drop_on_tray(1, recipe.aux)
		_check(view.selected_skill == id and view._preview.texture == seal and "？？？" in forecast.text,
			"sealed recipe " + id)
		profile.record_crafted_skill(id)
		view._fill_known_recipe(id)
		_check(view._preview.texture == ICONS.texture(id) and CATALOG.title(id) in forecast.text,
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
