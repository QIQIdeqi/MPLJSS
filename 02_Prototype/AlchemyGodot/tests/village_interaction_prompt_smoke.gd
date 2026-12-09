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
	var move := InputEventMouseMotion.new()
	move.position = point
	root.push_input(move, true)
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = point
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
	check(prompt.visible and prompt.key_view.text == "F" and prompt.action_text == "对话" and field.hint.visible and field.hint.text == "WASD 移动   ·   Q 炼金工房",
		"F and action stay in the contextual pill; corner movement hint stays independently")
	var anchor: Dictionary = field.village_view.world_view.project_town_action_anchor("npc_villager_01")
	check(prompt.object_anchor.is_equal_approx(anchor.point) and absf(prompt.get_rect().get_center().y - anchor.point.y) < 1.0
		and prompt.position.x > anchor.point.x, "pill sits beside NPC body, not HUD or head labels")
	press_f()
	check(field.town_speech.npc_id == "npc_villager_01", "keyboard still dispatches the same candidate")
	await process_frame
	mouse_click(prompt.get_rect().get_center())
	check(field.town_speech.npc_id == "npc_villager_01" and field.town_speech.message == "先去西北药屋。", "real pointer click triggers the same NPC reply")
	position_at(villager.location + Vector2(224, 100))
	check(not prompt.visible, "walking away removes the old prompt")
	position_at(field.GATE)
	check(prompt.visible and prompt.action_text == "雾门" and field.hint.visible and field.hint.text == "WASD 移动   ·   Q 炼金工房",
		"fog-gate prompt is attached to the gate rather than the persistent corner hint")
	position_at(Vector2(341, 229))
	position_at(field.town_dialogue_at(&"V01").location)
	check(prompt.visible and prompt.action_text == "对话", "entering the cottage shows the captain's prompt beside him")
	press_f()
	check(field.active_dialogue != null and not prompt.visible and field.town_panel.visible,
		"actual AVG hides the prompt immediately")
	print("VILLAGE_INTERACTION_PROMPT checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))
