extends SceneTree
## Production P00 overlay with no save callbacks. Optional HD_FRAMES names
## an absolute directory for real-renderer review of print, cues and menus.
const VIEW := preload("res://scripts/story_workbench/book_presentation.gd")
const ART := preload("res://scripts/hd2d/art_direction.gd")
const BOOK := "res://picture_books/prologue/prologue.tres"
var viewport := SubViewport.new()
var overlay: Control
var player: Control
var book: Resource
var failures := 0
var checks := 0
var completed := 0
var frames_dir := ""


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("BOOK_ART " + what)


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		frames_dir = OS.get_environment("HD_FRAMES").replace("\\", "/")
	if not frames_dir.is_empty() and (not frames_dir.is_absolute_path() or
			DirAccess.make_dir_recursive_absolute(frames_dir) != OK):
		printerr("Invalid HD_FRAMES")
		quit(2)
		return
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.size = Vector2i(1280,720)
	root.add_child(viewport)
	book = VIEW.load_book(BOOK, true)
	if not book:
		printerr("P00 unavailable")
		quit(2)
		return
	overlay = VIEW.make_overlay(book, func() -> void: completed += 1, func() -> void: pass)
	viewport.add_child(overlay)
	overlay.set_process(false)
	player = overlay.player
	player.set_process(false)
	await _settle()
	var sheet := player.get_node_or_null("SlideCanvas/BookBinding") as Control
	_check(is_instance_valid(sheet) == ART.enabled(), "art switch honoured on uncached P00")
	_check(player.book_black.visible and player.book_black.modulate.a == 1.0, "open in black")
	if sheet:
		_check(sheet.get_index() > player.image_current.get_index() and
			sheet.get_index() < player.text_previous.get_index(), "art / ink / native text")
		_check(player.book_black.get_index() > player.canvas.get_index(), "black covers binding")
		for layer: Control in [sheet, sheet.get_node("Impression"), sheet.get_node("Brass")]:
			_check(layer.mouse_filter == Control.MOUSE_FILTER_IGNORE, "ornament takes no input")
	player._process(0.72)
	await _settle("ink")
	_check(player.phase == "enter" and player.text_current.modulate.a == 0.0, "drawing precedes text")
	for i: int in book.pages.size():
		var page: Resource = book.pages[i]
		_check(player.index == i and player.phase == "enter", "turn to page %d" % (i + 1))
		overlay.next_page()
		await _settle("%02d" % (i + 1))
		_check(player.image_current.texture == page.image, "preserve artwork")
		_check(player.phase == "hold" and player.text_current.text == page.text, "first cue")
		_check(player.text_current.get_theme_color("font_color") == page.text_color, "authored ink")
		_check(player.text_current.get_theme_stylebox("normal").bg_color.a == 0.0, "no text box")
		_check_caption(page)
		var ink: ShaderMaterial = player.image_current.material
		var accent: Rect2 = page.palette_accent_rect
		_check(ink.get_shader_parameter("palette_accent_rect") == Vector4(accent.position.x,
				accent.position.y, accent.size.x, accent.size.y), "authored accent")
		for j: int in page.subtitle_cues.size():
			overlay.next_page()
			await _settle("%02d-cue%d" % [i+1, j+1])
			_check(player.index == i and player.phase == "hold" and
					player.text_current.text == page.subtitle_cues[j], "next sentence stays on leaf")
			_check_caption(page)
		if i == book.pages.size() - 1:
			break
		overlay.next_page()
		_check(player.phase == "exit", "separate exit")
		overlay.next_page()
	overlay.previous_page()
	_check(player.index == 10 and player.phase == "enter", "back one page")
	overlay.next_page()
	overlay.wake_quick_skip()
	overlay._process(0.4)
	await _settle("quick")
	_check(overlay.get_node("QuickSkip").visible, "pointer wakes quick skip")
	overlay._process(4.0)
	overlay.pause_playback()
	overlay._process(0.3)
	await _settle("pause")
	_check(overlay.modal == "pause" and not player.input_enabled, "frozen")
	overlay.request_skip()
	overlay._process(0.3)
	await _settle("confirm")
	_check(overlay.modal == "confirm" and not overlay.get_node("Modal/Confirm/Cancel").disabled,
		"safe cancel")
	overlay.cancel_skip()
	overlay._process(0.3)
	_check(overlay.modal == "pause" and completed == 0, "cancel returns to pause")
	overlay.replay_book()
	overlay._process(0.3)
	_check(player.index == 0 and player.input_enabled, "replay from beginning")
	player._process(0.8)
	overlay.next_page()
	for dims: Vector2i in [Vector2i(1024,768), Vector2i(1680,720), Vector2i(1280,720)]:
		viewport.size = dims
		await _settle("aspect-%d" % dims.x if dims.x != 1280 else "")
		if sheet:
			_check(sheet.size == player.DESIGN_SIZE and sheet.get_global_rect().is_equal_approx(
				player.canvas.get_global_rect()), "clasps follow fitted canvas")
			_check(player.image_current.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
				"full plate at " + str(dims))
		_check_caption(book.pages[0])
	overlay.request_skip()
	overlay._process(0.3)
	overlay.confirm_skip()
	overlay._process(0.3)
	player.set_process(false)
	_check(player.phase == "black_finish" and completed == 0, "confirmed skip fades")
	player._process(0.7)
	_check(completed == 1 and player.book_black.visible and player.book_black.modulate.a == 1.0,
		"single completion at black")
	overlay.free()
	var custom: Resource = book.duplicate(true)
	custom.pages.resize(1)
	var other := VIEW.make_overlay(custom, func() -> void: pass, func() -> void: pass)
	viewport.add_child(other)
	_check(not other.has_node("Player/SlideCanvas/BookBinding"), "custom book remains independent")
	_check(not other.player.text_current.has_theme_font_override("font"), "custom font untouched")
	print("BOOK_ART checks=", checks, " failures=", failures, " hd2d=", ART.enabled())
	viewport.free()
	quit(int(failures > 0))


func _check_caption(page: Resource) -> void:
	var label: Label = player.text_current
	_check(label.get_line_count() == 1 and label.get_visible_line_count() == 1, "legible single line")
	_check(label.get_rect() == page.text_rect, "authored caption placement")
	_check(player.get_global_rect().encloses(label.get_global_rect()), "inside viewport")


func _settle(tag := "") -> void:
	await process_frame
	await process_frame
	if frames_dir.is_empty() or tag.is_empty():
		return
	await RenderingServer.frame_post_draw
	var shot := viewport.get_texture().get_image()
	_check(shot.save_png(frames_dir.path_join("book-" + tag + ".png")) == OK, "write " + tag)
