extends Control
## Village-only two-line tracker. The story runtime supplies the player-facing
## title/description; this view does not choose a task or track progress.

const TARGET_ART := preload("res://ui/story_ui/quest_target.svg")
const BIRCH := Color("#f1e8cb")
const SECONDARY := Color("#ece0c3")
const ICON_SIZE := 26
const LABEL_GAP := 12
const TITLE_SIZE := 26
const DESCRIPTION_SIZE := 15
const SECOND_LINE_OFFSET := 31.0
const MAX_TEXT_WIDTH := 426.0

## Logical Godot coordinates at 1280 × 720, aligned to the location row.
@export var content_origin := Vector2(51, 80):
	set(value):
		content_origin = value
		_layout()

static var _scrim_texture: Texture2D
static var _display_serif: SystemFont

var _title_text := ""
var _description_text := ""
var _last_title := ""
var _last_description := ""
var _scrim: TextureRect
var _icon: TextureRect
var _title: Label
var _description: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	_scrim = _texture_rect("SoftScrim", _get_scrim())
	_icon = _texture_rect("TaskDiamond", TARGET_ART)
	_title = _line("TaskTitle", TITLE_SIZE, BIRCH)
	_title.add_theme_font_override("font", _serif_font())
	_description = _line("TaskDescription", DESCRIPTION_SIZE, SECONDARY)
	_description.add_theme_color_override("font_shadow_color", Color(0.04, 0.05, 0.04, 0.68))
	_description.add_theme_constant_override("shadow_outline_size", 1)
	resized.connect(_layout)
	_refresh()

func present(title_text: String, description_text: String) -> void:
	if title_text == _last_title and description_text == _last_description:
		return
	_last_title = title_text
	_last_description = description_text
	_title_text = _single_line(title_text)
	_description_text = _single_line(description_text)
	if _title != null:
		_refresh()

func _refresh() -> void:
	visible = not _title_text.is_empty() or not _description_text.is_empty()
	_title.text = _title_text
	_title.visible = not _title_text.is_empty()
	_description.text = _description_text
	_description.visible = not _description_text.is_empty()
	_layout()

func _layout() -> void:
	if _title == null:
		return
	var origin := content_origin
	var text_x := origin.x + ICON_SIZE + LABEL_GAP
	var available := maxf(1.0, size.x - text_x - 18.0)
	var title_width := _title.get_theme_font("font").get_string_size(_title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_SIZE).x
	var description_width := _description.get_theme_font("font").get_string_size(_description_text, HORIZONTAL_ALIGNMENT_LEFT, -1, DESCRIPTION_SIZE).x
	var text_width := minf(available, minf(MAX_TEXT_WIDTH, ceilf(maxf(title_width, description_width)) + 4.0))
	var title_height := maxf(32.0, _title.get_theme_font("font").get_height(TITLE_SIZE))
	var description_height := maxf(22.0, _description.get_theme_font("font").get_height(DESCRIPTION_SIZE))
	var has_title := not _title_text.is_empty()
	var has_description := not _description_text.is_empty()
	var title_y := origin.y
	# Avoid doubling the OS font's extra leading between the two visual rows.
	# The label still has its full natural height for all installed serif faces.
	var description_offset := SECOND_LINE_OFFSET if has_title else 7.0
	var description_y := origin.y + description_offset
	var line_height := maxf(title_height if has_title else 0.0, (description_offset + description_height) if has_description else 0.0)
	_title.position = Vector2(text_x, title_y)
	_title.size = Vector2(text_width, title_height)
	_description.position = Vector2(text_x, description_y)
	_description.size = Vector2(text_width, description_height)
	_icon.size = Vector2(ICON_SIZE, ICON_SIZE)
	_icon.position = Vector2(origin.x, roundf(origin.y + maxf(line_height, 40.0) * 0.5 - ICON_SIZE * 0.5))
	_scrim.position = origin - Vector2(28, 13)
	_scrim.size = Vector2(28.0 + ICON_SIZE + LABEL_GAP + maxf(90.0, text_width) + 64.0, maxf(line_height, 40.0) + 24.0)

func _texture_rect(node_name: String, art: Texture2D) -> TextureRect:
	var node := TextureRect.new()
	node.name = node_name
	node.texture = art
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(node)
	return node

func _line(node_name: String, font_size: int, color: Color) -> Label:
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
	node.add_theme_constant_override("shadow_offset_y", 2)
	node.add_theme_constant_override("shadow_outline_size", 2)
	add_child(node)
	return node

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
		_display_serif.font_weight = 680
	return _display_serif

static func _get_scrim() -> Texture2D:
	if _scrim_texture != null:
		return _scrim_texture
	const TEX_SIZE := Vector2i(160, 64)
	var image := Image.create_empty(TEX_SIZE.x, TEX_SIZE.y, false, Image.FORMAT_RGBA8)
	for y in TEX_SIZE.y:
		var v := float(y) / float(TEX_SIZE.y - 1)
		var vertical := smoothstep(0.0, 0.30, v) * (1.0 - smoothstep(0.58, 1.0, v))
		for x in TEX_SIZE.x:
			var u := float(x) / float(TEX_SIZE.x - 1)
			var horizontal := smoothstep(0.0, 0.18, u) * (1.0 - smoothstep(0.47, 1.0, u))
			image.set_pixel(x, y, Color(0.069, 0.087, 0.074, 0.55 * horizontal * vertical))
	_scrim_texture = ImageTexture.create_from_image(image)
	return _scrim_texture
