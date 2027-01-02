@tool
extends Control
## Shared by editor previews and exported games. No save-game access.

signal finished
signal page_changed(page_index: int)
signal phase_changed(value: String)
signal subtitle_changed(cue_index: int)

const Book = preload("res://scripts/picture_book/book.gd")
const INK_SHADER = preload("res://scripts/picture_book/ink_reveal.gdshader")
const STORYBOOK_SHADER = preload("res://scripts/picture_book/storybook.gdshader")
const Narration = preload("res://scripts/picture_book/narration.gd")

const DESIGN_SIZE := Vector2(1280, 720)
const CUE_FADE_SECONDS := 0.24
const STORYBOOK_LINE_GAP := 14
const BOOK_FADE_IN := 0.62
const BOOK_FADE_OUT := 0.56

var book: Resource
var index: int = -1
var is_transitioning: bool = false
var is_playing: bool = false
var input_enabled: bool = true
@export var use_bookend_fades := false

# Public for inspection/testing; these are the actual displayed buffers.
var image_current: TextureRect
var image_previous: TextureRect
var text_current: Label
var text_previous: Label
var canvas: Control
var background: ColorRect
var background_image: TextureRect

var phase: String = "done"
var timeline_time: float = 0.0
var entrance_duration: float = 0.0
var _single_page: bool = false
var _phase_time: float = 0.0
var _target: Dictionary = {}
var _finished_sent: bool = false
var _cue_index: int = -1
var _ink_material: ShaderMaterial
var _paper_material: ShaderMaterial
var _storybook := false
var _illustration: ShaderMaterial
var _sheet: ShaderMaterial
var _caption_font: FontVariation
var _narration := Narration.new()
var book_black: ColorRect
var _opening_left := 0.0
var _closing_from := 0.0

func _ready() -> void:
	_ensure_nodes()
	resized.connect(_fit)
	_fit()

func _ensure_nodes() -> void:
	if is_instance_valid(canvas):
		return
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	canvas = Control.new()
	canvas.name = "SlideCanvas"
	canvas.size = DESIGN_SIZE
	canvas.clip_contents = false
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(canvas)
	background = ColorRect.new()
	background.color = Color("18212b")
	background.size = DESIGN_SIZE
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	move_child(background, 0)
	background_image = TextureRect.new()
	background_image.name = "BookPaper"
	background_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background_image)
	move_child(background_image, 1)
	image_previous = _make_image("PreviousImage")
	image_current = _make_image("CurrentImage")
	_ink_material = ShaderMaterial.new()
	_ink_material.shader = INK_SHADER
	_paper_material = ShaderMaterial.new()
	_paper_material.shader = INK_SHADER
	text_previous = _make_text("PreviousText")
	text_current = _make_text("CurrentText")
	book_black = ColorRect.new()
	book_black.name = "BookBlack"
	book_black.color = Color.BLACK
	book_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(book_black)
	book_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	book_black.hide()
	_fit()

func _make_image(node_name: String) -> TextureRect:
	var view := TextureRect.new()
	view.name = node_name
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(view)
	return view

func _make_text(node_name: String) -> Label:
	var view := Label.new()
	view.name = node_name
	view.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	view.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	view.clip_text = false
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(view)
	return view

func _fit() -> void:
	if not is_instance_valid(canvas):
		return
	var factor: float = maxf(0.001, minf(size.x / DESIGN_SIZE.x, size.y / DESIGN_SIZE.y))
	canvas.scale = Vector2.ONE * factor
	canvas.position = (size - DESIGN_SIZE * factor) * 0.5
	background.position = Vector2.ZERO
	background.size = size
	background_image.position = Vector2.ZERO
	background_image.size = size
	if _storybook:
		_sheet.set_shader_parameter("paper_scale", size / (DESIGN_SIZE * factor))
	if not _target.is_empty():
		_layout_image(image_current, _target)

func _set_image(view: TextureRect, state: Dictionary) -> void:
	view.texture = state.get("image") as Texture2D
	_layout_image(view, state)
	view.visible = view.texture != null
	view.material = null
	view.modulate.a = 1.0

func _layout_image(view: TextureRect, state: Dictionary) -> void:
	var rect: Rect2 = state.get("image_rect", Rect2(Vector2.ZERO, DESIGN_SIZE))
	var cover: bool = int(state.get("image_fit", 0)) == 0
	if cover and rect == Rect2(Vector2.ZERO, DESIGN_SIZE) and canvas.scale.x > 0:
		rect = Rect2(-canvas.position / canvas.scale.x, size / canvas.scale.x)
	view.position = rect.position
	view.size = rect.size
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if cover else TextureRect.STRETCH_KEEP_ASPECT_CENTERED

func _set_text(view: Label, state: Dictionary) -> void:
	view.visible_characters = -1
	view.text = str(state.get("text", ""))
	var rect: Rect2 = state.get("text_rect", Rect2(96, 540, 1088, 130))
	view.position = rect.position
	view.size = rect.size
	var fitted_size: int = int(state.get("font_size", 32))
	var font: Font = view.get_theme_font("font")
	while fitted_size > 8:
		var measured: Vector2 = font.get_multiline_string_size(view.text, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x, fitted_size)
		if measured.y <= rect.size.y:
			break
		fitted_size -= 1
	view.add_theme_font_size_override("font_size", fitted_size)
	if _storybook:
		# The font measure excludes the Label's line gap. Fit each cue to
		# the authored remaining rectangle, including the outgoing buffer.
		view.add_theme_constant_override("line_spacing", 0)
		var gaps := maxi(view.get_line_count() - 1, 1)
		var room := rect.size.y - view.get_minimum_size().y
		view.add_theme_constant_override("line_spacing", clampi(floori(room / gaps), 0, STORYBOOK_LINE_GAP))
	view.size = rect.size
	_apply_text_contrast(view, state)
	var backdrop := StyleBoxFlat.new()
	backdrop.bg_color = state.get("text_backdrop_color", Color.TRANSPARENT)
	var padding: float = state.get("text_backdrop_padding", 20.0)
	backdrop.expand_margin_left = padding
	backdrop.expand_margin_right = padding
	backdrop.expand_margin_top = padding
	backdrop.expand_margin_bottom = padding
	backdrop.set_corner_radius_all(16)
	backdrop.content_margin_left = 0
	backdrop.content_margin_right = 0
	backdrop.content_margin_top = 0
	backdrop.content_margin_bottom = 0
	view.add_theme_stylebox_override("normal", backdrop)
	var reserve := view.get_node_or_null("StoryCaptionShade") as TextureRect
	if _storybook and not view.text.is_empty():
		if reserve == null:
			reserve = _caption_shade(view)
		var measure := font.get_multiline_string_size(view.text, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x, fitted_size)
		var spacing := view.get_theme_constant("line_spacing") * maxi(view.get_line_count() - 1, 0)
		reserve.size = Vector2(minf(measure.x, view.size.x) + 104.0, measure.y + spacing + 38.0)
		reserve.position = ((view.size - reserve.size) * 0.5).round()
		reserve.show()
	elif reserve:
		reserve.hide()
	view.visible = not view.text.is_empty()
	view.modulate.a = 1.0

## 与文本共用缩放和渐隐，整段只排一次，逐字显现时底色不跟着抖动。
func _caption_shade(view: Label) -> TextureRect:
	var layer := TextureRect.new()
	layer.name = "StoryCaptionShade"
	layer.mouse_filter = MOUSE_FILTER_IGNORE
	layer.show_behind_parent = true
	layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0, 0.06, 0.94, 1.0])
	fade.colors = PackedColorArray([Color("#00000000"), Color("#00000062"), Color("#00000062"), Color("#00000000")])
	var shade := GradientTexture2D.new()
	shade.width = 256
	shade.height = 64
	shade.gradient = fade
	layer.texture = shade
	# 同时柔化纵向边缘，让纸纹能透过底色。
	var mask := ShaderMaterial.new()
	mask.shader = preload("res://shaders/hd2d/caption_falloff.gdshader")
	layer.material = mask
	view.add_child(layer)
	return layer

func _configure_storybook() -> void:
	var was_storybook := _storybook
	_storybook = book.storybook_turn_seconds > 0.0
	if not _storybook and not was_storybook:
		return
	if _storybook and _sheet == null:
		_illustration = ShaderMaterial.new()
		_illustration.shader = STORYBOOK_SHADER
		_sheet = ShaderMaterial.new()
		_sheet.shader = STORYBOOK_SHADER
		_sheet.set_shader_parameter("paper", true)
		var song := SystemFont.new()
		song.font_names = PackedStringArray(["SimSun", "Songti SC", "Noto Serif CJK SC", "STSong", "PMingLiU", "Microsoft YaHei"])
		song.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_caption_font = FontVariation.new()
		_caption_font.base_font = song
		_caption_font.spacing_glyph = 2
		_caption_font.variation_embolden = 0.32
	if _storybook:
		background_image.stretch_mode = TextureRect.STRETCH_SCALE
		background_image.material = _sheet
		_sheet.set_shader_parameter("turn", 0.0)
		_sheet.set_shader_parameter("paper_scale", size / (DESIGN_SIZE * canvas.scale))
		text_current.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text_current.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
		text_current.add_theme_font_override("font", _caption_font)
		text_current.add_theme_constant_override("line_spacing", STORYBOOK_LINE_GAP)
	else:
		background_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		text_current.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		text_current.visible_characters_behavior = TextServer.VC_CHARS_BEFORE_SHAPING
		text_current.remove_theme_font_override("font")
		text_current.remove_theme_constant_override("line_spacing")
		text_previous.remove_theme_constant_override("line_spacing")

## Pick black/white against the authored glyph, not the illustration (which may still be drawing).
## 0.179 is the linear luminance at which black and white give equal WCAG contrast.
func _apply_text_contrast(view: Label, state: Dictionary) -> void:
	var ink: Color = state.get("text_color", Color.WHITE)
	var opposite := Color.BLACK if ink.srgb_to_linear().get_luminance() >= 0.179 else Color.WHITE
	var configured_shadow: Color = state.get("text_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	var shadow_offset: Vector2 = state.get("text_shadow_offset", Vector2(2, 2))
	view.add_theme_color_override("font_color", ink)
	view.add_theme_color_override("font_outline_color", Color(opposite, 0.86 * ink.a))
	view.add_theme_constant_override("outline_size", 2)
	view.add_theme_color_override("font_shadow_color", Color(opposite, configured_shadow.a * ink.a))
	view.add_theme_constant_override("shadow_offset_x", int(shadow_offset.x))
	view.add_theme_constant_override("shadow_offset_y", int(shadow_offset.y))
	view.add_theme_constant_override("shadow_outline_size", int(state.get("text_shadow_outline_size", 0)))

func _valid_page(source: Resource, page_index: int) -> bool:
	return source != null and source.has_method("resolve") and page_index >= 0 and page_index < source.pages.size() and source.pages[page_index] != null

func _phase(value: String) -> void:
	var changed: bool = phase != value
	phase = value
	is_transitioning = value in ["enter", "exit", "black_finish"]
	if changed:
		phase_changed.emit(phase)

func _load_page(source: Resource, page_index: int) -> bool:
	_ensure_nodes()
	book = source
	if not _valid_page(source, page_index):
		index = -1
		_clear()
		return false
	index = page_index
	background.color = book.background_color
	background_image.texture = book.background_texture
	background_image.visible = book.background_texture != null
	background_image.modulate = Color.WHITE
	_target = book.resolve(index)
	_cue_index = -1
	_set_image(image_current, _target)
	_configure_palette()
	_configure_storybook()
	_set_image_entrance(1.0)
	_set_text(text_current, _target)
	if _storybook:
		_narration.prepare(text_current.text, 0.0)
	_hide_previous()
	var page: Resource = book.pages[index]
	entrance_duration = maxf(page.image_delay + page.image_duration if image_current.visible else 0.0, page.text_delay + page.text_duration if text_current.visible else 0.0)
	return true

func show_static(source: Resource, page_index: int) -> void:
	stop()
	if _load_page(source, page_index):
		timeline_time = entrance_duration
		_phase("hold")
		page_changed.emit(index)

func play(source: Resource, page_index: int = 0, opening_fade := true) -> void:
	_start(source, page_index, false, opening_fade)

func replay(source: Resource, page_index: int) -> void:
	_start(source, page_index, true)

func _start(source: Resource, page_index: int, single: bool, opening_fade := true) -> void:
	stop()
	_single_page = single
	_finished_sent = false
	if not _load_page(source, page_index):
		return
	is_playing = true
	if use_bookend_fades and not single and opening_fade:
		_opening_left = BOOK_FADE_IN
		_black_alpha(1.0)
	_begin_enter()

func _begin_enter() -> void:
	_phase_time = 0.0
	timeline_time = 0.0
	_phase("enter")
	_apply_enter()
	if entrance_duration <= 0.0:
		_complete_enter()
	page_changed.emit(index)

func _progress(time: float, delay: float, duration: float) -> float:
	if time < delay:
		return 0.0
	return 1.0 if duration <= 0.0 else clampf((time - delay) / duration, 0.0, 1.0)

func _apply_enter() -> void:
	var page: Resource = book.pages[index]
	var progress: float = _progress(_phase_time, page.image_delay, page.image_duration)
	_set_image_entrance(progress)
	if _storybook:
		text_current.visible_characters = 0
		text_current.modulate.a = 0.0
		return
	text_current.modulate.a = _progress(_phase_time, page.text_delay, page.text_duration)

## Keep the color curve on art and blank paper through every playback phase.
## The ink mask is an independent progress value; captions do not use either material.
func _configure_palette() -> void:
	var enabled: bool = book.get("use_parchment_palette") == true
	_ink_material.set_shader_parameter("palette_enabled", enabled)
	_ink_material.set_shader_parameter("palette_source_white", _target.get("palette_source_white", 0.92))
	var accent: Rect2 = _target.get("palette_accent_rect", Rect2())
	_ink_material.set_shader_parameter("palette_accent_rect", Vector4(accent.position.x, accent.position.y, accent.size.x, accent.size.y))
	background_image.material = null
	if enabled and background_image.texture != null:
		_paper_material.set_shader_parameter("palette_enabled", true)
		_paper_material.set_shader_parameter("palette_source_white", book.palette_background_white)
		_paper_material.set_shader_parameter("progress", 1.0)
		background_image.material = _paper_material

func _set_image_entrance(progress: float) -> void:
	if _storybook:
		image_current.material = _illustration
		image_current.modulate.a = smoothstep(0.0, 1.0, progress)
		return
	var draws: bool = image_current.texture != null and book.get("image_entrance_style") == Book.ImageEntrance.INK and progress > 0.0 and progress < 1.0
	var grades: bool = image_current.texture != null and book.get("use_parchment_palette") == true
	_ink_material.set_shader_parameter("progress", progress if draws else 1.0)
	image_current.material = _ink_material if draws or grades else null
	image_current.modulate.a = 1.0 if draws else progress

func _complete_enter() -> void:
	_set_image_entrance(1.0)
	text_current.modulate.a = 1.0
	timeline_time = entrance_duration
	_phase_time = 0.0
	_phase("hold")
	if _storybook:
		if _single_page:
			text_current.visible_characters = -1
		else:
			_apply_hold(0.0)
	if _single_page:
		is_playing = false

## Two text buffers blend captions while the image and paper remain stationary.
func _apply_hold(time: float) -> void:
	var page: Resource = book.pages[index]
	if not _storybook and page.subtitle_offsets.is_empty():
		return
	var cue := -1
	for i in page.subtitle_offsets.size():
		if time >= page.subtitle_offsets[i]:
			cue = i
		else:
			break
	if cue != _cue_index:
		var state := _target.duplicate()
		if cue >= 0:
			state.text = page.subtitle_cues[cue]
		if not _storybook and cue >= 0:
			var previous := _target.duplicate()
			previous.text = page.subtitle_cues[cue - 1] if cue > 0 else _target.text
			_set_text(text_previous, previous)
		_set_text(text_current, state)
		_cue_index = cue
		if _storybook:
			_narration.prepare(text_current.text, page.subtitle_offsets[cue] if cue >= 0 else 0.0)
		subtitle_changed.emit(cue)
	if _storybook:
		_narration.reveal(text_current, time)
		return
	if cue < 0:
		return
	var alpha: float = _progress(time, page.subtitle_offsets[cue], CUE_FADE_SECONDS)
	text_current.modulate.a = alpha
	text_previous.modulate.a = 1.0 - alpha
	text_previous.visible = alpha < 1.0 and not text_previous.text.is_empty()

func has_pending_subtitle() -> bool:
	return index >= 0 and book != null and _cue_index + 1 < book.pages[index].subtitle_cues.size()

func _black_alpha(alpha: float) -> void:
	if is_instance_valid(book_black):
		book_black.modulate.a = alpha
		book_black.visible = alpha > 0.0

func _final_black_exit() -> bool:
	return use_bookend_fades and is_playing and index == book.pages.size() - 1

func _exit_seconds() -> float:
	return BOOK_FADE_OUT if _final_black_exit() else float(book.pages[index].exit_duration)

func _begin_exit() -> void:
	_phase_time = 0.0
	timeline_time = entrance_duration + book.pages[index].hold_seconds
	text_previous.hide()
	if _final_black_exit():
		_start_black_out()
	_phase("exit")
	_apply_exit()
	# Even a zero-duration page exit remains a separate click migration.

func _start_black_out() -> void:
	_opening_left = 0.0
	_closing_from = book_black.modulate.a if book_black.visible else 0.0

func _apply_black_out() -> void:
	_black_alpha(lerpf(_closing_from, 1.0, smoothstep(0.0, BOOK_FADE_OUT, _phase_time)))

func _apply_exit() -> void:
	if _final_black_exit():
		_apply_black_out()
		return
	if _storybook:
		var duration: float = book.pages[index].exit_duration
		var turn: float = minf(book.storybook_turn_seconds, duration) if index + 1 < book.pages.size() else 0.0
		var fade := duration - turn
		text_current.modulate.a = 0.0
		_set_image_entrance(1.0 - _progress(_phase_time, 0.0, fade))
		_sheet.set_shader_parameter("turn", smoothstep(0.0, 1.0, _progress(_phase_time, fade, turn)))
		return
	var alpha: float = 1.0 - _progress(_phase_time, 0.0, book.pages[index].exit_duration)
	image_current.modulate.a = alpha
	text_current.modulate.a = alpha

func _complete_exit() -> void:
	timeline_time = entrance_duration + book.pages[index].hold_seconds + _exit_seconds()
	image_current.modulate.a = 0.0
	text_current.modulate.a = 0.0
	if index + 1 < book.pages.size():
		_load_page(book, index + 1)
		_begin_enter()
	else:
		_finish_book()

func fade_out_and_finish() -> void:
	if not is_playing or phase == "black_finish":
		return
	if not use_bookend_fades:
		_finish_book()
		return
	_start_black_out()
	_phase_time = 0.0
	_phase("black_finish")

func _finish_book() -> void:
	if use_bookend_fades:
		_black_alpha(1.0)
	is_playing = false
	_phase("done")
	if not _finished_sent:
		_finished_sent = true
		finished.emit()

## Scrub the complete finite timeline, including hold on manual pages.
## Does not run, advance, or emit finished; out-of-range times clamp.
func seek(source: Resource, page_index: int, time: float) -> void:
	stop()
	if not _load_page(source, page_index):
		return
	var page: Resource = book.pages[index]
	var exit_start: float = entrance_duration + page.hold_seconds
	var total: float = exit_start + page.exit_duration
	timeline_time = clampf(time if is_finite(time) else 0.0, 0.0, total)
	if timeline_time < entrance_duration:
		_phase_time = timeline_time
		_phase("enter")
		_apply_enter()
	elif timeline_time < exit_start:
		_phase_time = timeline_time - entrance_duration
		_phase("hold")
		_apply_hold(_phase_time)
	elif timeline_time < total:
		_apply_hold(page.hold_seconds)
		text_previous.hide()
		_phase_time = timeline_time - exit_start
		_phase("exit")
		_apply_exit()
	else:
		_phase("done")
		image_current.modulate.a = 0.0
		text_current.modulate.a = 0.0
	page_changed.emit(index)

func _hide_previous() -> void:
	image_previous.visible = false
	image_previous.texture = null
	text_previous.visible = false
	text_previous.text = ""

func _clear() -> void:
	background_image.texture = null
	background_image.material = null
	background_image.hide()
	image_current.texture = null
	image_current.material = null
	image_current.visible = false
	text_current.text = ""
	text_current.visible = false
	_hide_previous()

func stop(keep_black := false) -> void:
	_opening_left = 0.0
	if not keep_black:
		_black_alpha(0.0)
	is_playing = false
	_single_page = false
	_phase_time = 0.0
	timeline_time = 0.0
	_phase("done")

func advance() -> void:
	if not is_playing:
		return
	if _storybook:
		_advance_narration()
		return
	match phase:
		"enter": _complete_enter()
		"hold":
			var page: Resource = book.pages[index]
			if _cue_index >= 0 and _phase_time < page.subtitle_offsets[_cue_index] + CUE_FADE_SECONDS:
				_phase_time = page.subtitle_offsets[_cue_index] + CUE_FADE_SECONDS
				_apply_hold(_phase_time)
				timeline_time = entrance_duration + _phase_time
			elif has_pending_subtitle():
				_phase_time = page.subtitle_offsets[_cue_index + 1] + CUE_FADE_SECONDS
				_apply_hold(_phase_time)
				timeline_time = entrance_duration + _phase_time
			else:
				_begin_exit()
		"exit":
			if not _final_black_exit():
				_complete_exit()

func _advance_narration() -> void:
	if phase == "exit" and not _final_black_exit():
		_complete_exit()
	if phase == "enter":
		_opening_left = 0.0
		_black_alpha(0.0)
		_complete_enter()
	if phase != "hold" or not is_playing:
		return
	# Advance the same clock used by autoplay. A completed line retains its reading time.
	if _phase_time < _narration.end_time:
		_phase_time = _narration.end_time
	elif has_pending_subtitle():
		_phase_time = book.pages[index].subtitle_offsets[_cue_index + 1]
	else:
		_begin_exit()
		return
	_apply_hold(_phase_time)
	timeline_time = entrance_duration + _phase_time

func _process(delta: float) -> void:
	if not is_playing or book == null or index < 0:
		return
	var remaining: float = maxf(0.0, delta)
	if _opening_left > 0.0:
		_opening_left = maxf(0.0, _opening_left - remaining)
		_black_alpha(smoothstep(0.0, BOOK_FADE_IN, _opening_left))
	if phase == "black_finish":
		_phase_time += remaining
		_apply_black_out()
		if _phase_time >= BOOK_FADE_OUT:
			_finish_book()
		return
	# Bound zero-length automatic pages by the number of remaining phases.
	for iteration in range((book.pages.size() - index) * 3 + 3):
		if not is_playing:
			return
		var page: Resource = book.pages[index]
		var duration: float = entrance_duration if phase == "enter" else _exit_seconds()
		if phase == "hold":
			if not page.auto_advance:
				_phase_time += remaining
				if has_pending_subtitle():
					# Manual pages never consume an unread caption without a click.
					var limit: float = page.subtitle_offsets[_cue_index] + CUE_FADE_SECONDS if _cue_index >= 0 else 0.0
					if _storybook:
						limit = _narration.end_time
					_phase_time = minf(_phase_time, limit)
				_apply_hold(_phase_time)
				timeline_time = entrance_duration + minf(_phase_time, page.hold_seconds)
				return
			duration = page.hold_seconds
		var step: float = minf(remaining, maxf(0.0, duration - _phase_time))
		_phase_time += step
		remaining -= step
		timeline_time = _phase_time
		if phase == "hold":
			timeline_time += entrance_duration
		elif phase == "exit":
			timeline_time += entrance_duration + page.hold_seconds
		if phase == "enter":
			_apply_enter()
		elif phase == "hold":
			_apply_hold(_phase_time)
		elif phase == "exit":
			_apply_exit()
		if _phase_time < duration and not is_equal_approx(_phase_time, duration):
			return
		match phase:
			"enter": _complete_enter()
			"hold": _begin_exit()
			"exit": _complete_exit()
		if remaining <= 0.0:
			return

func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled or not is_playing or not is_visible_in_tree():
		return
	var confirm: bool = false
	if event is InputEventKey:
		confirm = event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]
	elif event is InputEventMouseButton:
		confirm = event.pressed and event.button_index == MOUSE_BUTTON_LEFT and get_global_rect().has_point(event.position)
	if confirm:
		get_viewport().set_input_as_handled()
		advance()
