extends "res://tests/hd2d_regions_entry_review.gd"
## -- --migration-test [--summary-sizes]. Use the regional review’s isolated stages.
const REPORT := preload("res://ui/battle_summary.gd")
const CHART := preload("res://scripts/skills/quality_skill_catalog.gd")
const ROSTER := ["sk_fireball", "sk_fireball_v1", "sk_fire_hammer", "sk_ground_spike_v5", "sk_soul_needle_v8"]
var _completed := 0


func _run() -> void:
	if "--migration-test" not in OS.get_cmdline_user_args():
		quit(2)
		return
	if DisplayServer.get_name() != "headless":
		var folder := OS.get_environment("HD_FRAMES")
		if folder.is_absolute_path() and DirAccess.dir_exists_absolute(folder):
			output = folder
	root.theme = REPORT.F.theme()
	await _training()
	await _settlement()
	_check(_completed == 2, "both real flows completed")
	print("FOURTH_SUMMARY checks=%d failures=%d" % [checks, failures])
	quit(int(failures != 0))


func _training() -> void:
	var stage = load("res://scenes/skill_test_stage.tscn").instantiate()
	root.add_child(stage)
	await physics_frame
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	var ui = stage._build_panel
	if not is_instance_valid(ui) or ui.picks.size() != ROSTER.size():
		_check(false, "training panel opened with five slots")
		await _release(stage)
		return
	for index in ROSTER.size():
		var pick: OptionButton = ui.picks[index]
		var id: String = ROSTER[index]
		pick.get_popup().index_pressed.emit(CHART.number(id))
		_check(pick.text == CHART.title(id) and pick.get_item_metadata(pick.selected) == id,
				"native selector keeps the skill and its name " + id)
		_check(pick.tooltip_text.contains(CHART.TUNING[id].description), "full source available " + id)
	await _frame("12-range")
	await _window_checks("12-range", [ui.picks[4], ui._origin, ui.detail, ui.solo_button])
	_check(stage.quality_battle.active == ROSTER, "selector still updates the combat roster")
	_check(ui._origin.text == "触发药剂 · 源自魂针" and ui.detail_name.text == "刺环", "variant origin")
	_check(ui.detail.get_parsed_text().contains("8 枚短针"), "emphasis retains the quantity")
	_check(not ui.detail_name.get_global_rect().intersects(ui._origin.get_global_rect()), "separate header columns")
	_check(ui.pending_label.text.is_empty(), "no duplicate automatic restart notice")
	ui.filter_menu.get_popup().index_pressed.emit(1)
	_check(ui.picks[4].text == "刺环" and stage.quality_battle.active == ROSTER, "filter retains out-of-family choice")
	ui.filter_menu.get_popup().index_pressed.emit(0)
	var longest := ""
	for id in CHART.ids():
		var source: String = CHART.TUNING[id].description
		if source.length() > longest.length():
			longest = source
	var literal := longest + " [color=red]10%[/color]"
	ui._describe(literal)
	await _frame("")
	_check(ui.detail.get_parsed_text() == literal, "long custom strings remain literal")
	_check(ui.detail.size.y >= ui.detail.get_content_height() - 1, "long detail wraps without clipping")
	ui.scroll.ensure_control_visible(ui.solo_button)
	await _frame("")
	_check(ui.scroll.get_global_rect().encloses(ui.solo_button.get_global_rect()), "long copy leaves action reachable")
	ui.find_child("PresetTenBolt", true, false).pressed.emit()
	ui.tabs.current_tab = 0
	await _frame("12-range-empty")
	_check(ui.roster.is_empty() and not ui._origin.visible and not ui._detail_art.visible, "empty roster clears origin and seal")
	_check(ui.detail.get_parsed_text().contains("10") and stage.quality_battle.runes.ten_bolt_slots, "empty practice keeps ten sockets")
	await _release(stage)
	_completed += 1


func _settlement() -> void:
	var stage = _stage(&"greyford_01")
	await process_frame
	stage.run_time = 125.8
	stage.kills = 15
	stage.coins = 8
	stage.run_manager.collect_material("dew", 4)
	stage.finish(false)
	await _frame("14-close-counters")
	var closed := stage.get_node("Interface/RunSettlement/Panel/Summary/Metrics") as HBoxContainer
	_metrics_match(closed, ["探索时间", "02:05", "击败敌人", "15", "拾取材料", str(stage.run_manager.ledger.total()), "本局金币", str(stage.coins)])
	await _release(stage)

	stage = _stage(&"greyford_01")
	await process_frame
	for material in MATERIALS.ids():
		stage.run_manager.collect_material(material, 2)
	stage.finish(false)
	await _frame("14-close")
	var summary := stage.get_node("Interface/RunSettlement/Panel/Summary") as VBoxContainer
	await _window_checks("14-close", [summary, summary.get_node("Metrics"), summary.get_node("Return")])
	_check(not summary.get_node("Status").visible, "only errors reserve a settlement status row")
	_check(root.get_visible_rect().encloses(summary.get_global_rect()), "full material ledger fits")
	_metrics_match(summary.get_node("Metrics"), ["探索时间", "00:00", "击败敌人", "0", "拾取材料", str(stage.run_manager.ledger.total()), "本局金币", str(stage.coins)])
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
		await _frame("13-victory" if attempt == 0 else "")
		var panel: REPORT = stage.battle_summary
		if not is_instance_valid(panel) or not panel.visible:
			_check(false, "return gate opened the victory report")
			break
		var opened := panel.find_child("Metrics", true, false) as HBoxContainer
		if attempt == 0:
			await _window_checks("13-victory", [opened, panel._materials_list, panel._cancel])
		_metrics_match(opened, ["总击杀", "17", "首领战耗时", "02:07", "材料总数", str(stage.run_manager.ledger.total()), "本局金币", str(stage.coins)])
		_check(panel._cancel.has_focus(), "cancel remains focused")
		panel._cancel.pressed.emit()
		_check(not panel.visible and not stage.player.locked, "cancel restores control")
	await _release(stage)
	_completed += 1


func _metrics_match(row: HBoxContainer, expected: Array) -> void:
	if not is_instance_valid(row):
		_check(false, "metrics row is present")
		return
	var labels := []
	for label: Label in row.find_children("*", "Label", true, false):
		labels.append(label.text)
	_check(labels == expected, "captions and values %s" % [labels])
	var icons := []
	for mark: TextureRect in row.find_children("*", "TextureRect", true, false):
		icons.append(mark.texture)
	_check(icons == [REPORT.ENEMIES, REPORT.MATERIALS, REPORT.COINS].map(REPORT.metric_texture), "three metric marks without duplicates")
	_check(root.get_visible_rect().encloses(row.get_global_rect()), "metric row within bounds")


# Exercise physical window changes under the shipping canvas_items stretch policy.
func _window_checks(key: String, controls: Array) -> void:
	if DisplayServer.get_name() == "headless" or "--summary-sizes" not in OS.get_cmdline_user_args():
		return
	var original := root.size
	for dims in [Vector2i(960, 540), Vector2i(1024, 768), Vector2i(1920, 1080)]:
		root.size = dims
		var tag := "%s-%dx%d" % [key, dims.x, dims.y]
		await _frame(tag)
		_check(root.size == dims, tag + " physical window")
		for item: Control in controls:
			_check(item.is_visible_in_tree() and root.get_visible_rect().encloses(item.get_global_rect()),
					tag + " visible " + item.name)
	root.size = original
	await _frame("")
