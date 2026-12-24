extends SceneTree
## Drive one-line replies through the same input and panel as campaign dialogue.
const SCENE := "res://scenes/levels/village_greyford.tscn"
var checks := 0
var failures := 0
var village: Node2D
var panel: CanvasLayer

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, text: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("VILLAGE_SHORT_DIALOGUE " + text)

func act(key: StringName) -> void:
	var event := InputEventAction.new()
	event.action = key
	event.pressed = true
	root.push_input(event)

func place(point: Vector2) -> void:
	village.player.position = point
	village.update_town(0.18)
	village.update_town(0.18)
	for frame in 14:
		village.village_view.world_view.update_view(0.1)

func check_reply(who: String, text: String) -> void:
	expect(panel.visible and village.active_dialogue != null and not village.town_avg_playing
		and panel.speaker.text == who and panel.line.text == text, who + " speaks in the shared dialogue panel")
	expect(village.player.locked and not village.town_notice.visible and not village.town_prompt.visible
		and not village.status.visible and not village.talent_button.visible, "dialogue owns input and clears exploration controls")

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	village = (load(SCENE) as PackedScene).instantiate()
	root.add_child(village)
	current_scene = village
	await process_frame
	village.set_physics_process(false)
	village.player.set_physics_process(false)
	panel = village.town_panel
	var before: Dictionary = village.profile_store.snapshot()
	place(village.GATE)
	act(&"interact")
	check_reply("留守士兵", "外面危险，现在千万别出去。")
	expect(not village.entry_select_ui.visible and panel.cast.has_node("guard"), "guard keeps his own identity at the locked gate")
	act(&"alchemy")
	expect(not village.workbench_ui.visible and panel.visible, "Q cannot open the workshop mid-reply")
	act(&"interact")
	expect(panel.line.visible_characters == -1 and panel.visible, "first press reveals the whole reply")
	act(&"interact")
	expect(not panel.visible and not village.player.locked and village.status.visible, "second press returns control")
	var guard: Resource = village.town_dialogue_at(&"npc_guard_stay")
	place(guard.location)
	check_reply("留守士兵", "高台雾门先别去，有事先问村里的乡亲。")
	act(&"ui_cancel")
	village.update_town(5.0)
	expect(village.active_dialogue == null and not village.player.locked, "standing beside the guard cannot trap the player")
	var villager: Resource = village.town_dialogue_at(&"V02")
	place(villager.location + Vector2(35, 0))
	act(&"interact")
	check_reply("村民", "队长在西北边的药屋，你先去找他。")
	expect(panel.cast.has_node("villager"), "the villager uses the campaign portrait")
	village.update_town(5.0)
	expect(panel.visible and village.player.locked, "a line waits for input instead of expiring")
	panel.skip.pressed.emit()
	act(&"interact")
	check_reply("村民", "先去西北药屋。")
	act(&"ui_cancel")
	var npc: Dictionary = village.story_npcs.rows["npc_villager_01"]
	village._dispatch_story_interaction(npc, {"id":"demo", "action":{"kind":"notice","text":"这里闻起来像雨。","speaker":"player"}})
	check_reply("莉莉塔", "这里闻起来像雨。")
	expect(panel.cast.has_node("lilita") and not panel.cast.has_node("villager"), "authored speaker overrides the host")
	act(&"ui_cancel")
	village._dispatch_story_interaction(npc, {"id":"demo", "action":{"kind":"notice","text":"系统提示","speaker":"system"}})
	expect(not panel.visible and village.town_notice.visible, "explicit system messages stay in the banner")
	place(village.cottage.DOOR + Vector2.DOWN * 12.0)
	place(village.cottage.DOOR + Vector2.UP * 20.0)
	place(village.town_dialogue_at(&"V04").location)
	act(&"interact")
	expect(village.workbench_ui.visible and not panel.visible, "workbench access keeps priority over the optional book line")
	village.workbench_ui.close()
	village.show_town_locked_hint(&"V04")
	check_reply("莉莉塔", "药台上放着一本旧书。先应付队长吧。")
	act(&"ui_cancel")
	expect(village.profile_store.snapshot() == before, "none of the replies commits story progress or rewards")
	print("VILLAGE_SHORT_DIALOGUE checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))
