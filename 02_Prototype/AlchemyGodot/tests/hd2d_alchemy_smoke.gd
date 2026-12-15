extends SceneTree
## Run with -- --migration-test. Optional --forge-proof=<dir> writes captures
## when a rendering device is available. The profile is memory-only.

const VIEW := preload("res://scenes/workbench_ui.tscn")
const ART := preload("res://scripts/hd2d/alchemy_art.gd")
const STORE := preload("res://scripts/run/profile_store.gd")
const MATERIALS := preload("res://data/materials/material_data.gd")
const FORGE := preload("res://scripts/alchemy/quality_workshop.gd")
const LOOT := preload("res://scripts/run/loot_visual.gd")
var _folder := ""
var _checks := 0
var _errors := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not "--migration-test" in args:
		push_error("Use -- --migration-test")
		quit(2)
		return
	for arg in args:
		if arg.begins_with("--forge-proof="):
			_folder = arg.trim_prefix("--forge-proof=").replace("\\", "/")
			if DisplayServer.get_name() == "headless" or DirAccess.make_dir_recursive_absolute(_folder) != OK:
				push_error("A rendering device and a writable capture directory are required.")
				quit(2)
				return
	_run.call_deferred()


func _check(valid: bool, label: String) -> void:
	_checks += 1
	if not valid:
		_errors += 1
		push_error("HD2D_ALCHEMY " + label)


func _capture(name: String) -> void:
	await process_frame
	await process_frame
	if _folder.is_empty():
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image != null and image.save_png(_folder.path_join(name + ".png")) == OK, name)


func _run() -> void:
	var initial := ART.enabled()
	var previous_theme := root.theme
	var first_drop := LOOT.material_sprite("dew", Color.WHITE)
	if initial:
		root.theme = ART.FOLIO.theme()
	await _exercise(initial)
	if not ART.DIRECTION.forced():
		ART.DIRECTION.configure(not initial)
		root.theme = previous_theme if initial else ART.FOLIO.theme()
		_check(LOOT.material_sprite("dew", Color.WHITE) != first_drop, "loot follows presentation switch")
		await _exercise(not initial)
		ART.DIRECTION.configure(initial)
		_check(LOOT.material_sprite("dew", Color.WHITE) == first_drop, "restored cached art")
	root.theme = previous_theme
	# The audio mixer releases stopped WAV playbacks on its own thread.
	# --fixed-fps advances scene timers faster than the audio device.
	var end := Time.get_ticks_msec() + 320
	while Time.get_ticks_msec() < end:
		OS.delay_msec(4)
		await process_frame
	print("HD2D_ALCHEMY checks=%d failures=%d" % [_checks, _errors])
	quit(1 if _errors else 0)


func _exercise(hd: bool) -> void:
	var profile := STORE.new()
	var cfg := ConfigFile.new()
	cfg.set_value("story_workbench", "progress", {"facts": {"c01_cleared": true}})
	profile.setup(cfg)
	var ui = VIEW.instantiate()
	root.add_child(ui)
	ui.setup(null, profile)
	ui.open()
	var pot = ui.get_node("%Pot")
	var confirm := ui.get_node("%Brew") as Button
	_check(ui.get_node("%Selection").visible and ui.slot_buttons.size() == 2, "two-slot furnace in both modes")
	_check(ui.material_rows.size() == 16 and confirm.disabled, "empty workbench")
	var seen := {}
	for id in MATERIALS.ids():
		var drop := LOOT.material_sprite(id, Color.WHITE)
		_check(drop.get_size() == Vector2(64, 64) and drop == LOOT.material_sprite(id, Color.WHITE), "pickup " + id)
		if hd:
			var glyph := ART.ingredient(id)
			var art := glyph.get_image()
			var key := art.get_data().hex_encode()
			_check(art.get_size() == Vector2i(32, 32) and art.get_used_rect().has_area() and not seen.has(key), "distinct " + id)
			seen[key] = true
			_check(ART.ingredient(id, true).get_size() == Vector2(56, 44), "tray " + id)
	if hd:
		_check(ART.ingredient("missing") == null, "unregistered item")
	var prefix := "" if hd else "classic-"
	await _capture(prefix + "empty")
	for id in MATERIALS.ids():
		profile.material_inventory[id] = 10
	ui.open()
	ui.set_process(false)
	ui._select_material("fire_powder")
	ui._drop_on_tray(1, "dew")
	_check(ui.selected_skill == FORGE.TEACH_SKILL and not confirm.disabled, "valid recipe")
	_check("？？？" in ui.get_node("%Forecast").text, "no discovery leak")
	_check(ui.selected_materials == ["fire_powder", "dew"] and ui.get_node("%Costs").text == "投料  2 / 2", "two inputs")
	_check(not profile.has_crafted_skill(ui.selected_skill) and pot.ART.unknown != null, "unknown product")
	await _capture(prefix + "ready")
	_brew_to_result(ui)
	_check(ui.receipt.learned and profile.has_crafted_skill(FORGE.TEACH_SKILL), "first product")
	_check(pot.ART.flasks != null and ui.stage == "result", "first product reveal")
	_check(profile.material_count("fire_powder") == 9 and profile.material_count("dew") == 9, "single charge")
	await _capture(prefix + "success")
	_back_to_recipe(ui)
	ui._fill_known_recipe(FORGE.TEACH_SKILL)
	_check(ui.get_node("%Forecast").text == FORGE.SKILLS.title(FORGE.TEACH_SKILL), "known recipe shows skill")
	var settings := root.get_node("GameSettings")
	var previous: bool = pot.reduced
	settings.write_value("graphics", "workshop_low_flash", true)
	_check(pot.reduced and ui.get_node_or_null("%LowFlash") == null, "low flash via settings")
	await _capture(prefix + "known")
	settings.write_value("graphics", "workshop_low_flash", previous)
	# Use a genuinely failed recipe to check that no hidden product is shown.
	var recipe := FORGE.recipe("sk_vital_scales")
	ui._drop_on_tray(0, recipe.main)
	ui._drop_on_tray(1, recipe.aux)
	var rng := RandomNumberGenerator.new()
	for seed_id in 100:
		rng.seed = ("%s:quality:%s:%s" % [seed_id, ui.selected_skill, ui.forecast.sequence]).hash()
		if rng.randf() >= float(ui.forecast.rate) / 100.0:
			profile.workshop.seed = seed_id
			break
	_brew_to_result(ui)
	_check(ui.receipt.ok and not ui.receipt.learned, "failed flask")
	_check(ui.stage == "result" and "？？？" in ui.get_node("%Forecast").text, "failure presentation")
	_check(not profile.has_crafted_skill("sk_vital_scales"), "failure hides skill")
	await _capture(prefix + "failure")
	_back_to_recipe(ui)
	ui.close()
	ui.free()


func _brew_to_result(ui) -> void:
	ui._brew()
	ui._process(1.0)
	_check(ui.stage == "play" and ui.receipt.is_empty(), "no charge before gesture")
	ui._skip()
	ui._process(ui.CHANT_TIME)
	ui._process(0.7)


func _back_to_recipe(ui) -> void:
	ui._process(1.8)
	_check(ui.stage == "receipt", "receipt after reveal")
	ui._return_to_recipe()
	ui._process(0.4)
