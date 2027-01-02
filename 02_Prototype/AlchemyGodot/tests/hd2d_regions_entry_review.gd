extends SceneTree
## Run with -- --migration-test.
## Optional HD_FRAMES writes a contact sequence using the real viewport.

const LEVELS := preload("res://levels/catalog.tres")
const ENTRY := preload("res://scenes/entry_select_ui.tscn")
const MATERIALS := preload("res://data/materials/material_data.gd")
const PLANNED := ["sk_fireball", "sk_soul_needle", "sk_ground_spike", "sk_mist_flask", "sk_blast_flask"]

var checks := 0
var failures := 0
var output := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if "--migration-test" not in OS.get_cmdline_user_args():
		push_error("Use -- --migration-test.")
		quit(2)
		return
	if DisplayServer.get_name() != "headless":
		output = OS.get_environment("HD_FRAMES").replace("\\", "/")
		if not output.is_empty() and (not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output) != OK):
			push_error("HD_FRAMES must be a writable, absolute directory")
			quit(2)
			return
	var stage = _stage(&"greyford_01")
	await process_frame
	await _departure()
	for material in MATERIALS.ids():
		stage.run_manager.collect_material(material, 2)
	stage.finish(false)
	var report := stage.get_node("Interface/RunSettlement/Panel/Summary") as VBoxContainer
	await _frame("07-close")
	_check(report.is_visible_in_tree(), "defeat report")
	_check(report.has_node("RegionView") and report.has_node("ReportScroll"), "full ledger scrolls under the new artwork")
	_check(root.get_visible_rect().encloses(report.get_global_rect()), "long ledger inside viewport")
	await _release(stage)

	stage = _stage(&"manor_03_boss")
	await process_frame
	stage.run_manager.collect_material("dew", 3)
	stage.run_manager.collect_material("fire_powder", 4)
	stage.kills = 17
	stage.kills_by_kind = {"史莱姆": 11, "骷髅": 6}
	stage.boss_fight_seconds = 127
	stage.finish(true)
	stage.player.position = stage.portal_position
	for attempt in 2:
		stage.request_victory_return()
		var victory: CanvasLayer = stage.battle_summary
		_check(is_instance_valid(victory) and victory.visible, "real gate opens report")
		if not is_instance_valid(victory):
			break
		await _frame("08-victory" if attempt == 0 else "")
		_check(victory._kills_total.text == "17" and victory._boss_time.text == "02:07", "real totals retained")
		_check(victory._materials_list.get_child_count() == 2, "materials retained on reopen")
		_check(victory.find_children("RegionView", "TextureRect", true, false).size() == 1, "exactly one HD banner")
		_check(victory._cancel.has_focus(), "cancel starts focused")
		victory.cancel_requested.emit()
		_check(not victory.visible and not stage.player.locked, "cancel restores control")
	await _release(stage)

	for standalone in [false, true]:
		stage = _stage(&"greyford_wilds", standalone)
		await process_frame
		stage.finish(false)
		report = stage.get_node("Interface/RunSettlement/Panel/Summary") as VBoxContainer
		await _frame("10-wilds-standalone" if standalone else "09-wilds-close")
		_check(report.is_visible_in_tree(), "wilderness uses its own defeat report")
		_check(report.has_node("RegionView"), "wilderness report includes regional artwork")
		var back = report.get_node("Return")
		var prompt: String = back.plain(back.source)
		_check(back._marks.size() == (3 if prompt.contains("F6") else 1), "return controls use live keycaps")
		if standalone:
			_check(prompt.contains("F6") and prompt.contains("F7"), "standalone wilderness restart available")
		else:
			_check(prompt.contains("返回格雷弗德村庄") and not prompt.contains("F7"), "campaign returns to village")
		await _release(stage)
	# Dummy audio has an independent mix thread even with --fixed-fps.
	var end := Time.get_ticks_msec() + 200
	while Time.get_ticks_msec() < end:
		OS.delay_msec(4)
		await process_frame
	print("REGIONS ENTRY checks=", checks, " failures=", failures)
	quit(int(failures != 0))


func _departure() -> void:
	var save := ConfigFile.new()
	var stock := {}
	for id in PLANNED:
		stock[id] = 1
	var profile := ProfileStore.new()
	profile.setup(save)
	save.set_value("quality_skills", "stock", stock)
	_check(profile.set_quality_loadout(PLANNED), "loadout")
	var ui = ENTRY.instantiate()
	root.add_child(ui)
	ui.setup(null, profile, LEVELS)
	ui.open()
	var index := 0
	for entry: LevelEntry in LEVELS.selectable_levels():
		if entry.level_id == &"patrol_c02":
			_check(not ui.level_buttons.has(entry.level_id), "patrol requires the village rescue mission")
			continue
		index += 1
		var button := ui.level_buttons.get(entry.level_id) as Button
		_check(button != null, "gate offers " + entry.display_name)
		if not button:
			continue
		button.grab_focus()
		button.pressed.emit()
		await _frame("%02d-%s" % [index, entry.level_id])
		_check(ui.selected_level == entry.level_id, "selected " + entry.display_name)
		var title := entry.display_name.get_slice(" · ", 0 if entry.level_id == &"greyford_wilds" else 1)
		_check(ui.destination_title.text == title and not ui.skill_page.visible, "selection has a dedicated destination page")
		var filename := "trade_road_02_stone_sample" if entry.level_id == &"trade_road_02" else String(entry.level_id)
		_check(ui.preview.texture == entry.preview and ui.preview.texture.get_size() == Vector2(925,363)
			and ui.preview.texture.resource_path.get_file() == filename + ".png", "authored cover " + entry.display_name)
		_check(ui.level_list.size.y <= ui.level_list.get_parent().size.y + 1, "all six destinations visible")
		_check(root.get_visible_rect().encloses(ui.confirm_button.get_global_rect()), "confirm visible")
	ui.confirm_button.pressed.emit()
	await _frame("06-loadout")
	_check(ui.skill_page.visible and ui.skill_page.draft == PLANNED and ui.skill_list.get_child_count() == 5, "selection keeps loadout")
	_check(profile.quality_loadout() == PLANNED and profile.quality_skill_stock() == stock, "no hidden cost")
	ui.close()
	_check(profile.set_quality_loadout([]), "empty fixture")
	ui.open()
	ui.confirm_button.pressed.emit()
	await _frame("06-empty")
	_check(not ui.confirm_button.disabled and ui.skill_page.visible and ui.skill_page.draft.is_empty() and ui.skill_page.cards.size() == PLANNED.size(), "empty selection uses the same loadout editor")
	ui.free()
	await process_frame


func _stage(id: StringName, standalone := false):
	var entry := LEVELS.find_level(id)
	var field = (load(entry.scene_path) as PackedScene).instantiate()
	if standalone:
		field.from_village_selection = false
	field.field_seed = 1112
	seed(1112)
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	return field


func _release(field: Node) -> void:
	current_scene = null
	field.queue_free()
	await process_frame
	await process_frame


func _frame(id: String) -> void:
	for i in 3:
		await process_frame
	if output.is_empty() or id.is_empty():
		return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(output.path_join(id + ".png")) == OK, "save " + id)


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
