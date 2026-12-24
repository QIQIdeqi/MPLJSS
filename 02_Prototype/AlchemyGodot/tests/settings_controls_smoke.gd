extends SceneTree
## Isolated, real keyboard routing. No persisted profile or settings writes.
const CONTROLS := preload("res://scripts/settings/controls.gd")
class Fixture extends Node:
	var values := {}
	func read_value(_section: String, _key: String, _fallback: Variant) -> Variant:
		return values
	func write_value(_section: String, _key: String, next: Variant) -> void:
		values = next
		CONTROLS.apply(self)
	func reset_section(_section: String) -> void:
		values = {}
		CONTROLS.apply(self)

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, title: String) -> void:
	if not ok:
		failures += 1
		push_error(title)

func tap(key: Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = down
		root.push_input(event, true)

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var fixture := Fixture.new()
	root.add_child(fixture)
	CONTROLS.apply(fixture)
	var field = load("res://scenes/levels/village_greyford.tscn").instantiate()
	root.add_child(field)
	current_scene = field
	await process_frame
	var layer := CONTROLS.create_tab(fixture)
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(layer)
	paused = true
	check(CONTROLS.movement()=="WASD" and CONTROLS.label("world_map")=="M", "defaults")
	layer._buttons.interact.pressed.emit()
	tap(KEY_ESCAPE)
	check(not CONTROLS.capturing() and fixture.values.is_empty(), "cancel")
	layer._buttons.interact.pressed.emit()
	tap(KEY_F3)
	check(CONTROLS.capturing() and fixture.values.is_empty(), "debug keys reserved")
	var chord := InputEventKey.new()
	chord.keycode = KEY_CTRL
	chord.pressed = true
	chord.ctrl_pressed = true
	root.push_input(chord, true)
	chord.keycode = KEY_X
	root.push_input(chord, true)
	chord.keycode = KEY_CTRL
	chord.pressed = false
	root.push_input(chord, true)
	check(CONTROLS.capturing() and fixture.values.is_empty(), "discard Ctrl+X")
	tap(KEY_Q)
	check(CONTROLS.label("alchemy")=="F" and field.town_prompt.key_view.text=="Q", "swap + update live interaction UI")
	check(CONTROLS.story_hint("按 F 或 Q 开始炼药！")=="按 Q 或 F 开始炼药！", "authored prompts")
	layer._buttons.talent_tree.pressed.emit()
	tap(KEY_H)
	check(field.talent_button.text=="炼金天赋 [H]", "live town HUD")
	layer._buttons.world_map.pressed.emit()
	tap(KEY_U)
	var event := InputEventKey.new()
	event.pressed = true
	event.physical_keycode = KEY_U
	check(event.is_action_pressed("world_map"), "new atlas action")
	layer._buttons.move_left.pressed.emit()
	layer.hide()
	check(not CONTROLS.capturing(), "hiding releases capture")
	paused = false
	var npc: Resource = field.town_dialogue_at(&"V02")
	field.player.position = npc.location + Vector2(40,4)
	field.update_town(0.17)
	field.update_town(0.17)
	tap(KEY_Q)
	check(field.active_dialogue != null and field.active_dialogue.npc_id == "npc_villager_01"
			and field.town_panel.visible and field.town_panel.story.is_visible_in_tree(),
		"Q opens the village story panel after rebinding interact")
	tap(KEY_ESCAPE)
	field.update_town(0.17)
	fixture.reset_section("controls")
	check(field.town_prompt.key_view.text=="F" and CONTROLS.label("alchemy")=="Q" and CONTROLS.label("world_map")=="M", "restore")
	fixture.values = {"move_up":"bad"}
	CONTROLS.apply(fixture)
	check(CONTROLS.movement()=="WASD", "invalid save fallback")
	if not failures:
		print("CONTROLS_SMOKE_PASS")
	quit(1 if failures else 0)
