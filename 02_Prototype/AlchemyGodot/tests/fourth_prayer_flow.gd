extends "res://tests/hd2d_alchemy_smoke.gd"
## Isolated real workbench. -- --migration-test [--forge-proof=/absolute/dir]
const SAMPLE := "愿火球像流星一样划过夜空"


func _point(at: Vector2) -> void:
	var hover := InputEventMouseMotion.new()
	hover.position = at
	hover.global_position = at
	root.push_input(hover, true)


func _center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size * 0.5)


func _click(control: Control) -> void:
	var at := _center(control)
	_point(at)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = down
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(event, true)


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)


func _capture(tag: String) -> void:
	await process_frame
	var ui = root.get_node("WorkbenchUI")
	var trigger: Button = ui.get_node("%Prayer")
	var fire: Button = ui.get_node("%Brew")
	var prompt = ui.prayer
	var edit: LineEdit = prompt.get_node("Frame/Wish")
	var cancel: Button = prompt.get_node("Frame/Cancel")
	var accept: Button = prompt.get_node("Frame/Confirm")
	if tag == "empty":
		_check(trigger.is_visible_in_tree() and fire.disabled, "empty inventory keeps brewing gated")
		_check(not ui.get_node("%Codex").is_visible_in_tree(), "ordinary workshop hides the codex")
		_click(trigger)
		_check(prompt.visible and edit.has_focus(), "click opens wish input")
		edit.insert_text_at_caret(SAMPLE)
		_key(KEY_ESCAPE)
		_check(not prompt.visible and ui.visible and trigger.has_focus(), "cancel returns to the same workshop")
		_check(edit.text.is_empty() and prompt.confirmed_wish().is_empty(), "cancel forgets draft")
		_click(ui.potion_tab)
		_check(ui.potion_mode and not trigger.is_visible_in_tree(), "no prayer for potion recipes")
		_click(ui.skill_tab)
		_check(trigger.is_visible_in_tree() and not ui.potion_mode, "back to skill recipes")
		return
	if tag == "success" or tag == "failure":
		_check(not trigger.is_visible_in_tree() and prompt.confirmed_wish().is_empty(), "result has no lingering prayer")
		return
	if tag != "known":
		return
	ui._process(0.94)
	await process_frame
	var profile: ProfileStore = ui.profile
	var before := profile.snapshot()
	var saved := profile.save.encode_to_text()
	var ingredients: Array = ui.selected_materials.duplicate()
	var brew_rect := Rect2(fire.get_global_transform_with_canvas().origin, fire.size * fire.get_global_transform_with_canvas().get_scale())
	var prayer_rect := Rect2(trigger.get_global_transform_with_canvas().origin, trigger.size * trigger.get_global_transform_with_canvas().get_scale())
	_check(prayer_rect.end.x + 6 <= brew_rect.position.x, "separate prayer and brew targets")
	_check(root.get_visible_rect().encloses(prayer_rect) and root.get_visible_rect().encloses(brew_rect), "both targets visible")
	_check(ui.pot.reduced and prompt._pulse == null, "low flash suppresses pulse")
	_point(Vector2(580, 300))
	await super("08-forge")
	_point(_center(trigger))
	await super("09-glint")
	_check(root.gui_get_hovered_control() == trigger, "prayer hover stays on prayer")
	_click(trigger)
	await process_frame
	_check(prompt.visible and edit.has_focus(), "wish owns keyboard")
	_check(root.get_visible_rect().encloses(prompt.get_node("Frame").get_global_rect()), "modal remains in viewport")
	edit.insert_text_at_caret(SAMPLE)
	await super("10-pray")
	_click(fire)
	_click(ui.potion_tab)
	_check(prompt.visible and not ui.potion_mode and ui.stage == "idle", "no click-through to brew or tabs")
	_key(KEY_TAB)
	_check(cancel.has_focus(), "cycle focus to cancel")
	_key(KEY_TAB)
	_check(accept.has_focus(), "cycle focus to confirm")
	_key(KEY_TAB)
	_check(edit.has_focus() and not ui.potion_mode, "focus wraps inside dialog")
	_click(accept)
	_point(Vector2(580, 300))
	await super("11-marked")
	_check(prompt.confirmed_wish() == SAMPLE and not prompt.visible and trigger.has_focus(), "confirmation marks this batch and returns focus")
	_check(profile.snapshot() == before and profile.save.encode_to_text() == saved, "no profile, receipt or inventory writes")
	_check(not trigger.accessibility_description.is_empty(), "active state exposed without relying on color")
	_key(KEY_ENTER)
	_check(prompt.visible and edit.text == SAMPLE and ui.stage == "idle", "keyboard reopens instead of brewing")
	edit.insert_text_at_caret("！")
	_click(cancel)
	_check(prompt.confirmed_wish() == SAMPLE, "cancel keeps last confirmation")
	_click(trigger)
	edit.select_all()
	_key(KEY_BACKSPACE)
	_key(KEY_ENTER)
	_check(not prompt.visible and prompt.confirmed_wish().is_empty() and trigger.accessibility_description.is_empty(), "empty confirmation clears the mark")
	_check(ui.selected_materials == ingredients and ui.stage == "idle", "editing cannot change ingredients or start a batch")
	_click(trigger)
	edit.insert_text_at_caret("  " + SAMPLE + "  ")
	_key(KEY_ENTER)
	_check(prompt.confirmed_wish() == SAMPLE and ui.stage == "idle", "trim and submit with enter")
	_check(profile.save.encode_to_text() == saved and profile.snapshot() == before, "all edits are local")
	_check(ui.find_children("*", "HTTPRequest", true, false).is_empty(), "no model transport in workshop")
	_click(ui.potion_tab)
	_check(ui.potion_mode and not trigger.is_visible_in_tree(), "potion mode has no active control")
	_click(ui.skill_tab)
	_check(not ui.potion_mode and prompt.confirmed_wish() == SAMPLE, "same skill batch survives a tab check")
	var units := profile.material_count("dew")
	profile.material_inventory.dew -= 1
	_click(fire)
	_check(ui.stage == "idle" and prompt.confirmed_wish() == SAMPLE and profile.material_count("dew") == units - 1, "stale stock recheck preserves pending input without settling")
	_click(fire)
	_check(ui.stage == "idle" and prompt.confirmed_wish()==SAMPLE and "祈祷服务" in ui.feedback.text, "unconfigured service never silently brews or forgets a wish")
	_check(profile.material_count("dew")==units-1 and profile.material_count("fire_powder")==9,"unconfigured brew has no charge")
	_click(trigger)
	edit.clear()
	_click(accept)
	_click(fire)
	_click(fire)
	_check(ui.stage == "pour" and not trigger.is_visible_in_tree() and prompt.confirmed_wish().is_empty(), "accepted skill batch clears the draft once")
	_check(profile.material_count("dew") == units - 1, "pour does not charge early")
	ui._process(1.0)
	ui._skip()
	ui._process(ui.CHANT_TIME)
	ui._process(0.7)
	_check(ui.receipt.ok and not ui.receipt.has("wish") and not profile.save.encode_to_text().contains(SAMPLE), "unchanged receipt and no saved text")
	_check(profile.material_count("dew") == units - 2 and profile.material_count("fire_powder") == 8, "single normal charge")
	_back_to_recipe(ui)
	_check(trigger.visible and prompt.confirmed_wish().is_empty(), "next batch starts clear")
	_click(trigger)
	edit.insert_text_at_caret(SAMPLE)
	_click(accept)
	ui.close()
	ui.open()
	ui.set_process(false)
	_check(not prompt.visible and prompt.confirmed_wish().is_empty() and edit.text.is_empty(), "closing forgets confirmed and unsent text")
