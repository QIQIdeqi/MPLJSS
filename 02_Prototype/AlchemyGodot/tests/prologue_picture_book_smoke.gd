extends SceneTree
## Reads the saved production resources; simulates the shared player without real-time waits.
## No ResourceSaver, profile store, or player-save writes are used by this test.

const Player = preload("res://scripts/picture_book/player.gd")
const Book = preload("res://scripts/picture_book/book.gd")
const Page = preload("res://scripts/picture_book/page.gd")
const Story = preload("res://scripts/story_workbench/plan.gd")
const BOOK_PATH := "res://picture_books/prologue/prologue.tres"
const STORY_PATH := "res://stories/town_quest_plan.tres"
const SOURCE := "res://picture_books/prologue/source_manifest.json"
const STORY_PAGES := [1, 2, 3, 4, 4, 5, 5, 6, 7, 8]
const CAPTION_COUNTS := [3, 4, 4, 8, 5, 2, 10, 7, 6, 4]
# Reviewed eight-page script in reading order, with authored line breaks and blank lines between captions.
const CAPTIONS_SHA256 := "ad24d39cbcff1e71672c61f11375fd345f854315801f37af30994b7e0849a8bf"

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
	expect(book.title == "P00｜终极秘药" and is_equal_approx(book.storybook_turn_seconds, 0.52), "P00 opens the approved storybook")
	expect(not book.use_parchment_palette and book.image_entrance_style == Book.ImageEntrance.FADE, "colour art fades in without the monochrome filter")
	var defaults := Book.new()
	defaults.pages.append(Page.new())
	expect(defaults.background_color == Color("18212b") and defaults.text_shadow_color == Color(0, 0, 0, 0.85), "old books retain the dark background and black 85-percent text-shadow defaults")
	expect(defaults.resolve(0).text_shadow_color == defaults.text_shadow_color and defaults.storybook_turn_seconds == 0.0, "old books keep their original shadow and turn style")
	var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	if not expect(source is Dictionary and source.get("pages") is Array and source.pages.size() == CAPTION_COUNTS.size() and book.pages.size() == CAPTION_COUNTS.size(), "both source manifest and production opening contain ten illustrations"):
		quit(1)
		return
	expect(Story.STARTUP_BOOK_ID == "P00" and story.book_path(Story.STARTUP_BOOK_ID) == BOOK_PATH, "unified workbench P00 is the one runtime startup reference")
	var lines := PackedStringArray()
	var hold_total := 0.0
	var entry_total := 0.0
	for i in book.pages.size():
		var page: Resource = book.pages[i]
		var record: Dictionary = source.pages[i]
		var path := "res://picture_books/prologue/art/elixir-%02d.png" % (i + 1)
		expect(record.page == STORY_PAGES[i] and page.title == "%02d · %s" % [STORY_PAGES[i], record.title], "illustration %d maps to the approved story page" % (i + 1))
		expect(path == SOURCE.get_base_dir().path_join(record.runtime) and FileAccess.get_sha256(path) == record.runtime_sha256, "the exact reviewed illustration is present " + path)
		expect(page.image_action == Page.Action.REPLACE and page.text_action == Page.Action.REPLACE, "illustration %d supplies its own picture and narration" % (i + 1))
		var group: Array = record.get("captions", [])
		if not expect(group.size() == CAPTION_COUNTS[i], "illustration %d uses the approved number of sentences" % (i + 1)):
			quit(1)
			return
		expect(page.text == group[0] and book.resolve(i).text == group[0], "illustration %d main caption is verbatim" % (i + 1))
		expect(Array(page.subtitle_cues) == group.slice(1), "illustration %d caption order is verbatim" % (i + 1))
		lines.append(page.text)
		lines.append_array(page.subtitle_cues)
		expect(Rect2(0, 0, 1280, 720).encloses(page.image_rect) and Rect2(0, 0, 1280, 720).encloses(page.text_rect), "illustration %d and its text remain inside the canvas" % (i + 1))
		expect(page.font_size == 39 and page.text_color.a > 0.9 and page.text_color.get_luminance() > 0.9, "bright opaque narration on illustration %d" % (i + 1))
		expect(page.text_backdrop_color.a == 0.0 and page.text_rect.size == Vector2(1158, 124), "no subtitle box on illustration %d" % (i + 1))
		if expect(page.image != null, "illustration %d has an imported texture" % (i + 1)):
			var expected_size := Vector2(1671 if i == 8 else 1672, 941)
			expect(page.image.resource_path == path and page.image.get_size() == expected_size, "correct uncropped original " + path)
		var entry := maxf(page.image_delay + page.image_duration, page.text_delay + page.text_duration)
		expect(page.auto_advance and is_equal_approx(entry, 0.36), "each picture enters before automatic narration")
		if i < book.pages.size() - 1:
			expect(is_equal_approx(page.exit_duration, 0.42 + 0.52), "illustration fades before the paper turns")
		hold_total += page.hold_seconds
		entry_total += entry
	expect(lines.size() == 53 and "\n\n".join(lines).sha256_text() == CAPTIONS_SHA256, "all 53 captions match the approved text and line breaks")
	expect(absf(hold_total - source.reading_hold_total_seconds) < 0.001, "all reading holds match the reviewed timeline")
	var player: Control = Player.new()
	player.size = Vector2(1280, 720)
	player.set_process(false)
	root.add_child(player)
	await process_frame
	player.show_static(book, 0)
	var background: ColorRect = player.background
	expect(background != null and background.color == book.background_color, "the actual player applies the prologue background")
	expect(player.text_current.get_theme_color("font_color") == book.pages[0].text_color, "the actual text buffer applies the authored pale ink")
	var shadow: Color = player.text_current.get_theme_color("font_shadow_color")
	var outline: Color = player.text_current.get_theme_color("font_outline_color")
	expect(shadow == Color(Color.BLACK, book.text_shadow_color.a) and outline == Color(Color.BLACK, 0.86), "P00 light text has a dark shadow and outline")
	expect(player.text_current.get_theme_constant("outline_size") == 2 and player.text_current.get_theme_stylebox("normal").bg_color == Color.TRANSPARENT, "the actual prologue applies an outline without a text box")
	expect(player.text_current.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER and player.text_current.visible_characters_behavior == TextServer.VC_CHARS_AFTER_SHAPING, "revealed glyphs keep the full sentence's centring")
	player.show_static(defaults, 0)
	expect(player.text_current.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT and not player.text_current.has_theme_font_override("font"), "returning to a legacy book restores the original type layout")
	expect(background.color == Color("18212b") and player.text_current.get_theme_color("font_shadow_color") == Color(0, 0, 0, 0.85), "old books restore the dark backdrop and black shadow")
	expect(player.text_current.get_theme_color("font_outline_color") == Color(Color.BLACK, 0.86), "white ink uses the legacy black outline")
	defaults.pages[0].text_color = Color.BLACK
	player.show_static(defaults, 0)
	expect(player.text_current.get_theme_color("font_outline_color") == Color(Color.WHITE, 0.86) and player.text_current.get_theme_color("font_shadow_color") == Color(Color.WHITE, 0.85), "legacy dark ink restores white contrast")
	# Actual Label shaping includes theme/style content margins; font metrics alone
	# miss clipped third lines. Verify rendered line visibility at each aspect.
	for dimensions: Vector2 in [Vector2(1280, 720), Vector2(1024, 768), Vector2(1680, 720)]:
		player.size = dimensions
		for page_index in book.pages.size():
			var page: Resource = book.pages[page_index]
			var captions: Array = source.pages[page_index].captions
			for line_index in captions.size():
				# Scrub to just before the next sentence to validate the fully revealed caption.
				var until: float = page.subtitle_offsets[line_index] if line_index < page.subtitle_offsets.size() else page.hold_seconds
				player.seek(book, page_index, 0.36 + until - 0.05)
				await process_frame
				var label: Label = player.text_current
				var caption: String = captions[line_index]
				var expected_lines := caption.count("\n") + 1
				var detail := "illustration=%d sentence=%d viewport=%s" % [page_index + 1, line_index + 1, dimensions]
				expect(label.text == caption and label.visible_characters == -1, "sentence completes before the next cue " + detail)
				expect(label.get_line_count() == expected_lines and label.get_visible_line_count() == expected_lines, "all authored lines visible without extra wrapping " + detail)
				expect(player.get_global_rect().encloses(label.get_global_rect()), "caption inside viewport " + detail)
				expect(player.image_current.modulate.a == 1.0, "subtitle scrub never fades illustration " + detail)
	player.size = Vector2(1280, 720)
	# Exercise the legacy reader on a detached manual copy with timed subtitle crossfades.
	var manual: Resource = book.duplicate(true)
	manual.storybook_turn_seconds = 0.0
	for page: Resource in manual.pages:
		page.auto_advance = false
		page.text_delay = 0.3
		page.text_duration = 0.5
	manual.image_entrance_style = Book.ImageEntrance.INK
	for page_index in manual.pages.size():
		var cue_page: Resource = manual.pages[page_index]
		player.show_static(manual, page_index)
		var entry: float = player.entrance_duration
		for cue_idx in cue_page.subtitle_cues.size():
			player.seek(manual, page_index, entry + cue_page.subtitle_offsets[cue_idx] + 0.12)
			expect(player.text_current.text == cue_page.subtitle_cues[cue_idx], "legacy scrub selects expected subtitle")
			expect(absf(player.text_current.modulate.a - 0.5) < 0.01 and player.text_previous.visible, "subtitle cue crossfades both text buffers")
			expect(player.text_previous.get_theme_color("font_outline_color") == player.text_current.get_theme_color("font_outline_color") and player.text_previous.get_theme_color("font_shadow_color") == player.text_current.get_theme_color("font_shadow_color"), "both live cue buffers carry the same readable treatment")
			expect(player.image_current.modulate.a == 1.0, "legacy subtitle scrub never fades illustration")
	var finished: Array[int] = [0]
	player.finished.connect(func() -> void: finished[0] += 1)
	var confirm := InputEventKey.new()
	confirm.keycode = KEY_ENTER
	confirm.pressed = true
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
	var ink: ShaderMaterial = player.image_current.material as ShaderMaterial
	expect(player.image_current.texture == second.image and ink != null and is_equal_approx(float(ink.get_shader_parameter("progress")), 0.5), "middle-page image draws ink at half progress")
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
		player._process(page.hold_seconds - 0.05)
		expect(player.index == i and player.is_playing and player.phase == "hold" and player.text_current.text == page.subtitle_cues[-1] and player.text_current.visible_characters == -1, "automatic picture %d holds its complete last sentence" % (i + 1))
		player._process(0.05)
		simulated_seconds += page.hold_seconds
		expect(player.index == i and player.phase == "exit", "automatic reading hold is followed by exit")
		player._process(page.exit_duration)
		exit_total += page.exit_duration
		simulated_seconds += page.exit_duration
	expect(finished[0] == 1 and not player.is_playing and player.index == book.pages.size() - 1, "automatic playback finishes exactly once after all ten illustrations")
	expect(absf(simulated_seconds - source.playback_total_seconds) < 0.001, "automatic duration matches all authored entrances, reading holds and exits")
	expect(FileAccess.get_sha256(BOOK_PATH) == book_hash and FileAccess.get_sha256(STORY_PATH) == story_hash, "playback and manual test copies never rewrite either saved resource")
	player.queue_free()
	await process_frame
	if failures == 0:
		print("PROLOGUE_PICTURE_BOOK_PASS checks=%d pictures=10 captions=53 hold=%.1fs total=%.2fs source_copy narration story_ref legacy manual entry_hold_exit auto" % [checks, hold_total, hold_total + entry_total + exit_total])
	quit(0 if failures == 0 else 1)
