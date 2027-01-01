extends SceneTree
## Drives NPC buttons with the player's ordinary F input in a real village.
const PLAN := preload("res://scripts/story_workbench/plan.gd")
const RUNTIME := preload("res://scripts/story_workbench/quest_runtime.gd")
const PROFILE_ACTIONS := preload("res://scripts/story_workbench/profile_actions.gd")
const EXECUTOR := preload("res://scripts/story_workbench/action_executor.gd")
const ICON := "res://art/coin.png"
const DESK := Vector2(585, 394)
const WORKSHOP := Vector2(755, 398)
var field
var checks := 0
var failures := 0
var path := ""


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, words: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(words)


func _press() -> void:
	var input := InputEventAction.new()
	input.action = &"interact"
	input.pressed = true
	root.push_input(input)


func _check_reply(who: String, detail: String) -> void:
	_check(field.active_dialogue != null and not field.town_avg_playing and field.town_panel.visible
		and field.town_panel.speaker.text == who and field.town_panel.line.text == "新的村内公告。", detail)
	_press()
	_press()
	_check(field.active_dialogue == null and not field.player.locked, "a button reply closes without changing tasks")


func _at(point: Vector2) -> void:
	field.player.position = point
	field.update_town(0.13)
	field.update_town(0.13)
	for frame in 14:
		field.village_view.world_view.update_view(0.1)
	field.refresh_town_interaction_prompt()


func _choose(index: int) -> void:
	if is_instance_valid(field.town_interaction_menu):
		field.town_interaction_menu.hide()
		field.town_interaction_menu.id_pressed.emit(index)


func _run() -> void:
	var plan := load("res://stories/town_quest_plan.tres").duplicate(true) as PLAN
	plan.interaction_buttons.append({"id":"qa_notice", "label":"布告", "icon":ICON, "action":{"kind":"notice", "text":"新的村内公告。"}})
	plan.interaction_buttons.append({"id":"qa_file_form", "label":"交申请", "action":{"kind":"submit_task", "id":"qa_file"}})
	plan.npcs.append({"id":"qa_clerk", "name":"登记员", "position":DESK,
		"interaction_button_ids":["qa_notice","qa_file_form"]})
	plan.npcs.append({"id":"qa_alchemy", "name":"工房入口", "position":WORKSHOP,
		"interaction_button_ids":["open_alchemy_workshop"]})
	var colliding_station := Vector2(679, 505)
	var gate_named_station := Vector2(451, 498)
	plan.npcs.append({"id":"qa_collision", "name":"工匠", "position":colliding_station,
		"interaction_button_ids":["qa_notice"]})
	plan.npcs.append({"id":"gate", "name":"花匠", "position":gate_named_station,
		"interaction_button_ids":["qa_notice"]})
	plan.avgs.append({"id":"qa_unused_avg", "steps":[
		{"id":"qa_collision", "npc_id":"qa_clerk", "position":DESK, "speakers":["登记员"], "lines":["无关对话。"]},
		{"id":"gate", "npc_id":"qa_clerk", "position":DESK, "speakers":["登记员"], "lines":["同名的对话步骤。"]},
	]})
	plan.chapters.append({"id":"qa_paperwork", "steps":[
		{"id":"qa_arrive", "when":{"kind":"fact","id":"qa_can_file"}},
		{"id":"qa_file", "target_id":"qa_clerk", "when":{"kind":"interaction","id":"qa_file_form"}},
	]})
	_check(plan.validate().is_empty(), "production and configured button fixture validate")
	var detached := plan.duplicate(true) as PLAN
	detached.find_npc("qa_clerk")["interaction_button_ids"] = ["qa_notice"]
	_check(not detached.validate().is_empty(), "validation rejects a task button with no village host")
	var unrelated := plan.duplicate(true) as PLAN
	unrelated.find_interaction_button("qa_file_form")["action"]["id"] = "qa_arrive"
	_check(not unrelated.validate().is_empty(), "validation rejects a button pointing at a non-opt-in task")
	path = "user://story_buttons_qa_%d.cfg" % OS.get_process_id()
	field = load("res://scenes/levels/village_greyford.tscn").instantiate()
	field.story_plan = plan
	field.save_path = path
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	_at(colliding_station)
	field.town_notice.line.text = ""
	_press()
	_check_reply("工匠", "an NPC ID matching a different AVG step still routes its own button")
	_at(gate_named_station)
	field.town_notice.line.text = ""
	_press()
	_check_reply("花匠", "actor named gate still opens its dialogue")
	_check(not field.entry_select_ui.visible, "actor named gate does not open the fog gate")
	_at(WORKSHOP)
	_press()
	_check(field.workbench_ui.visible and not field.town_done(&"V04"),
		"bound workshop button opens before teaching without advancing the story")
	field.workbench_ui.close()
	var runtime := RUNTIME.new()
	var no_presentation := func(_action: Dictionary, _context: Dictionary) -> Dictionary:
		return EXECUTOR.result(EXECUTOR.DONE)
	runtime.setup(plan, field.save, {
		"grant_materials":PROFILE_ACTIONS.grant_materials,
		"unlock_recipe":PROFILE_ACTIONS.unlock_recipe,
		"notice":no_presentation,
		"workshop":no_presentation,
	}, {"profile_store":field.profile_store})
	runtime.refresh()
	runtime.complete_avg_step("V01")
	runtime.complete_avg_step("V02")
	runtime.set_fact("c01_cleared")
	runtime.refresh()
	runtime.complete_avg_step("V03")
	_check(runtime.complete_avg_step("V04", "skip"), "isolated fixture reaches taught state using canonical profile actions")
	runtime.set_fact("c02_cleared")
	runtime.refresh()
	_check(runtime.complete_avg_step("V05", "skip") and runtime.active_step().get("id") == "qa_arrive",
		"the fixture reaches the paperwork chapter after the last village conversation")
	_at(WORKSHOP)
	_press()
	_check(field.workbench_ui.visible, "same F button opens real workshop after teaching")
	field.workbench_ui.close()
	_at(field.GATE)
	_press()
	_check(field.entry_select_ui.visible, "real fog gate still opens when both actor and AVG step are named gate")
	field.entry_select_ui.close()
	_at(DESK)
	_check(field.town_candidate == &"qa_clerk" and field.town_prompt.visible and field.town_prompt.key_view.text == "F"
		and field.town_prompt.action_text.is_empty() and "布告" not in field.hint.text,
		"proximity shows only the action key, without revealing the notice")
	_check(not field.town_prompt.icon_view.visible and not field.town_prompt.action_view.visible,
		"single-choice proximity hides the authored icon and label")
	_press()
	_check_reply("登记员", "single configured button runs directly")
	_check(field.town_interaction_menu == null, "single-choice dialogue skips the popup")
	_check(not field.story_quest.use_interaction_button("qa_file_form")
		and not field.story_quest.emit_event("interaction", "qa_file_form"),
		"inactive task cannot be forced by a stale button or world event")
	runtime.setup(plan, field.save)
	runtime.set_fact("qa_can_file")
	runtime.refresh()
	_at(DESK)
	_press()
	var popup: PopupMenu = field.town_interaction_menu
	if popup == null:
		_check(false, "eligible actions open the real multi-choice menu")
		_finish()
		return
	_check(popup.item_count == 2 and popup.get_item_text(0) == "布告" and popup.get_item_text(1) == "交申请",
		"eligible actions retain the NPC's configured order")
	_check(popup.get_item_icon(0) != null and popup.get_item_icon(0).resource_path == ICON,
		"popup displays the bound catalog icon")
	popup.hide()
	await process_frame
	await process_frame
	popup.id_pressed.emit(1)
	_check(field.town_menu_choices.is_empty() and not field.story_quest.quest_done("qa_file"),
		"a dismissed popup discards old options and cannot submit the task later")
	_at(DESK)
	_press()
	field.player.position = Vector2(100, 550)
	_choose(1)
	_check(not field.story_quest.quest_done("qa_file"), "a stale popup cannot act remotely")
	_at(DESK)
	_press()
	field.profile_store.save_path = "user://no_such_story_button_directory/blocked.cfg"
	_choose(1)
	_check(not field.story_quest.quest_done("qa_file") and "保存失败" in field.town_notice.line.text,
		"task action save failure rolls back the condition and completion for retry")
	field.profile_store.save_path = path
	_at(DESK)
	_press()
	_choose(1)
	_check(field.story_quest.quest_done("qa_file") and not field.story_quest.can_use_interaction_button("qa_file_form"),
		"successful F menu choice durably completes only its eligible linked task")
	var persisted := ConfigFile.new()
	_check(persisted.load(path) == OK, "read actual village save")
	var saved: Dictionary = persisted.get_value(RUNTIME.SAVE_SECTION, RUNTIME.STATE_KEY, {})
	_check(saved.get("version") == RUNTIME.SAVE_VERSION and saved.get("completed_task_ids", {}).get("qa_file", false)
		and not persisted.has_section("town_story"), "task button uses only the new versioned narrative save")
	_finish()


func _finish() -> void:
	for suffix: String in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("STORY_INTERACTION_BUTTONS_SMOKE: %d checks, %d failed" % [checks, failures])
	quit(0 if failures == 0 else 1)
