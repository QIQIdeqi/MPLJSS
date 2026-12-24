extends SceneTree
## 用 F6 共用的真实场景发送鼠标事件，不启用角色存档。

var checks := 0
var failures := 0
var panel
var stage


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("DIALOGUE FAIL " + detail)


func wait_frames(n: int) -> void:
	for i in n:
		await process_frame


func shot(title: String) -> void:
	var directory := OS.get_environment("DIALOGUE_FRAMES")
	if directory.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(directory.path_join(title + ".png")) == OK, title)


func click(at := Vector2(12, 18)) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = pressed
		root.push_input(event, true)


func run() -> void:
	Engine.max_fps = 60
	var preview: Node = load("res://tests/preview/story_dialogue.tscn").instantiate()
	root.add_child(preview)
	panel = preview.get_node("Interface/TownDialogue")
	stage = panel.story
	var cast: Control = panel.cast
	check(stage.is_visible_in_tree() and cast.get_child_count() == 1, "first actor alone")
	check(cast.get_child(0).position.x < 0, "entrance from the left")
	await wait_frames(24)
	check(panel.line.visible_characters > 0 and panel.line.visible_characters < panel.line.text.length(), "typing")
	click()
	check(panel.line.visible_characters == -1 and panel.speaker.text == "莉莉塔", "first click reveals")
	var fixed: Vector2 = cast.get_child(0).position
	click(Vector2(1262,700))
	check(panel.line.visible_characters == 0 and panel.speaker.text == "格蕾丝", "second click advances")
	check(cast.get_child(1).position.x >= 1280, "entrance from the right")
	await wait_frames(24)
	click()
	await shot("01-pair")
	var right: Vector2 = cast.get_child(1).position
	click()
	check(cast.get_child(2).position.x < 0, "third actor enters on left")
	await wait_frames(24)
	click()
	var captain: TextureRect = cast.get_node("captain")
	var lilita: TextureRect = cast.get_node("lilita")
	var third := captain.position
	check(lilita.position == fixed and lilita.self_modulate.v < 0.4 and captain.get_index() > lilita.get_index(), "covered at fixed position")
	await shot("02-cover")
	click()
	await wait_frames(24)
	click()
	check(lilita.get_index() > captain.get_index() and lilita.self_modulate == Color.WHITE and captain.self_modulate.v < 0.4, "speaker back in front")
	check(lilita.position == fixed and cast.get_node("grace").position == right and captain.position == third, "no teleporting")
	await shot("03-return")
	var button_center: Vector2 = panel.skip.get_global_rect().get_center()
	click(button_center)
	check(panel.speaker.text == "检察官" and panel.line.visible_characters == 0, "Skip goes directly to a fresh group")
	click()
	click()
	await wait_frames(24)
	click()
	check(cast.has_node("royal_alchemist") and cast.has_node("inspector"), "new pair")
	await shot("04-royal")
	click()
	check(not cast.visible and panel.speaker.text.is_empty(), "narration between lines")
	await wait_frames(24)
	click()
	await shot("05-narration")
	click(button_center)
	# 直接使用 V05 正式台词，检测两侧人物反复切层。
	for index in 7:
		await wait_frames(24)
		panel.reveal_page()
		match index:
			1:
				await shot("06-villagers")
			2:
				check(cast.has_node("captain_wounded") and not cast.has_node("captain"), "wounded outfit")
				await shot("07-wounded")
			6:
				check(cast.get_child_count() == 4 and cast.get_node("lilita").position.x > 640, "V05 four actors keep both sides")
				await shot("08-crowd")
		click()
	panel.reveal_page()
	click()
	await wait_frames(24)
	panel.reveal_page()
	await shot("09-book")
	panel.hide()
	check(not stage.is_visible_in_tree() and cast.get_child_count() == 0, "close removes all layers")
	panel.begin_story(["","旧书","莉莉塔","拉结尔"])
	panel.show_page("", "天亮了。")
	check(not cast.visible and cast.get_child_count() == 0, "blank speaker consumes no slot")
	panel.show_page("旧书", "别碰！")
	panel.show_page("莉莉塔", "书会说话？")
	panel.show_page("拉结尔", "当然。")
	await wait_frames(24)
	check(cast.get_child_count() == 2 and cast.get_node("raziel").position.x < 500, "true first speaker on left, book alias deduplicated")
	check(panel.line.visible_characters == -1, "typing completes without input and waits")
	var long_text := "药柜里还缺一味近郊草药。我先去采回来，再等她消息。".repeat(14)
	panel.show_page("莉莉塔", long_text)
	var read := ""
	for i in 12:
		if not panel.reveal_page():
			break
		check(panel.line.get_line_count() <= 3, "long dialogue fits the text area")
		read += panel.line.text
		if not panel.reveal_page():
			break
	check(read == long_text, "paging keeps every character")
	panel.hide()
	panel.begin_story(["普通交谈"])
	panel.show_page("普通交谈", "日安。")
	check(stage.is_visible_in_tree() and panel.line.visible_characters == 0 and cast.get_child_count() == 0,
		"a speaker without artwork uses the same typewriter and never borrows a portrait")
	check(not panel.has_node("Background") and not panel.has_node("Lines"), "the old panel is gone")
	preview.queue_free()
	await wait_frames(2)
	print("STORY_DIALOGUE checks=", checks, " failures=", failures)
	quit(int(failures > 0))
