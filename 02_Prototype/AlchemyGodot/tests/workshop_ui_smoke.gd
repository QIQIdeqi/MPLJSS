extends SceneTree
## Exercise the real material rows, two drop targets and furnace with viewport input.
const VIEW := preload("res://scenes/workbench_ui.tscn")
const MATERIALS := preload("res://data/materials/material_data.gd")
const TEACH := "sk_fireball"
var ui
var profile := ProfileStore.new()
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("WORKSHOP_UI_FAIL ", label)

func key(code: Key, down: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	event.echo = echo
	root.push_input(event, true)

func tap(code: Key) -> void:
	key(code, true)
	key(code, false)

func click(control: Control, which := MOUSE_BUTTON_LEFT) -> void:
	var bounds := control.get_global_rect()
	var pos := bounds.get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	root.push_input(motion, true)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = which
		event.pressed = down
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down and which == MOUSE_BUTTON_LEFT else 0
		event.position = pos
		event.global_position = pos
		root.push_input(event, true)

func run() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("material_inventory", "fire_powder", 8)
	cfg.set_value("material_inventory", "dew", 3)
	cfg.set_value("story_workbench", "progress", {"facts":{"c01_cleared":true}})
	profile.setup(cfg)
	ui = VIEW.instantiate()
	root.add_child(ui)
	ui.setup(null, profile)
	ui.open()
	await process_frame
	await process_frame
	var pot: Button = ui.get_node("%Brew")
	var book: Button = ui.get_node("%Codex")
	check(ui.visible and not ui.skill_page.visible and ui.get_node("Panel/Page").is_visible_in_tree(), "opens at furnace")
	check(ui.material_rows.size() == 16 and ui.get_node_or_null("%Flip") == null, "whole inventory and no legacy item switch")
	for id in MATERIALS.ids():
		var row: Button = ui.material_rows[id].button
		check(row.tooltip_text.contains(MATERIALS.QUALITY_NAMES[MATERIALS.quality_of(id)]), "material quality " + id)
	check(ui.material_rows.fire_powder.button.has_focus(), "keyboard focuses stocked ingredient")
	tap(KEY_SPACE)
	click(ui.material_rows.fire_powder.button)
	check(ui.selected_materials == ["fire_powder","fire_powder"] and pot.disabled, "invalid pair cannot brew")
	var before := profile.snapshot()
	tap(KEY_ENTER)
	tap(KEY_B)
	tap(KEY_F)
	check(profile.snapshot() == before and pot.disabled and not ui.skill_page.visible, "invalid / retired shortcuts spend nothing")
	await process_frame
	click(ui.slot_buttons[1], MOUSE_BUTTON_RIGHT)
	check(ui.selected_materials == ["fire_powder",""], "right-click withdraws")
	ui.slot_buttons[0].grab_focus()
	tap(KEY_DELETE)
	check(ui.selected_materials == ["",""], "delete withdraws only focused slot")
	click(ui.material_rows.dew.button)
	var payload := {"workbench_material":"fire_powder"}
	check(ui.slot_buttons[1]._can_drop_data(Vector2.ZERO, payload), "tray accepts inventory drag")
	ui.slot_buttons[1]._drop_data(Vector2.ZERO, payload)
	check(ui.selected_materials == ["dew","fire_powder"] and ui.selected_skill == TEACH and not pot.disabled, "reversed ingredients resolve")
	check(ui.get_node("%Forecast").text.contains("？？？") and not ui.get_node("%Forecast").text.contains("火球"), "unknown preview hides the skill")
	check(ui.get_node("%Counters").text.contains("100%") and ui.forecast.max_batch == 3 and ui._units("fire_powder") == 1, "chance and amount match actual stock")
	var serial: int = ui.forecast.sequence
	key(KEY_ENTER,true)
	key(KEY_ENTER,true,true)
	key(KEY_ENTER,false)
	tap(KEY_ENTER)
	check(ui.stage == "pour" and profile.snapshot() == before, "pour and repeated Enter do not spend inventory")
	ui._process(1.0)
	tap(KEY_SPACE)
	check(ui.stage == "brew" and ui.receipt.buff == 0, "space skips the bonus")
	ui._process(2.4)
	ui._process(1.8)
	check(ui.stage == "receipt" and pot.disabled, "the receipt blocks a second brew")
	tap(KEY_ENTER)
	check(ui.receipt.learned and ui.receipt.skill == TEACH and ui.receipt.sequence == serial, "Enter actually brews the skill")
	check(profile.has_crafted_skill(TEACH) and ui.feedback.text.contains("火球"), "first success reveals name and discovery")
	check(profile.material_count("dew") == 2 and profile.material_count("fire_powder") == 7, "double and repeated key charged once")
	check(ui.stage == "idle" and ui.selected_materials == ["dew","fire_powder"], "return keeps both materials for the next batch")
	check(not book.is_visible_in_tree() and not ui.get_node("%Talent").is_visible_in_tree(), "codex and talent shortcuts are retired")
	click(ui.get_node("%Clear"))
	click(ui.material_rows.fire_powder.button)
	var offered := false
	for i in ui.pairing.size():
		if ui.pairing[i].id == "dew":
			offered = ui.pairing[i].known and ui.pair_buttons[i].is_visible_in_tree()
			click(ui.pair_buttons[i])
			break
	check(offered and ui.selected_skill == TEACH and profile.material_count("dew") == 2, "known pair preview fills the second socket without spending stock")
	tap(KEY_TAB)
	check(ui.potion_mode, "Tab opens potion recipes")
	tap(KEY_TAB)
	check(not ui.potion_mode and ui.selected_skill == TEACH, "Tab restores skill wheel and ingredients")
	ui._show_codex()
	check(ui.skill_page.is_visible_in_tree() and ui.skill_page.caption.text == "技能图鉴", "codex opens separately")
	var page = ui.skill_page
	var index := -1
	for i in page.list.item_count:
		if page.list.get_item_metadata(i) == TEACH:
			index = i
			break
	check(index >= 0, "crafted skill is in the codex")
	if index >= 0:
		page.list.select(index)
		page.list.item_selected.emit(index)
		check(page.title.text.contains("火球") and page.recipe_button.is_visible_in_tree(), "known entry offers recipe")
		page.recipe_button.pressed.emit()
		check(not page.visible and ui.selected_materials == ["fire_powder","dew"] and ui.selected_skill == TEACH, "codex refills in normal order")
		check(ui.get_node("%Forecast").text.contains("火球") and profile.material_count("fire_powder") == 7, "prefilling spends nothing")
	ui._show_codex()
	tap(KEY_ESCAPE)
	check(ui.get_node("Panel/Page").is_visible_in_tree(), "escape from codex restores furnace")
	check(ui.get_node_or_null("%LowFlash") == null, "flash control belongs only to game settings")
	var settings := root.get_node("GameSettings")
	settings.write_value("graphics","workshop_low_flash",true)
	check(ui.get_node("%Pot").reduced, "the workshop reflects reduced flash")
	settings.reset_section("graphics")
	check(not ui.get_node("%Pot").reduced, "reset restores full effects")
	for viewport_size in [Vector2i(960,540),Vector2i(1280,720),Vector2i(1600,1000),Vector2i(1920,1080)]:
		root.size = viewport_size
		await process_frame
		await process_frame
		var frame := root.get_visible_rect().grow(2)
		for path in ["%Header","%Codex","%Brew","%Tray0","%Feedback","%BagHint","%Count","%Counters"]:
			var node: Control = ui.get_node(path)
			var bounds := node.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, node.size)
			check(frame.encloses(bounds), "%s fits %s" % [path,viewport_size])
			if path in ["%Count","%Counters"]:
				check(node.get_global_transform_with_canvas().get_scale().is_equal_approx(Vector2.ONE),
						"%s uses native viewport text size at %s" % [path, viewport_size])
	tap(KEY_ESCAPE)
	check(not ui.visible, "escape closes furnace")
	ui.free()
	await preload("res://tests/support/release_fixture.gd").finish(self)
	print("WORKSHOP_UI_SMOKE checks=%d failures=%d" % [checks,failures])
	quit(0 if failures == 0 else 1)
