extends Control
## Shared village task and combat event tracker. Callers own content/sliding timers;
## this node owns how that content appears, changes and leaves.

const COMPASS := preload("res://ui/story_ui/quest_compass.gd")
const TARGET_ART := preload("res://ui/story_ui/quest_target.svg")
const FOLIO := preload("res://scripts/hd2d/folio.gd")
const BIRCH := Color("#f1e8cb")
const SECONDARY := Color("#ece0c3")
const DETAIL_COLOR := Color("#d5c7a7")
const ICON_SIZE := 26
const LABEL_GAP := 12
const TITLE_SIZE := 20
const DESCRIPTION_SIZE := 15
const DETAIL_SIZE := 14
const SECOND_LINE_OFFSET := 31.0
const DETAIL_LINE_GAP := 22.0
const MAX_TEXT_WIDTH := 426.0

const TEXT_IN_SECONDS := 1.0
const SCRIM_SECONDS := 1.5
const FADE_OUT_SECONDS := 1.5
const DESCRIPTION_SWAP_SECONDS := 0.8

## Logical Godot coordinates at 1280 × 720. Village uses the location-row inset.
@export var content_origin := Vector2(51, 80):
	set(value):
		content_origin = value
		_layout()

static var _scrims: Dictionary = {}
static var _display_serif: SystemFont

var _state: Dictionary = {}
var _old_state: Dictionary = {}
var _foreground: Dictionary = {}
var _history: Dictionary = {}
var _outgoing: Control
var _body_ghost: Label
var _entrance: Tween
var _exit: Tween
var _body_swap: Tween
var _new_text_alpha := 0.0
var _compass: COMPASS

# Only village tasks request a bearing. Event trackers keep their own layout.
func install_compass() -> COMPASS:
	_compass = COMPASS.new()
	add_child(_compass)
	return _compass

func present_direction(bearing: Vector2, meters: float) -> void:
	var previous := _compass.size.x if _compass.visible else 0.0
	_compass.present(bearing, meters)
	_compass.modulate.a = _new_text_alpha
	if previous != (_compass.size.x if _compass.visible else 0.0):
		_layout()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	_outgoing = Control.new()
	_outgoing.name = "OutgoingContent"
	_outgoing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_outgoing)
	_history = _build_layer(_outgoing)
	_outgoing.hide()
	_foreground = _build_layer(self, true)
	resized.connect(_layout)
	if _state.is_empty():
		hide()
	else:
		_show_front(0.0, 0.0)

## Same identity keeps the title and scrim standing. A changed semantic
## description dissolves locally; a ticking number belongs in detail_text.
## A completely empty presentation always fades out the current tracker.
func present(title_text: String, description_text: String, identity: String = "", show_icon: bool = true, detail_text: String = "", extra_detail_text: String = "") -> void:
	var title := _single_line(title_text)
	var description := _single_line(description_text)
	var detail := _single_line(detail_text)
	var extra_detail := _single_line(extra_detail_text)
	var next: Dictionary = {}
	if not title.is_empty() or not description.is_empty() or not detail.is_empty() or not extra_detail.is_empty():
		var fallback_identity := title if not title.is_empty() else (description if not description.is_empty() else (detail if not detail.is_empty() else extra_detail))
		next = {
			"identity": identity if not identity.is_empty() else fallback_identity,
			"icon": show_icon, "title": title, "description": description, "detail": detail, "extra_detail": extra_detail,
		}
	if _state == next:
		return
	if _foreground.is_empty():
		_state = next
		return
	if not _state.is_empty() and _same_identity(_state, next):
		_update_front(next)
		return
	var returning := _same_identity(_old_state, next)
	var text_start: float = _history.title.modulate.a if returning else 0.0
	var scrim_start: float = _history.scrim.modulate.a if returning else 0.0
	if returning:
		_stop_exit()
	if not _state.is_empty():
		_retire_front(not next.is_empty())
	_state = next
	if _state.is_empty():
		_stop_entrance()
		_stop_body_swap()
		_apply_state(_foreground, _state)
		if not _outgoing.visible:
			hide()
		return
	_show_front(text_start, scrim_start)

func _same_identity(previous: Dictionary, next: Dictionary) -> bool:
	return not previous.is_empty() and not next.is_empty() and previous.identity == next.identity and previous.icon == next.icon

func _show_front(text_start: float, scrim_start: float) -> void:
	_stop_entrance()
	_stop_body_swap()
	_apply_state(_foreground, _state)
	_layout()
	show()
	_set_layer_text_alpha(text_start, _foreground)
	_foreground.scrim.modulate.a = scrim_start
	_entrance = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_entrance.tween_method(_set_layer_text_alpha.bind(_foreground), text_start, 1.0, maxf(0.01, TEXT_IN_SECONDS * (1.0 - text_start)))
	_entrance.tween_property(_foreground.scrim, "modulate:a", 1.0, maxf(0.01, SCRIM_SECONDS * (1.0 - scrim_start)))

func _update_front(next: Dictionary) -> void:
	var previous := _state
	if previous.description != next.description:
		var ghost_text: String = previous.description
		var ghost_alpha: float = _foreground.description.self_modulate.a
		# A fast semantic update during a dissolve keeps the more readable
		# line, rather than replacing it with a nearly invisible snapshot.
		if _body_ghost.visible and _body_ghost.self_modulate.a > ghost_alpha:
			ghost_text = _body_ghost.text
			ghost_alpha = _body_ghost.self_modulate.a
		_stop_body_swap()
		_body_ghost.text = ghost_text
		_body_ghost.visible = not ghost_text.is_empty()
		_body_ghost.self_modulate.a = ghost_alpha
		_foreground.description.self_modulate.a = 0.0
		_body_swap = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_body_swap.tween_property(_body_ghost, "self_modulate:a", 0.0, DESCRIPTION_SWAP_SECONDS)
		_body_swap.tween_property(_foreground.description, "self_modulate:a", 1.0, DESCRIPTION_SWAP_SECONDS)
		_body_swap.chain().tween_callback(_finish_body_swap)
	_state = next
	_apply_state(_foreground, _state)
	_layout()

func _finish_body_swap() -> void:
	_body_ghost.hide()
	_layout()

func _retire_front(replacing: bool) -> void:
	var front_text: float = _new_text_alpha
	var front_scrim: float = _foreground.scrim.modulate.a
	# Latest changes can arrive in back-to-back frames; never throw a visible
	# outgoing title away to replace it with a nearly transparent incoming one.
	if _outgoing.visible and front_text < float(_history.title.modulate.a) * 0.38:
		return
	if front_text < 0.006 and front_scrim < 0.006:
		return
	_stop_exit()
	_old_state = _state.duplicate()
	if _body_ghost.visible and _body_ghost.self_modulate.a > _foreground.description.self_modulate.a:
		_old_state.description = _body_ghost.text
	_apply_state(_history, _old_state)
	_set_layer_text_alpha(front_text, _history)
	_history.scrim.modulate.a = front_scrim
	_outgoing.show()
	_layout_layer(_history, _old_state)
	_exit = create_tween().set_parallel(true)
	# The old text yields a little earlier on a new task, so two long lines
	# do not stay superimposed. An ordinary dismissal lasts the full 1.5s.
	_exit.tween_method(_set_layer_text_alpha.bind(_history), front_text, 0.0, FADE_OUT_SECONDS).set_trans(
		Tween.TRANS_CUBIC if replacing else Tween.TRANS_SINE).set_ease(
		Tween.EASE_OUT if replacing else Tween.EASE_IN_OUT)
	_exit.tween_property(_history.scrim, "modulate:a", 0.0, FADE_OUT_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_exit.chain().tween_callback(_on_exit_complete)

func _on_exit_complete() -> void:
	_outgoing.hide()
	_old_state = {}
	if _state.is_empty():
		hide()

func _stop_entrance() -> void:
	if _entrance != null and _entrance.is_valid():
		_entrance.kill()

func _stop_exit() -> void:
	if _exit != null and _exit.is_valid():
		_exit.kill()
	_outgoing.hide()
	_old_state = {}

func _stop_body_swap() -> void:
	if _body_swap != null and _body_swap.is_valid():
		_body_swap.kill()
	if _body_ghost != null:
		_body_ghost.hide()
	_foreground.description.self_modulate.a = 1.0

func _set_layer_text_alpha(alpha: float, layer: Dictionary) -> void:
	if layer == _foreground:
		_new_text_alpha = alpha
		if _compass:
			_compass.modulate.a = alpha
	for key in ["icon", "title", "description", "detail", "extra_detail"]:
		layer[key].modulate.a = alpha
	if layer == _foreground and _body_ghost != null:
		_body_ghost.modulate.a = alpha

func _build_layer(parent: Control, primary := false) -> Dictionary:
	var scrim := _texture_rect(parent, "SoftScrim", _get_scrim())
	var icon := _texture_rect(parent, "TaskDiamond", TARGET_ART)
	var title := _line(parent, "TaskTitle", TITLE_SIZE, BIRCH)
	title.add_theme_font_override("font", _serif_font())
	if primary:
		_body_ghost = _line(parent, "OutgoingDescription", DESCRIPTION_SIZE, SECONDARY)
		_style_minor(_body_ghost)
		_body_ghost.hide()
	var description := _line(parent, "TaskDescription", DESCRIPTION_SIZE, SECONDARY)
	_style_minor(description)
	var detail := _line(parent, "TaskDetail", DETAIL_SIZE, DETAIL_COLOR)
	_style_minor(detail)
	var extra_detail := _line(parent, "TaskExtraDetail", DETAIL_SIZE, Color("#efcf92"))
	_style_minor(extra_detail)
	return {"scrim": scrim, "icon": icon, "title": title, "description": description, "detail": detail,
		"extra_detail": extra_detail}

func _apply_state(layer: Dictionary, state: Dictionary) -> void:
	layer.scrim.visible = not state.is_empty()
	layer.icon.visible = state.get("icon", false)
	for key in ["title", "description", "detail", "extra_detail"]:
		var label: Label = layer[key]
		label.text = state.get(key, "")
		label.visible = not label.text.is_empty()

func _layout() -> void:
	if _foreground.is_empty():
		return
	_layout_layer(_foreground, _state)
	if is_instance_valid(_body_ghost):
		_body_ghost.position = _foreground.description.position
		_body_ghost.size = _foreground.description.size
	_layout_layer(_history, _old_state)

func _layout_layer(layer: Dictionary, state: Dictionary) -> void:
	if state.is_empty():
		return
	var origin := content_origin
	var icon_width := ICON_SIZE + LABEL_GAP if state.icon else 0
	var text_x := origin.x + icon_width
	var available := maxf(1.0, size.x - text_x - 18.0)
	var title: Label = layer.title
	var description: Label = layer.description
	var detail: Label = layer.detail
	var extra_detail: Label = layer.extra_detail
	var inset := 0.0
	if layer == _foreground and _compass and _compass.visible:
		inset = _compass.size.x + 14.0
	var text_width := maxf(_text_width(title, TITLE_SIZE), maxf(_text_width(description, DESCRIPTION_SIZE) + inset,
		maxf(_text_width(detail, DETAIL_SIZE), _text_width(extra_detail, DETAIL_SIZE))))
	if title == _foreground.get("title") and _body_ghost.visible:
		text_width = maxf(text_width, _text_width(_body_ghost, DESCRIPTION_SIZE) + inset)
	text_width = minf(available, minf(MAX_TEXT_WIDTH, ceilf(text_width) + 4.0))
	var title_height := maxf(32.0, title.get_theme_font("font").get_height(TITLE_SIZE))
	var description_height := maxf(22.0, description.get_theme_font("font").get_height(DESCRIPTION_SIZE))
	var detail_height := maxf(20.0, detail.get_theme_font("font").get_height(DETAIL_SIZE))
	var has_title := not title.text.is_empty()
	var has_description: bool = not description.text.is_empty() or (title == _foreground.get("title") and _body_ghost.visible)
	var has_detail := not detail.text.is_empty()
	# Keep the village's existing trim and line spacing.
	var description_offset := SECOND_LINE_OFFSET if has_title else 7.0
	var detail_offset := description_offset + DETAIL_LINE_GAP if has_description else description_offset
	var extra_offset := detail_offset + DETAIL_LINE_GAP if has_detail else detail_offset
	var line_height := maxf(title_height if has_title else 0.0, maxf(
		(description_offset + description_height) if has_description else 0.0, maxf(
		(detail_offset + detail_height) if has_detail else 0.0,
		(extra_offset + detail_height) if not extra_detail.text.is_empty() else 0.0)))
	title.position = Vector2(text_x, origin.y)
	title.size = Vector2(text_width, title_height)
	description.position = Vector2(text_x + inset, origin.y + description_offset)
	description.size = Vector2(maxf(1.0, text_width - inset), description_height)
	if inset > 0.0:
		_compass.position = Vector2(text_x, roundf(description.position.y + (description_height - _compass.size.y) * 0.5))
	detail.position = Vector2(text_x, origin.y + detail_offset)
	detail.size = Vector2(text_width, detail_height)
	extra_detail.position = Vector2(text_x, origin.y + extra_offset)
	extra_detail.size = Vector2(text_width, detail_height)
	layer.icon.size = Vector2(ICON_SIZE, ICON_SIZE)
	layer.icon.position = Vector2(origin.x, roundf(origin.y + maxf(line_height, 40.0) * 0.5 - ICON_SIZE * 0.5))
	layer.scrim.position = origin - Vector2(28, 13)
	layer.scrim.size = Vector2(28.0 + icon_width + maxf(90.0, text_width) + 64.0, maxf(line_height, 40.0) + 24.0)

func _text_width(label: Label, font_size: int) -> float:
	return label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x

func _texture_rect(parent: Control, node_name: String, art: Texture2D) -> TextureRect:
	var node := TextureRect.new()
	node.name = node_name
	node.texture = art
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	return node

func _line(parent: Control, node_name: String, font_size: int, color: Color) -> Label:
	var node := Label.new()
	node.name = node_name
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.clip_text = true
	node.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.add_theme_font_size_override("font_size", font_size)
	node.add_theme_color_override("font_color", color)
	node.add_theme_color_override("font_shadow_color", Color(0.04, 0.05, 0.04, 0.85))
	node.add_theme_constant_override("shadow_offset_x", 1)
	node.add_theme_color_override("font_outline_color", Color(FOLIO.DEEP, .86))
	node.add_theme_constant_override("outline_size", 2)
	node.add_theme_constant_override("shadow_offset_y", 1)
	node.add_theme_constant_override("shadow_outline_size", 1)
	if font_size == TITLE_SIZE:
		node.add_theme_color_override("font_color", FOLIO.HONEY)
	parent.add_child(node)
	return node

func _style_minor(label: Label) -> void:
	label.add_theme_color_override("font_shadow_color", Color(0.04, 0.05, 0.04, 0.68))
	label.add_theme_constant_override("shadow_outline_size", 1)

static func _single_line(value: String) -> String:
	return value.replace("\r\n", " ").replace("\n", " ").replace("\r", " ").strip_edges()

static func _serif_font() -> SystemFont:
	if _display_serif == null:
		_display_serif = SystemFont.new()
		# Source Han / Noto on Linux, locally installed Song-style faces on
		# Windows and macOS. System glyph fallback retains legibility on PC
		# installations missing the first-choice CJK face.
		_display_serif.font_names = PackedStringArray([
			"Noto Serif CJK SC", "Source Han Serif SC", "SimSun", "宋体", "Songti SC", "Noto Serif", "serif"
		])
		_display_serif.fallbacks = [preload("res://ui/fonts/TrialFallback.res")]
		_display_serif.font_weight = 680
	return _display_serif

static func _get_scrim(centered := false) -> Texture2D:
	var key := int(centered)
	if _scrims.has(key):
		return _scrims[key]
	var ink := Color(FOLIO.DEEP, .68)
	var top := .25 if centered else .19
	var bottom := .75 if centered else .78
	var left := .08 if centered else .10
	var right := .92 if centered else .77
	const TEX_SIZE := Vector2i(160, 64)
	var image := Image.create_empty(TEX_SIZE.x, TEX_SIZE.y, false, Image.FORMAT_RGBA8)
	for y in TEX_SIZE.y:
		var v := float(y) / float(TEX_SIZE.y - 1)
		var vertical := smoothstep(0.0, top, v) * (1.0 - smoothstep(bottom, 1.0, v))
		for x in TEX_SIZE.x:
			var u := float(x) / float(TEX_SIZE.x - 1)
			var horizontal := smoothstep(0.0, left, u) * (1.0 - smoothstep(right, 1.0, u))
			image.set_pixel(x, y, Color(ink, ink.a * horizontal * vertical))
	var texture := ImageTexture.create_from_image(image)
	_scrims[key] = texture
	return texture
