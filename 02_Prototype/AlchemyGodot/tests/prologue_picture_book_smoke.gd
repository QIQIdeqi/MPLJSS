extends SceneTree
## Reads the saved production resources; simulates the shared player without real-time waits.
## No ResourceSaver, profile store, or player-save writes are used by this test.

const Player = preload("res://scripts/picture_book/player.gd")
const Book = preload("res://scripts/picture_book/book.gd")
const Page = preload("res://scripts/picture_book/page.gd")
const Story = preload("res://scripts/story_workbench/plan.gd")
const BOOK_PATH := "res://picture_books/prologue/prologue.tres"
const STORY_PATH := "res://stories/town_quest_plan.tres"
const SOURCE := "res://../../00_Doc/美术/序章绘本/storyboard/P00_十一画.md"
const LINE_GROUPS := [["很久很久以前，人们在这片土地上过着安稳的日子。"], ["那时，我最先记住的是妈妈的笑。"], ["妈妈会照顾生病的邻居，用草药让他们好起来。"], ["我要成为妈妈那样的人！但是照猫画虎还是搞砸了。"], ["妈妈教我辨识草药，先看叶子再看根茎。"], ["后来，远方传来了坏消息。人们说，是巫术打破了这片土地的平衡。"], ["村里一些人开始叫她魔女。", "\"那个捡来的孩子还叫她妈妈。\"", "\"那一定是巫术！嗨呀，她看过来了！\""], ["不知从哪里出来的魔物越来越多。如今商队得雇人护送，有的人干脆不走了。"], ["士兵开始找他们口中的魔女。后来，连买药的人也得报上名字。"], ["那晚她还没睡。我以为她明天会晚一点起床。"], ["妈妈，你看！我配出来了！", "妈妈？"], ["把线索都翻出来！", "魔女格蕾丝在哪？"]]

var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		push_error("PROLOGUE: " + message)
	return condition

func run() -> void:
	if not expect(ResourceLoader.exists(BOOK_PATH) and ResourceLoader.exists(STORY_PATH), "saved book and story resources exist"):
		quit(1)
		return
	var book: Resource = ResourceLoader.load(BOOK_PATH, "", ResourceLoader.CACHE_MODE_IGNORE)
	var story: Resource = ResourceLoader.load(STORY_PATH, "", ResourceLoader.CACHE_MODE_IGNORE)
	if not expect(book != null and book.get_script() == Book and story != null and story.get_script() == Story, "resources use the shared book and story models"):
		quit(1)
		return
	var book_hash := FileAccess.get_sha256(BOOK_PATH)
	var story_hash := FileAccess.get_sha256(STORY_PATH)
	expect(book.validate().is_empty(), "production book validates")
	expect(story.validate().is_empty(), "production story plan validates its persisted book references")
	expect(book.text_shadow_color.a <= 0.3, "P00 uses a low-opacity shadow")
	var defaults: Resource = Book.new()
	defaults.pages.append(Page.new())
	expect(defaults.background_color == Color("18212b") and defaults.text_shadow_color == Color(0, 0, 0, 0.85), "old books retain the dark background and black 85-percent text-shadow defaults")
	expect(defaults.resolve(0).text_shadow_color == defaults.text_shadow_color, "resolved page exposes the backward-compatible shadow style")
	if not expect(book.pages.size() == LINE_GROUPS.size(), "production opening has twelve authored pages"):
		quit(1)
		return
	expect(Story.STARTUP_BOOK_ID == "P00" and story.book_path(Story.STARTUP_BOOK_ID) == BOOK_PATH, "unified workbench P00 is the one runtime startup reference")
	var source_text := FileAccess.get_file_as_string(ProjectSettings.globalize_path(SOURCE).simplify_path())
	expect(not source_text.is_empty(), "authoritative storyboard exists")
	var hold_total := 0.0
	var entry_total := 0.0
	for i in book.pages.size():
		var page: Resource = book.pages[i]
		var path := "res://picture_books/prologue/art/p00-%02d.webp" % (i + 1)
		expect(page.image_action == Page.Action.REPLACE and page.text_action == Page.Action.REPLACE, "page %d supplies its own picture and narration" % (i + 1))
		var group: Array = LINE_GROUPS[i]
		expect(page.text == group[0] and book.resolve(i).text == group[0], "main caption is verbatim")
		expect(Array(page.subtitle_cues) == group.slice(1), "same-page subtitle order is verbatim")
		for line: String in group:
			expect(source_text.contains(line), "storyboard retains exact caption " + line)
		expect(Rect2(0, 0, 1280, 720).encloses(page.image_rect) and Rect2(0, 0, 1280, 720).encloses(page.text_rect), "page %d artwork and text remain inside the canvas and above controls" % (i + 1))
		expect(page.font_size >= 28 and page.text_color.a > 0.9, "page %d retains legible opaque narration" % (i + 1))
		expect(page.text_backdrop_color.a == 0.0, "page %d has no subtitle box" % (i + 1))
		expect(not page.text.contains("，\n"), "no forced line break inside a sentence")
		if expect(page.image != null, "page %d has a real imported texture" % (i + 1)):
			expect(page.image.resource_path == path and page.image.get_size() == Vector2(1920, 1080), "correct full-screen 1920×1080 art path")
		expect(page.auto_advance and page.hold_seconds >= 4.5 and page.hold_seconds <= 12.0, "automatic holds accommodate individual caption lengths")
		hold_total += page.hold_seconds
		entry_total += maxf(page.image_delay + page.image_duration, page.text_delay + page.text_duration)
	expect(hold_total >= 55.0 and hold_total <= 90.0, "authored holds retain the agreed reading rhythm")
	var player: Control = Player.new()
	player.size = Vector2(1280, 720)
	player.set_process(false)
	root.add_child(player)
	await process_frame
	player.show_static(book, 0)
	var background: ColorRect = player.background
	expect(background != null and background.color == book.background_color, "the actual player applies the prologue background")
	expect(player.text_current.get_theme_color("font_color") == book.pages[0].text_color, "the actual text buffer applies the authored dark ink")
	var shadow: Color = player.text_current.get_theme_color("font_shadow_color")
	var outline: Color = player.text_current.get_theme_color("font_outline_color")
	expect(shadow == Color(Color.WHITE, book.text_shadow_color.a) and outline == Color(Color.WHITE, 0.86), "P00 dark ink uses white shadow and outline at their intended transparency")
	expect(player.text_current.get_theme_constant("outline_size") == 2 and player.text_current.get_theme_stylebox("normal").bg_color == Color.TRANSPARENT, "the actual prologue applies a fine outline without a text box")
	player.show_static(defaults, 0)
	expect(background != null and background.color == Color("18212b") and player.text_current.get_theme_color("font_shadow_color") == Color(0, 0, 0, 0.85), "switching to a white-ink book restores the dark backdrop and black shadow")
	expect(player.text_current.get_theme_color("font_outline_color") == Color(Color.BLACK, 0.86), "white ink applies a black outline, not a stale white outline from P00")
	# Actual Label shaping includes theme/style content margins; font metrics alone
	# miss clipped third lines. Verify rendered line visibility at each aspect.
	for dimensions: Vector2 in [Vector2(1280, 720), Vector2(1024, 768), Vector2(1680, 720)]:
		player.size = dimensions
		for page_index in book.pages.size():
			player.show_static(book, page_index)
			await process_frame
			var label: Label = player.text_current
			var expected_lines: int = 1
			var actual_lines := label.get_line_count()
			var visible_lines := label.get_visible_line_count()
			var line_details := "page=%d viewport=%s expected=%d actual=%d visible=%d" % [page_index + 1, dimensions, expected_lines, actual_lines, visible_lines]
			expect(actual_lines == expected_lines, "each authored sentence fits one line " + line_details)
			expect(visible_lines == actual_lines, "all narration lines visible " + line_details)
			expect(player.get_global_rect().encloses(label.get_global_rect()), "text safe region inside viewport page=%d viewport=%s" % [page_index + 1, dimensions])
	player.size = Vector2(1280, 720)
	for page_index: int in [6, 10, 11]:
		var cue_page: Resource = book.pages[page_index]
		player.show_static(book, page_index)
		var entry: float = player.entrance_duration
		for cue_idx in cue_page.subtitle_cues.size():
			player.seek(book, page_index, entry + cue_page.subtitle_offsets[cue_idx] + 0.12)
			expect(player.text_current.text == cue_page.subtitle_cues[cue_idx], "scrub selects expected subtitle")
			expect(absf(player.text_current.modulate.a - 0.5) < 0.01 and player.text_previous.visible, "subtitle cue crossfades both text buffers")
			expect(player.text_previous.get_theme_color("font_outline_color") == player.text_current.get_theme_color("font_outline_color") and player.text_previous.get_theme_color("font_shadow_color") == player.text_current.get_theme_color("font_shadow_color"), "both live cue buffers carry the same readable treatment")
			expect(player.image_current.modulate.a == 1.0, "subtitle scrub never fades illustration")
	var finished: Array[int] = [0]
	player.finished.connect(func() -> void: finished[0] += 1)
	var confirm := InputEventKey.new()
	confirm.keycode = KEY_ENTER
	confirm.pressed = true
	# Manual mode changes only a deep in-memory copy of the authored auto-playing resource.
	var manual: Resource = book.duplicate(true)
	for page: Resource in manual.pages:
		page.auto_advance = false
	player.play(manual)
	for i in book.pages.size():
		expect(player.index == i and player.phase == "enter", "page %d begins entry" % (i + 1))
		player._unhandled_input(confirm)
		expect(player.index == i and player.phase == "hold", "first confirm completes page %d only" % (i + 1))
		player._process(100.0)
		expect(player.index == i and player.phase == "hold", "manual page %d waits for confirmation" % (i + 1))
		var art: Texture2D = player.image_current.texture
		for cue: String in manual.pages[i].subtitle_cues:
			player._unhandled_input(confirm)
			expect(player.phase == "hold" and player.index == i and player.text_current.text == cue, "manual input reveals same-page caption before exit")
			expect(player.image_current.texture == art and player.image_current.modulate.a == 1.0, "caption changes leave the picture fully visible")
		player._unhandled_input(confirm)
		expect(player.index == i and player.phase == "exit", "last caption precedes page fade")
		player._unhandled_input(confirm)
		if i < book.pages.size() - 1:
			expect(player.index == i + 1 and player.phase == "enter", "rapid exit confirmation never consumes next page entry")
	expect(finished[0] == 1 and not player.is_playing and player.index == book.pages.size() - 1, "last exit signals completion once")
	player._unhandled_input(confirm)
	expect(finished[0] == 1, "finished playback ignores extra confirmation")
	var second: Resource = manual.pages[1]
	player.play(manual, 1)
	player._process(second.image_delay + second.image_duration * 0.5)
	if manual.image_entrance_style == Book.ImageEntrance.INK:
		var ink: ShaderMaterial = player.image_current.material as ShaderMaterial
		expect(player.image_current.texture == second.image and ink != null and is_equal_approx(float(ink.get_shader_parameter("progress")), 0.5), "middle-page image draws ink at half progress")
	else:
		expect(player.image_current.texture == second.image and is_equal_approx(player.image_current.modulate.a, 0.5), "middle-page image fades in from transparent")
	player.play(manual, 1)
	player._process(second.text_delay + second.text_duration * 0.5)
	expect(player.text_current.text == manual.resolve(1).text and is_equal_approx(player.text_current.modulate.a, 0.5), "middle-page narration fades in without flashing the previous text")
	finished[0] = 0
	player.play(book)
	var simulated_seconds := 0.0
	var exit_total := 0.0
	for i in book.pages.size():
		var page: Resource = book.pages[i]
		var entry := maxf(page.image_delay + page.image_duration, page.text_delay + page.text_duration)
		expect(player.index == i, "automatic playback reaches page %d in order" % (i + 1))
		player._process(entry)
		simulated_seconds += entry
		expect(player.index == i and not player.is_transitioning, "automatic hold begins only after page %d entry" % (i + 1))
		player._process(page.hold_seconds - 0.001)
		simulated_seconds += page.hold_seconds - 0.001
		expect(player.index == i and player.is_playing, "automatic page %d stays for its full post-entry hold" % (i + 1))
		player._process(0.002)
		simulated_seconds += 0.002
		expect(player.index == i and player.phase == "exit", "automatic reading hold is followed by exit")
		player._process(page.exit_duration)
		exit_total += page.exit_duration
		simulated_seconds += page.exit_duration
	expect(finished[0] == 1 and not player.is_playing and player.index == book.pages.size() - 1, "automatic playback finishes exactly once after all twelve holds")
	expect(absf(simulated_seconds - (hold_total + entry_total + exit_total)) < 0.02, "deterministic complete duration includes every entry plus the reading holds and exits")
	expect(FileAccess.get_sha256(BOOK_PATH) == book_hash and FileAccess.get_sha256(STORY_PATH) == story_hash, "playback and manual test copies never rewrite either saved resource")
	player.queue_free()
	await process_frame
	if failures == 0:
		print("PROLOGUE_PICTURE_BOOK_PASS checks=%d pages=12 hold=%.1fs total=%.2fs source_copy narration story_ref manual entry_hold_exit auto" % [checks, hold_total, hold_total + entry_total + exit_total])
	quit(0 if failures == 0 else 1)
