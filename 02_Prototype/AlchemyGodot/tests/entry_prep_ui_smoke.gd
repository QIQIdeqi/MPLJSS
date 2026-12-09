extends SceneTree

const UI := preload("res://scenes/entry_select_ui.tscn")
const PROFILE := preload("res://scripts/run/profile_store.gd")
const LEVEL_ENTRY := preload("res://scripts/levels/level_entry.gd")
const LEVEL_CATALOG := preload("res://scripts/levels/level_catalog.gd")
var checks := 0
var failures: Array[String] = []
var confirmations := 0
var cancellations := 0
var arrival_items: Array

func _initialize() -> void:
	call_deferred("_run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		push_error(message)

func _run() -> void:
	var catalog = load("res://levels/catalog.tres")
	var save := ConfigFile.new()
	var profile = PROFILE.new()
	profile.setup(save)
	profile.ability_inventory["burst"] = 2
	profile.ability_inventory["spark"] = 1
	var planned := ["sk_thunder_salt","sk_soul_needle","sk_frost_powder","sk_mist_flask","sk_blast_flask"]
	var stock := {}
	for id in planned:
		stock[id] = 1
	save.set_value("quality_skills","stock",stock)
	check(profile.set_quality_loadout(planned),"five-slot preparation fixture")
	var initial_inventory: Dictionary = profile.ability_inventory.duplicate(true)
	var ui = UI.instantiate()
	root.add_child(ui)
	await process_frame
	ui.setup(null, profile, catalog)
	ui.confirmed.connect(func(_level, items):
		arrival_items = items
		confirmations += 1)
	ui.cancelled.connect(func(): cancellations += 1)
	ui.open()
	await process_frame
	await process_frame
	check(ui.level_buttons.size() == catalog.selectable_levels().size(), "actual catalog drives visible destinations")
	check(ui.level_buttons.has(&"greyford_01") and not ui.level_buttons.has(&"village_greyford"), "Greyford is selectable and the village is not a destination")
	for id in ui.level_buttons:
		var destination = catalog.find_level(id)
		check(destination.kind == LEVEL_ENTRY.Kind.NORMAL and destination.enabled and destination.selectable, "destination is playable: %s" % id)
	check(not ui.level_buttons.has(&"greyford_01_boss"), "Boss is not a village destination")
	check(ui.skill_list.get_child_count() == 5 and ui.edit_skills.is_visible_in_tree(), "five slots and skill editor replace former consumables")
	check(not ui.has_method("select_ability") and ui.find_child("Ability_spark",true,false) == null,"stocked supplies have no entry controls")
	check(not ui.confirm_button.disabled and ui.skill_summary.text.contains("5/5"), "current loadout can depart")
	for i in planned.size():
		var slot = ui.skill_list.get_child(i)
		check(slot.get_child(1).text == ui.SKILLS.title(planned[i]), "saved order in slot %d" % i)
		check(slot.get_child(0).text == ("入场启用" if i < 2 else "角色%d级启用" % i), "real activation order in slot %d" % i)
		check(slot.get_child(2).size.x >= 80 and "库存 1" in slot.get_child(2).text and not slot.get_child(2).text.contains("Lv."), "stock and quality fit in slot %d" % i)
	ui.edit_skills.pressed.emit()
	check(ui.skill_page.visible and ui.skill_page.list.item_count == 5,"skill editor opens from real entry button")
	ui.skill_page.back_button.pressed.emit()
	check(profile.ability_inventory == initial_inventory and ui.skill_list.get_child_count() == 5,"return from editor refreshes build without touching stock")
	if DisplayServer.get_name() != "headless":
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--capture-dir="):
				await process_frame
				await RenderingServer.frame_post_draw
				var picture := root.get_texture().get_image()
				check(picture.save_png(arg.trim_prefix("--capture-dir=").path_join("departure.png")) == OK,"preparation screenshot")
	var many = LEVEL_CATALOG.new()
	for i in 12:
		var entry = LEVEL_ENTRY.new()
		entry.level_id = StringName("fixture_%d" % i)
		entry.display_name = "测试目的地 %d" % i
		entry.kind = 1
		entry.selectable = true
		entry.enabled = true
		entry.sort_order = i
		entry.description = "仅在自动检查中创建，不写入正式总表。"
		many.entries.append(entry)
	ui.catalog = many
	ui.build_ui()
	await process_frame
	await process_frame
	check(ui.level_buttons.size() == 12, "future multiple destinations populate a scrolling list")
	ui.select_level(&"fixture_11")
	check(ui.selected_level == &"fixture_11" and profile.quality_loadout() == planned, "switching level preserves skill build")
	check(ui.level_list.size.y > ui.level_list.get_parent().size.y, "many destinations overflow into vertical scrolling")
	for dimensions in [Vector2i(1280, 720), Vector2i(960, 540), Vector2i(1600, 1000)]:
		root.size = dimensions
		await process_frame
		ui._fit_panel()
		await process_frame
		var bounds := Rect2(ui.panel.position, ui.panel.size * ui.panel.scale)
		var viewport_bounds := Rect2(Vector2.ZERO, root.get_visible_rect().size)
		check(viewport_bounds.encloses(bounds), "preparation fits viewport %s" % dimensions)
		check(ui.confirm_button.get_global_rect().end.x <= viewport_bounds.end.x + 1, "confirm remains in viewport %s" % dimensions)
	ui._confirm()
	ui._confirm()
	check(confirmations == 1 and ui.busy and arrival_items.is_empty(), "duplicate confirmation is blocked while entry is pending")
	check(ui.visible and profile.ability_inventory == initial_inventory, "UI does not hide or consume on confirm")
	ui.show_error("测试场景不可用")
	check(not ui.busy and ui.feedback.text == "测试场景不可用", "failed entry returns to an editable draft with an error")
	var cancel_event := InputEventAction.new()
	cancel_event.action = &"ui_cancel"
	cancel_event.pressed = true
	ui._input(cancel_event)
	check(not ui.visible and cancellations == 1, "Escape closes once and emits cancellation")
	check(profile.ability_inventory == initial_inventory and profile.quality_skill_stock() == stock, "cancellation leaves all inventory unchanged")
	ui.free()
	await process_frame
	print("ENTRY_PREP_UI_SMOKE: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
