extends Button
## 只负责跳过按钮的外观和定位。各页面自行连接 pressed、处理确认和快捷键。

const HIT_SIZE := Vector2(120, 48)
const FONT_SIZE := 31
const SHADOW := Color(0.0, 0.0, 0.0, 0.58)

func _ready() -> void:
	text = "Skip"
	flat = true
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	custom_minimum_size = custom_minimum_size.max(Vector2(110, 40))
	# 保留原生 Button 的文字与交互，用同一条基线画文字、实心箭头和阴影。
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, empty)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_disabled_color", "font_focus_color"]:
		add_theme_color_override(state, Color.TRANSPARENT)
	add_theme_constant_override("outline_size", 0)

func place_top_right(parent_scale := 1.0) -> void:
	# 工房有自己的等比缩放画布，抵消该缩放，保持与全屏剧情一致。
	set_anchors_preset(PRESET_TOP_RIGHT)
	scale = Vector2.ONE / parent_scale
	offset_left = -128.0 / parent_scale
	offset_top = 49.0 / parent_scale
	size = HIT_SIZE

func _draw() -> void:
	var ink := Color.WHITE
	var center := (size * 0.5).round() - Vector2(0, 2)
	if disabled:
		ink.a = 0.45
	elif get_draw_mode() in [DRAW_PRESSED, DRAW_HOVER_PRESSED]:
		center.y += 2.0
	elif is_hovered() or has_focus():
		ink = Color("#ffe5a6")
	_draw_mark(center + Vector2(1, 2), Color(SHADOW, SHADOW.a * ink.a))
	_draw_mark(center, ink)
	draw_set_transform(Vector2.ZERO)

func _draw_mark(center: Vector2, ink: Color) -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	draw_set_transform(center + Vector2(-51, 9), 0.0, Vector2(61.0 / width, 1.0))
	draw_string(font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, ink)
	draw_set_transform(center)
	for x in [19, 31]:
		var points := PackedVector2Array([Vector2(x, -10), Vector2(x + 18, 0), Vector2(x, 10)])
		draw_colored_polygon(points, ink)
		points.append(points[0])
		draw_polyline(points, ink, 1.0, true)
