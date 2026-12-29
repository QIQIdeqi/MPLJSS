extends SceneTree
## Test the production trial, archived save format, combat handoff and return settlement.
const MENU := "res://scenes/menu.tscn"
const FORGE := preload("res://scripts/alchemy/quality_workshop.gd")
const TEACH := "sk_fireball"
const PAIR := ["fire_powder","dew"]
var checks := 0
var failures := 0
var regular_path := ""
var trial_path := ""

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("WORKSHOP_CAMPAIGN_FAIL ", label)
	return ok

func _open_trial() -> Node:
	var menu = load(MENU).instantiate()
	menu.save_path = regular_path
	root.add_child(menu)
	current_scene = menu
	menu.get_node("Actions/Workshop").pressed.emit()
	return current_scene

func _check_archive() -> void:
	var path := regular_path.get_basename() + ".v1.cfg"
	var cfg := ConfigFile.new()
	cfg.set_value("profile","schema_version",1)
	cfg.set_value("ability_inventory","split",2)
	cfg.set_value("material_inventory","fire_powder",5)
	cfg.set_value("material_inventory","dew",3)
	if not _check(cfg.save(path) == OK, "writes old save fixture"):
		return
	var old := ProfileStore.new()
	old.setup(cfg, path + ".absent/progress.cfg")
	var before := old.snapshot()
	var preview := FORGE.preview(old, TEACH)
	var failed := FORGE.brew(old, TEACH, preview.stock, preview.sequence)
	_check(not failed.ok and old.snapshot() == before, "write failure restores old inventory and skill discovery")
	var readback := ConfigFile.new()
	_check(ProfileStore.load_save(readback, path) == OK, "original save still loads")
	var restored := ProfileStore.new()
	restored.setup(readback, path)
	_check(old.workshop.seed == restored.workshop.seed and FORGE.preview(restored, TEACH).sequence == preview.sequence,
		"old save retains its seed and pending sequence")
	_check(restored.material_count("fire_powder") == 5 and restored.ability_count("split") == 2 and not restored.has_crafted_skill(TEACH),
		"old material and item stocks remain intact without unlocking a codex entry")

func _run() -> void:
	if OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	regular_path = "user://workshop_campaign_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	trial_path = regular_path.get_basename() + ".workshop-demo.cfg"
	_check_archive()
	var village = _open_trial()
	if not _check(village.scene_file_path.ends_with("village_greyford.tscn") and village.startup_complete and village.save_path == trial_path, "real menu opens its own trial village"):
		await _finish()
		return
	var ui = village.workbench_ui
	await process_frame
	_check(ui.visible and not ui.skill_page.visible, "trial starts at the furnace")
	var stocks: Dictionary = village.profile_store.ability_inventory.duplicate(true)
	var original := {}
	for id in PAIR:
		original[id] = village.profile_store.material_count(id)
		ui.material_rows[id].button.pressed.emit()
	if not _check(ui.selected_skill == TEACH and ui.forecast.ready and ui.forecast.rate == 100, "trial stocks allow its teaching recipe"):
		await _finish()
		return
	ui.get_node("%Brew").pressed.emit()
	ui._process(1.0)
	ui._skip()
	ui._process(2.4)
	ui._process(1.8)
	ui._return_to_recipe()
	_check(ui.receipt.learned and village.profile_store.has_crafted_skill(TEACH), "actual furnace grants a skill and a codex entry")
	_check(village.profile_store.ability_inventory == stocks, "no old item was produced")
	for id in PAIR:
		_check(village.profile_store.material_count(id) == int(original[id]) - 1, "first brew debits " + id)
	ui.get_node("%Exit").pressed.emit()
	var prep = village.entry_select_ui
	prep.open()
	prep.level_buttons[&"greyford_01"].pressed.emit()
	prep.confirm_button.pressed.emit()
	var page = prep.skill_page
	if not _check(page.is_visible_in_tree() and page.cards.has(TEACH), "newly learned skill available for preparation"):
		await _finish()
		return
	page.cards[TEACH].pressed.emit()
	_check(page.draft == ["sk_soul_needle", TEACH] and village.profile_store.quality_loadout() == ["sk_soul_needle"], "one click appends fireball without saving the draft")
	prep.confirm_button.pressed.emit()
	var field = current_scene
	if not _check(field != village and field.combat and field.quality_battle.active == ["sk_soul_needle", TEACH], "village selection begins combat with both skills in order"):
		await _finish()
		return
	field.set_physics_process(false)
	for id in PAIR:
		field.spawn_material_drop(field.player.position, id, 1, false)
	field._physics_process(0.0)
	for id in PAIR:
		_check(field.run_manager.material_count(id) == 1, "ground pickup " + id)
	_check(field.profile_store.quality_skill_stock().is_empty(), "departure reserves the last two copies for this run")
	var run_id: String = field.run_manager.run_id
	field.portal_ready = true
	field.player.position = field.portal_position
	field.enter_boss()
	var boss = current_scene
	if not _check(field != boss and boss.stage_is_boss and boss.run_manager.run_id == run_id and boss.quality_battle.active.has(TEACH),
			"boss handoff carries the same skill loadout and run"):
		await _finish()
		return
	boss.leave_run(false)
	var returned = current_scene
	if not _check(returned != boss and not returned.combat and returned.save_path == trial_path, "return reaches original trial village"):
		await _finish()
		return
	_check(returned.profile_store.has_crafted_skill(TEACH) and returned.profile_store.quality_loadout().is_empty() and returned.profile_store.quality_skill_stock().is_empty(), "retreat consumes equipped copies, the discovered recipe survives")
	for id in PAIR:
		_check(returned.profile_store.material_count(id) == original[id], "picked materials settled exactly once " + id)
	_check(returned.profile_store.ability_inventory == stocks, "no retired consumables awarded by the furnace or return")
	var after: Dictionary = returned.profile_store.snapshot()
	returned.free()
	var reopened = _open_trial()
	await process_frame
	_check(reopened.workbench_ui.visible and reopened.profile_store.snapshot() == after, "reopening trial keeps materials and previous craft")
	_check(not FileAccess.file_exists(regular_path), "trial never writes normal campaign progress")
	await _finish()

func _finish() -> void:
	if current_scene:
		current_scene.queue_free()
	await process_frame
	print("WORKSHOP_CAMPAIGN_SMOKE checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
