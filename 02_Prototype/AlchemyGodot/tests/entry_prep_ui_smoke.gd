extends SceneTree

const UI := preload("res://scenes/entry_select_ui.tscn")
const PROFILE := preload("res://scripts/run/profile_store.gd")
const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const LEVEL_ENTRY := preload("res://scripts/levels/level_entry.gd")
const LEVEL_CATALOG := preload("res://scripts/levels/level_catalog.gd")
var checks := 0
var failures: Array[String] = []
var confirmations := 0
var cancellations := 0
var arrival_skills: Array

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
	ui.confirmed.connect(func(_level, skills):
		arrival_skills = skills
		confirmations += 1)
	ui.cancelled.connect(func(): cancellations += 1)
	ui.open()
	await process_frame
	await process_frame
	var unlocked: Array = catalog.selectable_levels().filter(func(item): return item.level_id != &"patrol_c02")
	check(ui.level_buttons.size() == unlocked.size() and not ui.level_buttons.has(&"patrol_c02"), "patrol stays locked until the rescue mission")
	check(ui.level_buttons.has(&"greyford_01") and not ui.level_buttons.has(&"village_greyford"), "Greyford is selectable and the village is not a destination")
	for id in ui.level_buttons:
		var destination = catalog.find_level(id)
		check(destination.kind == LEVEL_ENTRY.Kind.NORMAL and destination.enabled and destination.selectable, "destination is playable: %s" % id)
	check(not ui.level_buttons.has(&"greyford_01_boss"), "Boss is not a village destination")
	check(not ui.skill_page.visible and not ui.confirm_button.disabled, "destination selection is separate from the loadout")
	check(not ui.has_method("select_ability") and ui.find_child("Ability_spark",true,false) == null,"stocked supplies have no entry controls")
	ui.confirm_button.pressed.emit()
	await process_frame
	var page = ui.skill_page
	check(page.is_visible_in_tree() and page.cards.size() == planned.size() and ui.skill_list.get_child_count() == 5, "real next button opens a five-slot draft and available inventory")
	check(confirmations == 0 and not ui.confirm_button.disabled and page.draft == planned, "saved loadout is ready, not launched")
	check("五槽共鸣" in ui.feedback.text and "返还"+SKILLS.title(planned[0])+"、"+SKILLS.title(planned[1]) in ui.feedback.text,"departure names the two real return slots")
	var saved_draft:Array=page.draft.duplicate()
	page.draft.assign(["sk_mist_flask","sk_soul_needle","sk_thunder_salt","sk_fire_oil"])
	ui._update_footer()
	check("共用间隔" in ui.feedback.text and "返还迷雾瓶。" in ui.feedback.text,"four reagents share cooldown and only slot one returns")
	var departure=ui.selected_level
	ui.selected_level=&"manor_03"
	save.set_value("trial","starter","mist")
	page.draft.assign(["sk_mist_flask"])
	ui._update_footer()
	check("魂针" in ui.feedback.text and "蒸爆" in ui.feedback.text and "按" in ui.feedback.text,"single bottle shows real field partners in the manor")
	save.erase_section_key("trial","starter")
	ui.selected_level=departure
	page.draft.assign(saved_draft)
	ui._update_footer()
	for i in planned.size():
		var id: String = planned[i]
		var slot: Button = page.slots[i]
		check(SKILLS.title(id) in slot.tooltip_text and not slot.disabled and "Lv." not in slot.tooltip_text, "ordered and usable slot %d" % i)
		check(page.stock.get(id) == 1 and page.cards.has(id) and SKILLS.title(id) in page.cards[id].tooltip_text, "available stock in slot %d" % i)
	ui._cancel()
	check(not page.visible and ui.visible and cancellations == 0 and profile.ability_inventory == initial_inventory and profile.quality_skill_stock() == stock, "return to destinations preserves stock")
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
	ui.confirm_button.pressed.emit()
	check(page.visible and confirmations == 0, "moving to the next step is not a confirmation")
	ui.confirm_button.pressed.emit()
	ui.confirm_button.pressed.emit()
	check(confirmations == 1 and ui.busy and arrival_skills == planned, "double confirmation sends the ordered draft only once")
	check(ui.visible and profile.ability_inventory == initial_inventory, "UI does not hide or consume on confirm")
	ui.show_error("测试场景不可用")
	check(not ui.busy and page.visible and page.draft == planned and ui.feedback.text == "测试场景不可用", "failed entry returns to an editable draft with an error")
	var cancel_event := InputEventAction.new()
	cancel_event.action = &"ui_cancel"
	cancel_event.pressed = true
	ui._input(cancel_event)
	check(ui.visible and not page.visible and cancellations == 0, "Escape steps back from loadout to destinations")
	ui._input(cancel_event)
	check(not ui.visible and cancellations == 1, "Escape closes once and emits cancellation")
	check(profile.ability_inventory == initial_inventory and profile.quality_skill_stock() == stock, "cancellation leaves all inventory unchanged")
	ui.free()
	await process_frame
	print("ENTRY_PREP_UI_SMOKE: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
