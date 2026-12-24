extends SceneTree
## Reproduces real F-flow effects when consecutive story actions settle in the
## same frame, including rollback while an earlier presentation is pending.
const PLAN := preload("res://scripts/story_workbench/plan.gd")
const RUNTIME := preload("res://scripts/story_workbench/quest_runtime.gd")
const PROFILE_ACTIONS := preload("res://scripts/story_workbench/profile_actions.gd")

var checks := 0
var failures := 0
var field
var save_path := "user://story_ui_commit_%d.cfg" % OS.get_process_id()
var shop_requests: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, words: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(words)


func _key(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event)


func _run() -> void:
	var plan := load("res://stories/town_quest_plan.tres").duplicate(true) as PLAN
	plan.find_avg_step("V04")["after_actions"].append({
		"uid":"test_shop", "kind":"shop", "id":"fixture_shop", "on":"natural"})
	plan.interaction_buttons.append({
		"id":"continue_teaching", "label":"继续", "action":{"kind":"submit_task", "id":"next_class"}})
	# Place the fixture immediately after the teaching scene, before the C02 gate.
	plan.find_npc("npc_raziel_bench")["interaction_button_ids"] = ["continue_teaching"]
	var steps: Array = plan.chapters[0].steps
	steps.insert(steps.find(plan.find_task("V04")) + 1,
		{"id":"next_class", "when":{"kind":"interaction", "id":"continue_teaching"}})
	_check(plan.validate().is_empty(), "isolated configuration validates")
	var state := ConfigFile.new()
	var runtime := RUNTIME.new()
	var store := ProfileStore.new()
	store.setup(state, save_path)
	runtime.setup(plan, state, {"grant_materials":PROFILE_ACTIONS.grant_materials}, {"profile_store":store})
	runtime.refresh()
	runtime.complete_avg_step("V01")
	runtime.complete_avg_step("V02")
	runtime.set_fact("c01_cleared")
	runtime.refresh()
	runtime.complete_avg_step("V03")
	_check(store.save_profile(), "seed state at the final tutorial dialogue")
	field = load("res://scenes/levels/village_greyford.tscn").instantiate()
	field.save_path = save_path
	field.story_plan = plan
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	field.story_shop_requested.connect(func(npc: String, shop: String) -> void: shop_requests.append([npc, shop]))
	field.player.position = Vector2(341, 218)
	field.update_town(0.25)
	field.player.position = plan.find_avg_step("V04")["position"]
	field.update_town(0.15)
	field.update_town(0.15)
	_key(&"interact")
	var opened: bool = field.active_dialogue != null and field.active_dialogue.id == &"V04"
	_check(opened, "real F opens the tutorial AVG")
	if opened:
		for page: int in range(field.active_dialogue.lines.size()):
			_key(&"interact")
			_check(field.town_page == page and not field.town_done(&"V04"), "revealing a line cannot commit the teaching scene")
			_key(&"interact")
	_check(field.story_quest.avg_step_done("V04") and not field.workbench_ui.visible,
		"first input has already saved V04 and queued its presentation")
	_check(field.story_quest.can_use_interaction_button("continue_teaching"), "the new linked button is ready before the deferred frame")
	field.profile_store.save_path = "user://missing_story_action_directory/blocked.cfg"
	_key(&"interact")
	_check(not field.story_quest.quest_done("next_class") and "保存失败" in field.town_notice.line.text,
		"a second real F fails to save, so the next task is still pending")
	field.profile_store.save_path = save_path
	await process_frame
	await process_frame
	_check(field.workbench_ui.visible, "rollback of the second input does not cancel the first committed workshop opening")
	_check(shop_requests == [["npc_raziel_bench", "fixture_shop"]],
		"shop triggered from after-AVG carries the same active NPC ID as a button")
	for suffix: String in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(save_path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path + suffix))
	print("STORY_ACTION_UI_TRANSACTION: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
