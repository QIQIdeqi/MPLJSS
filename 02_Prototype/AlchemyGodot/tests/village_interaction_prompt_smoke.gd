extends SceneTree

var field: Node2D
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, title: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(title)

func position_at(at: Vector2) -> void:
	field.player.position = at
	field.update_town(0.17)
	field.update_town(0.17)
	for frame in 13:
		field.village_view.world_view.update_view(0.1)
	field.refresh_town_interaction_prompt()

func press_f() -> void:
	var f := InputEventAction.new()
	f.action = &"interact"
	f.pressed = true
	field.town_input(f)

func mouse_click(point: Vector2) -> void:
	if DisplayServer.get_name() == "headless":
		root.notify_mouse_entered()
	var move := InputEventMouseMotion.new()
	move.position = point
	move.global_position = point
	root.push_input(move, true)
	await process_frame
	check(root.gui_get_hovered_control() == field.town_prompt, "pointer reaches the restored prompt (%s)" % root.gui_get_hovered_control())
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = point
		click.global_position = point
		root.push_input(click, true)

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	field = (load("res://scenes/levels/village_greyford.tscn") as PackedScene).instantiate()
	root.add_child(field)
	current_scene = field
	await process_frame
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	var prompt: Button = field.town_prompt
	check(not prompt.visible, "no F action to show before approaching a target")
	var villager: Resource = field.town_dialogue_at(&"V02")
	position_at(villager.location + Vector2(40, 4))
	check(prompt.visible and prompt.key_view.text == "F" and prompt.action_text.is_empty() and prompt.target_id == &"V02" and field.hint.visible and field.hint.text.begins_with("WASD 移动   ·   Q 工房"),
		"Only F stays in the contextual pill; corner movement hint stays independently")
	var anchor: Dictionary = field.village_view.world_view.project_town_action_anchor("npc_villager_01")
	check(prompt.object_anchor.is_equal_approx(anchor.point) and absf(prompt.get_rect().get_center().y - anchor.point.y) < 1.0
		and prompt.position.x > anchor.point.x, "pill sits beside NPC body, not HUD or head labels")
	press_f()
	check(field.active_dialogue != null and field.active_dialogue.npc_id == "npc_villager_01" and not prompt.visible,
		"keyboard dispatches the candidate and hides the prompt")
	field.finish_town_dialogue(false)
	position_at(villager.location + Vector2(40, 4))
	# The double-click guard uses wall clock time, independent of frame rate.
	var deadline := Time.get_ticks_msec() + 1000
	while field.town_dialogue_click_guarded() and Time.get_ticks_msec() < deadline:
		await process_frame
	check(not field.town_dialogue_click_guarded() and prompt.is_visible_in_tree(), "reply guard releases the prompt")
	await mouse_click(prompt.get_global_rect().get_center())
	check(field.active_dialogue != null and field.active_dialogue.npc_id == "npc_villager_01"
		and field.town_panel.line.text == "先去西北药屋。", "real pointer click triggers the same NPC reply (%s, %s)" % [
			field.active_dialogue, field.town_panel.line.text])
	field.finish_town_dialogue(true)
	position_at(villager.location + Vector2(224, 100))
	check(not prompt.visible, "walking away removes the old prompt")
	position_at(field.GATE)
	check(prompt.visible and prompt.action_text.is_empty() and prompt.target_id == field.town_fog_gate_handle and field.hint.visible and field.hint.text.begins_with("WASD 移动   ·   Q 工房"),
		"fog-gate prompt is attached to the gate rather than the persistent corner hint")
	position_at(Vector2(341, 229))
	position_at(field.town_dialogue_at(&"V01").location)
	check(prompt.visible and prompt.action_text.is_empty() and prompt.target_id == &"V01", "entering the cottage shows the captain's prompt beside him")
	press_f()
	check(field.active_dialogue != null and not prompt.visible and field.town_panel.visible,
		"actual AVG hides the prompt immediately")
	print("VILLAGE_INTERACTION_PROMPT checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))
