extends SceneTree

const SCENE := "res://scenes/levels/village_greyford.tscn"
const CATALOG := preload("res://scripts/story_workbench/action_catalog.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, text: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("VILLAGE_SPEECH: " + text)

func act(village: Node2D, key: StringName) -> void:
	var event := InputEventAction.new()
	event.action = key
	event.pressed = true
	village.town_input(event)

func place(village: Node2D, point: Vector2) -> void:
	village.player.position = point
	village.update_town(0.18)
	village.update_town(0.18)
	for frame in 14:
		village.village_view.world_view.update_view(0.1)
	village.refresh_town_speech()

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var village := (load(SCENE) as PackedScene).instantiate()
	root.add_child(village)
	current_scene = village
	await process_frame
	village.set_physics_process(false)
	village.player.set_physics_process(false)
	var speech: Control = village.town_speech
	var view: Node3D = village.village_view.world_view
	expect(speech != null and not speech.visible and speech.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"village mounts passive single-line speech view")
	place(village, village.GATE)
	act(village, &"interact")
	expect(village.town_candidate == &"gate" and speech.visible and speech.npc_id == "npc_guard_stay"
			and speech.message == "外面危险，现在千万别出去。" and not speech.from_player,
		"locked fog gate warning belongs to the stay-behind guard")
	expect(not village.town_notice.visible and not village.entry_select_ui.visible
			and village.active_dialogue == null and is_zero_approx(view.dialogue_camera_amount)
			and speech.anchor.is_equal_approx(view.project_speech_head("npc_guard_stay", false)),
		"guard warning has no system banner, modal, or dialogue camera and follows the projected NPC")
	village.town_prompt.pressed.emit()
	expect(speech.visible and speech.npc_id == "npc_guard_stay" and speech.message == "外面危险，现在千万别出去。",
		"clicking the prompt uses the same locked gate guard warning")
	var villager: Resource = village.town_dialogue_at(&"V02")
	place(village, villager.location + Vector2(35, 0))
	act(village, &"interact")
	expect(speech.visible and speech.npc_id == "npc_villager_01" and not speech.from_player and not village.town_notice.visible,
		"F on villager speaks on the villager, not the system toast")
	expect(speech.anchor.is_equal_approx(view.project_speech_head("npc_villager_01", false)) and speech.body.end.y < speech.anchor.y,
		"NPC speech sits above actual sprite head")
	expect(village.active_dialogue == null and not village.player.locked, "bubble does not start AVG or lock movement")
	var first := String(speech.message)
	act(village, &"interact")
	expect(speech.message != first and speech.duration < 2.2, "repeat F replaces bubble with short reply")
	var copied_button := {"id":"demo","action":{"kind":"notice","text":"这里闻起来像雨。","speaker":"player"}}
	expect(CATALOG.validate_shape(CATALOG.button_action(copied_button), "button").is_empty(), "workbench accepts an explicit player speaker")
	village._dispatch_story_interaction(village.story_npcs.rows["npc_villager_01"], copied_button)
	expect(speech.visible and speech.from_player and speech.anchor.is_equal_approx(view.project_speech_head("", true)),
		"the same NPC button can instead make the player speak")
	var old_anchor: Vector2 = speech.anchor
	place(village, village.player.position + Vector2(38, 16))
	expect(speech.visible and speech.anchor.is_equal_approx(view.project_speech_head("", true)) and not speech.anchor.is_equal_approx(old_anchor),
		"speaker projection updates as the character and camera move")
	village.show_town_notice("系统提示")
	expect(not speech.visible and village.town_notice.visible, "genuine system notices use the new screen banner")
	# Cross the actual V2 threshold rather than an old absolute map point.
	place(village, village.cottage.DOOR + Vector2.DOWN * 12.0)
	place(village, village.cottage.DOOR + Vector2.UP * 20.0)
	expect(village.cottage.interior_t == 1.0, "speech test reaches the medicine house")
	place(village, village.town_dialogue_at(&"V04").location)
	act(village, &"interact")
	# The live plan now opens the workbench here from the start of a game.
	# Its optional locked-story bark still belongs to Lilita.
	expect(village.workbench_ui.visible and not speech.visible, "the workbench takes priority over the optional book bark")
	village.workbench_ui.close()
	village.show_town_locked_hint(&"V04")
	expect(speech.from_player and "旧书" in speech.message, "reading a silent book is Lilita's own line")
	place(village, village.town_dialogue_at(&"V01").location)
	act(village, &"interact")
	expect(village.active_dialogue != null and village.town_panel.visible and not speech.visible,
		"multi-line AVG still opens its panel and clears the bubble")
	village.finish_town_dialogue(false)
	village.show_town_speech("这是一条稍长的村庄对话，用来确认气泡换行之后不会截掉最后几个字。", "", true, 2.2)
	speech.place(Vector2(20, 145), 12.0)
	expect(speech.visible and speech.body.position.x >= 12 and speech.body.size.y > 45 and speech.tip.x < 30.0,
		"long multiline bubble stays on screen and holds its tail at the speaker")
	speech.advance(10)
	expect(not speech.visible and speech.message.is_empty(), "timed speech fades then clears")
	print("VILLAGE_SPEECH_BUBBLE checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))
