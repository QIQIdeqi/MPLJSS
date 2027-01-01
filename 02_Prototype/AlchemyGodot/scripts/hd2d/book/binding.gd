extends RefCounted
## A binding on the production P00 overlay. The shared player still owns
## every cue, click, paper/ink material, pause, replay and black handoff.
const F := preload("res://scripts/hd2d/folio.gd")
const TRIM := preload("res://scripts/hd2d/book/ornament.gd")
const INK := preload("res://shaders/hd2d/book_ink.gdshader")
const RESERVE := preload("res://shaders/hd2d/book_reserve.gdshader")
const P00 := "res://picture_books/prologue/prologue.tres"


static func _original(book: Resource) -> bool:
	# The menu loads without caching, so a book can have an empty resource
	# path. Validate the twelve external plates before fitting the binding.
	if book == null or book.resource_path not in [P00, ""] or book.pages.size() != 12:
		return false
	if not book.use_parchment_palette or not book.background_texture:
		return false
	for i: int in book.pages.size():
		var page: Resource = book.pages[i]
		if not page.image or page.image.resource_path != "res://picture_books/prologue/art/p00-%02d.webp" % (i + 1):
			return false
		if page.image_rect != Rect2(0, 0, 1280, 720):
			return false
	return true


static func install(overlay: Control) -> void:
	if Engine.is_editor_hint() or overlay.book == null:
		return
	if overlay.book.storybook_turn_seconds > 0.0:
		# The storybook illustrations already include the paper and binding.
		_controls(overlay)
		return
	if not _original(overlay.book):
		return
	var player: Control = overlay.player
	var canvas: Control = player.canvas
	var sheet := Control.new()
	sheet.name = "BookBinding"
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(sheet)
	canvas.move_child(sheet, player.text_previous.get_index())
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var print_layer := ColorRect.new()
	print_layer.name = "Impression"
	print_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ink := ShaderMaterial.new()
	ink.shader = INK
	print_layer.material = ink
	sheet.add_child(print_layer)
	print_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var clasp := Control.new()
	clasp.name = "Brass"
	clasp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clasp.draw.connect(TRIM.draw_clasps.bind(clasp))
	sheet.add_child(clasp)
	clasp.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var type := FontVariation.new()
	type.base_font = F.display_font()
	type.variation_embolden = 0.7
	for label: Label in [player.text_current, player.text_previous]:
		label.add_theme_font_override("font", type)
		var reserve := ColorRect.new()
		reserve.name = "InkReserve"
		reserve.show_behind_parent = true
		reserve.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var wash := ShaderMaterial.new()
		wash.shader = RESERVE
		reserve.material = wash
		label.add_child(reserve)
	player.resized.connect(_fit.bind(player, sheet))
	player.page_changed.connect(_page.bind(player, sheet, type))
	player.subtitle_changed.connect(_caption.bind(player, sheet))
	_controls(overlay)


static func _fit(player: Control, sheet: Control) -> void:
	# Preserve the 16:9 composition at 4:3 and ultrawide. The existing
	# edge-to-edge BookPaper remains visible outside the printed area.
	if sheet.visible:
		player.image_current.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED


static func _page(index: int, player: Control, sheet: Control, type: Font) -> void:
	# The visual review launcher can switch to a manual in-memory copy.
	var bound := _original(player.book)
	if sheet.visible != bound:
		sheet.visible = bound
		for label: Label in [player.text_current, player.text_previous]:
			label.get_node("InkReserve").visible = bound
			if bound:
				label.add_theme_font_override("font", type)
			else:
				label.remove_theme_font_override("font")
	_fit(player, sheet)
	_caption(index, player, sheet)


static func _caption(_index: int, player: Control, sheet: Control) -> void:
	if not sheet.visible:
		return
	# Both labels fade on the same line in 07, 11 and 12. Keep their
	# authored ink, rect and fitted size. Page 08 has reversed lettering.
	for label: Label in [player.text_current, player.text_previous]:
		if label.text.is_empty():
			continue
		var light := label.get_theme_color("font_color").srgb_to_linear().get_luminance() >= 0.179
		var edge := Color("#271e19") if light else Color("#fff3db")
		label.add_theme_color_override("font_outline_color", Color(edge, 0.76))
		label.add_theme_color_override("font_shadow_color", Color(edge, 0.28))
		var font := label.get_theme_font("font")
		var size := label.get_theme_font_size("font_size")
		var width := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var reserve := label.get_node("InkReserve") as ColorRect
		reserve.size = Vector2(minf(width, label.size.x) + 84, 86)
		reserve.position = Vector2(-42, (label.size.y - reserve.size.y) * 0.5)
		reserve.color = Color("#483123ab") if light else Color("#fae7c7bb")
		reserve.material.set_shader_parameter("width", reserve.size.x)


static func _controls(overlay: Control) -> void:
	var modal := overlay.get_node("Modal") as ColorRect
	var pause := modal.get_node("Pause") as Control
	var confirm := modal.get_node("Confirm") as VBoxContainer
	pause.draw.connect(_heading.bind(pause))
	confirm.draw.connect(func() -> void:
		var border := F.box(Color("#1d1822fa"), Color("#9b7957"), 8)
		border.shadow_size = 18
		border.shadow_color = Color("#00000077")
		confirm.draw_style_box(border, Rect2(Vector2.ZERO, confirm.size).grow(32))
	)
	var mark := pause.get_node("Symbol") as Label
	mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mark.add_theme_font_override("font", F.display_font())
	mark.add_theme_font_size_override("font_size", 29)
	mark.add_theme_color_override("font_color", F.PAPER)
	confirm.alignment = BoxContainer.ALIGNMENT_CENTER
	var question := confirm.get_node("Question") as Label
	question.custom_minimum_size.y = 45.0
	question.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	question.add_theme_font_override("font", F.display_font())
	question.add_theme_color_override("font_color", F.PAPER)
	for button: Button in [pause.get_node("Resume"), pause.get_node("Skip"), confirm.get_node("Cancel"), confirm.get_node("Accept")]:
		F.action(button, button.name in [&"Resume", &"Accept"], 19)
		if button.name == &"Skip":
			button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	var error := overlay.get_node("Error") as Label
	error.set_anchor_and_offset(SIDE_RIGHT, 0.9, 0)
	error.set_anchor_and_offset(SIDE_LEFT, 0.1, 0)
	error.set_anchor_and_offset(SIDE_BOTTOM, 1.0, -76)
	error.set_anchor_and_offset(SIDE_TOP, 1.0, -161)
	error.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	error.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	error.add_theme_stylebox_override("normal", F.plate(F.DEEP, F.BRASS, 16.0))
	error.add_theme_color_override("font_color", F.PAPER)


static func _heading(pause: Control) -> void:
	for sign_x in [-1, 1]:
		var anchor := Vector2(pause.size.x * 0.5 + sign_x * 84, 27)
		F.diamond(pause, anchor, 3, F.HONEY)
		pause.draw_line(anchor + Vector2(11 * sign_x, 0), anchor + Vector2(104 * sign_x, 0), F.LINE)
