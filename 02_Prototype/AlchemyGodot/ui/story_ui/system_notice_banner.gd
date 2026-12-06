extends Control
## A single non-modal system notice. The caller owns triggering and suppression;
## this view owns text sizing, deduplication, and motion.

const QUEST_STYLE := preload("res://ui/story_ui/quest_hud.gd")
const IN_SECONDS := 0.22
const OUT_SECONDS := 0.26
const TRAVEL := 18.0
const FONT_SIZE := 20
const PAD_X := 34.0
const PAD_Y := 10.0

var line: Label
var scrim: TextureRect
var content: Control
var remaining := 0.0

var _motion := 0.0
var _releasing := false
var _exit_progress := 0.0
var _message := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	content = Control.new()
	content.name = "Banner"
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content)
	scrim = TextureRect.new()
	scrim.name = "SoftScrim"
	scrim.texture = QUEST_STYLE._get_scrim(true)
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(scrim)
	line = Label.new()
	line.name = "Text"
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	line.add_theme_font_override("font", QUEST_STYLE._serif_font())
	line.add_theme_font_size_override("font_size", FONT_SIZE)
	line.add_theme_color_override("font_color", QUEST_STYLE.BIRCH)
	line.add_theme_color_override("font_shadow_color", Color(0.04, 0.05, 0.04, 0.85))
	line.add_theme_constant_override("shadow_offset_x", 1)
	line.add_theme_constant_override("shadow_offset_y", 2)
	content.add_child(line)
	resized.connect(_layout)
	dismiss()


func present(message: String, hold_seconds := 2.2) -> void:
	var text := QUEST_STYLE._single_line(message)
	if text.is_empty():
		return
	if not visible:
		_motion = 0.0
	elif _releasing:
		# Map the outgoing cubic curve to the incoming one. A repeated F
		# during exit keeps the current alpha and position.
		_motion = 1.0 - pow(_exit_progress * _exit_progress, 1.0 / 3.0)
	var remeasure := not visible or _message != text
	_message = text
	remaining = maxf(0.0, hold_seconds)
	_releasing = false
	show()
	if remeasure:
		_layout()
	else:
		_place()


func advance(delta: float) -> void:
	if not visible or delta <= 0.0:
		return
	if not _releasing and _motion < 1.0:
		var enter_step := minf(delta, (1.0 - _motion) * IN_SECONDS)
		_motion = minf(1.0, _motion + enter_step / IN_SECONDS)
		delta -= enter_step
	if not _releasing:
		var hold_step := minf(remaining, delta)
		remaining -= hold_step
		delta -= hold_step
		if is_zero_approx(remaining) and is_equal_approx(_motion, 1.0):
			_releasing = true
			_exit_progress = 0.0
	if _releasing:
		_exit_progress = minf(1.0, _exit_progress + delta / OUT_SECONDS)
		if _exit_progress >= 1.0:
			dismiss()
			return
	_place()


func dismiss() -> void:
	remaining = 0.0
	_motion = 0.0
	_exit_progress = 0.0
	_releasing = false
	_message = ""
	if line != null:
		line.text = ""
	hide()


func _layout() -> void:
	if not visible or _message.is_empty():
		return
	var font := line.get_theme_font("font")
	var max_width := maxf(56.0, minf(584.0, size.x - 120.0))
	var natural_width := ceilf(font.get_string_size(_message, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x) + 6.0
	var text_width := minf(max_width, natural_width)
	var wrapped := _message
	if natural_width > max_width:
		# Lay out the text once. A Label with built-in autowrap can keep
		# the tall minimum from the original zero-width layout.
		var paragraph := TextParagraph.new()
		paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
		paragraph.width = text_width - 4.0
		paragraph.add_string(_message, font, FONT_SIZE)
		var lines := PackedStringArray()
		for i in paragraph.get_line_count():
			var span := paragraph.get_line_range(i)
			lines.append(_message.substr(span.x, span.y - span.x).strip_edges())
		wrapped = "\n".join(lines)
	line.text = wrapped
	var text_height := maxf(26.0, line.get_minimum_size().y)
	scrim.size = Vector2(text_width + PAD_X * 2.0, text_height + PAD_Y * 2.0)
	line.position = Vector2(PAD_X, PAD_Y)
	line.size = Vector2(text_width, text_height)
	_place()


func _place() -> void:
	var visibility := 1.0 - pow(_exit_progress, 2.0) if _releasing else 1.0 - pow(1.0 - _motion, 3.0)
	content.position = Vector2(roundf((size.x - scrim.size.x) * 0.5),
			roundf(clampf(size.y * 0.165, 70.0, 148.0) - TRAVEL * (1.0 - visibility)))
	content.modulate.a = visibility
