extends RefCounted
## Small common palette for the atlas, forge, title and system controls.
## Both art sets share the same interactive controls and modal backdrops.
const VEIL := preload("res://ui/workshop_veil.tres")
const INK := Color("#311e14")
const DEEP := Color("#20120d")
const LINE := Color("#956436")
const GOLD := Color("#edbf78")
const PAPER := Color("#fff0d2")
const MINT := Color("#92d9ca")
const HONEY := Color("#ffda94")
const MUTED := Color("#d8b993")
const EDGE := Color("#61412c")
const COPPER := Color("#593723")
const BRASS := Color("#c28c51")
static var _display_font: SystemFont


static func veil(shade: ColorRect) -> void:
	shade.material = VEIL
	shade.color = Color(1, 1, 1, 0.87)


static func box(fill: Color, edge: Color, r := 4, width := 1) -> StyleBoxFlat:
	var result := StyleBoxFlat.new()
	result.bg_color = fill
	result.border_color = edge
	result.set_border_width_all(width)
	result.set_corner_radius_all(r)
	result.corner_detail = 5
	return result


static func display_font() -> SystemFont:
	if not _display_font:
		_display_font = SystemFont.new()
		_display_font.font_names = PackedStringArray(["SimSun", "Songti SC", "Noto Serif CJK SC", "Microsoft YaHei"])
		_display_font.font_weight = 600
		_display_font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_display_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		_display_font.allow_system_fallback = true
	return _display_font


static func plate(fill: Color, edge: Color, pad := 8.0) -> StyleBoxFlat:
	var style := box(fill, edge)
	style.content_margin_left = pad
	style.content_margin_right = pad
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	return style


static func theme() -> Theme:
	var t := preload("res://ui/theme.tres").duplicate() as Theme
	var outer := box(DEEP, LINE, 7)
	outer.shadow_color = Color("#16090499")
	outer.shadow_size = 8
	t.set_stylebox("panel", "Panel", outer)
	var dialog := plate(INK, LINE, 24)
	dialog.content_margin_top = 22
	dialog.content_margin_bottom = 20
	t.set_stylebox("panel", "AcceptDialog", dialog)
	t.set_constant("buttons_separation", "AcceptDialog", 12)
	t.set_constant("buttons_min_width", "AcceptDialog", 124)
	t.set_constant("buttons_min_height", "AcceptDialog", 41)
	var border := box(DEEP, BRASS, 7)
	border.expand_margin_top = 38
	border.shadow_color = Color("#130705a6")
	border.shadow_size = 10
	t.set_stylebox("embedded_border", "Window", border)
	t.set_stylebox("embedded_unfocused_border", "Window", border)
	t.set_color("title_color", "Window", GOLD)
	t.set_constant("title_height", "Window", 38)
	t.set_constant("close_h_offset", "Window", 27)
	t.set_constant("close_v_offset", "Window", 27)
	t.set_font("title_font", "Window", display_font())
	t.set_font_size("title_font_size", "Window", 19)
	t.set_stylebox("panel", "PanelContainer", box(INK, LINE))
	t.set_stylebox("panel", "PopupPanel", outer)
	t.set_stylebox("panel", "PopupMenu", outer)
	t.set_stylebox("hover", "PopupMenu", box(COPPER, HONEY))
	t.set_color("font_color", "PopupMenu", PAPER)
	t.set_color("font_hover_color", "PopupMenu", GOLD)
	t.set_color("font_disabled_color", "PopupMenu", Color("#b2987a"))
	t.set_constant("v_separation", "PopupMenu", 10)
	t.set_constant("h_separation", "PopupMenu", 9)
	t.set_color("font_color", "Label", PAPER)
	t.set_color("default_color", "RichTextLabel", PAPER)
	var focus := box(Color.TRANSPARENT, GOLD, 4, 2)
	var normal := plate(INK, LINE)
	var hover := plate(COPPER, GOLD)
	var pressed := plate(Color("#784f2b"), GOLD)
	var disabled := plate(Color("#23150e"), Color("#503824"))
	for kind: String in ["Button", "OptionButton", "MenuButton", "CheckButton", "CheckBox"]:
		if kind != "CheckBox" and kind != "CheckButton":
			t.set_stylebox("normal", kind, normal)
			t.set_stylebox("hover", kind, hover)
			t.set_stylebox("pressed", kind, pressed)
			t.set_stylebox("hover_pressed", kind, pressed)
			t.set_stylebox("disabled", kind, disabled)
		t.set_stylebox("focus", kind, focus)
		t.set_color("font_color", kind, PAPER)
		t.set_color("font_focus_color", kind, GOLD)
		t.set_color("font_hover_color", kind, GOLD)
		t.set_color("font_pressed_color", kind, HONEY)
		t.set_color("font_hover_pressed_color", kind, HONEY)
		t.set_color("font_disabled_color", kind, Color("#b2987a"))
	t.set_stylebox("normal", "LineEdit", plate(DEEP, LINE))
	t.set_stylebox("focus", "LineEdit", focus)
	t.set_color("font_color", "LineEdit", PAPER)
	t.set_color("caret_color", "LineEdit", GOLD)
	t.set_color("selection_color", "LineEdit", Color("#784f2b"))
	t.set_stylebox("tab_unselected", "TabContainer", normal)
	t.set_stylebox("tab_selected", "TabContainer", pressed)
	t.set_stylebox("tab_hovered", "TabContainer", hover)
	t.set_stylebox("panel", "TabContainer", box(DEEP, LINE))
	t.set_color("font_selected_color", "TabContainer", GOLD)
	t.set_color("font_unselected_color", "TabContainer", MUTED)
	t.set_color("font_hovered_color", "TabContainer", HONEY)
	for kind: String in ["HScrollBar", "VScrollBar"]:
		var track := box(Color("#170e09"), Color.TRANSPARENT, 3, 0)
		track.set_content_margin_all(4)
		var grip := box(Color("#a98b60"), Color.TRANSPARENT, 3, 0)
		grip.set_content_margin_all(4)
		t.set_stylebox("scroll", kind, track)
		t.set_stylebox("grabber", kind, grip)
		t.set_stylebox("grabber_highlight", kind, box(GOLD, Color.TRANSPARENT, 3, 0))
		t.set_stylebox("grabber_pressed", kind, box(HONEY, Color.TRANSPARENT, 3, 0))
	var tooltip := plate(Color("#24150ff9"), LINE, 12.0)
	tooltip.content_margin_top = 8
	tooltip.content_margin_bottom = 8
	t.set_stylebox("panel", "TooltipPanel", tooltip)
	t.set_color("font_color", "TooltipLabel", PAPER)
	t.set_font_size("font_size", "TooltipLabel", 16)
	return t


## The menu can change art sets between openings of the same dialog. Keep
## its native focus, modal lifetime and callbacks, and reevaluate on popup.
static func attach_dialog(dialog: ConfirmationDialog) -> void:
	var shade := ColorRect.new()
	shade.name = "DialogShade"
	veil(shade)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.hide()
	dialog.get_parent().add_child(shade,true)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dialog.visibility_changed.connect(_sync_shade.bind(dialog, shade))
	prepare_dialog(dialog)


static func prepare_dialog(dialog: ConfirmationDialog) -> void:
	# The theme affects the minimum size and must precede popup_centered().
	dialog.theme = dialog.get_tree().root.theme


static func _sync_shade(dialog: ConfirmationDialog, shade: ColorRect) -> void:
	if is_instance_valid(shade):
		shade.visible = dialog.visible


static func action(button: Button, primary := false, size := 16) -> void:
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", size)
	button.add_theme_stylebox_override("normal", plate(GOLD if primary else INK, PAPER if primary else LINE))
	button.add_theme_stylebox_override("hover", plate(PAPER if primary else COPPER, GOLD))
	var pressed := plate(BRASS if primary else DEEP, HONEY)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover_pressed", pressed)
	button.add_theme_stylebox_override("disabled", plate(INK, EDGE))
	button.add_theme_stylebox_override("focus", box(Color.TRANSPARENT, HONEY if primary else GOLD, 4, 2))
	for state in ["font_color", "font_pressed_color", "font_focus_color", "font_hover_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, DEEP if primary else (PAPER if state == "font_color" else GOLD))
	button.add_theme_color_override("font_disabled_color", MUTED)


static func draw_frame(node: Control) -> void:
	var area := Rect2(Vector2.ZERO, node.size)
	var rim := box(Color("#24150ffa"), BRASS, 8)
	rim.shadow_color = Color("#180a05b0")
	rim.shadow_size = 14
	node.draw_style_box(rim, area)
	node.draw_style_box(box(Color.TRANSPARENT, Color("#73482c"), 5), area.grow(-6))
	corners(node, 9, 26)
	for y: float in [6.0, node.size.y - 6]:
		var center := Vector2(node.size.x / 2, y)
		node.draw_line(center - Vector2(54, 0), center + Vector2(54, 0), BRASS)
		diamond(node, center, 9, DEEP)
		diamond(node, center, 6, GOLD)


static func draw_border(node: Control) -> void:
	node.draw_rect(Rect2(Vector2.ZERO, node.size), LINE, false, 2)
	corners(node, 3, 12)


static func corners(node: Control, inset: float, length: float) -> void:
	for x: int in [-1, 1]:
		for y: int in [-1, 1]:
			var point := Vector2(inset if x > 0 else node.size.x - inset, inset if y > 0 else node.size.y - inset)
			node.draw_polyline(PackedVector2Array([point + Vector2(x * length, 0), point, point + Vector2(0, y * length)]), GOLD, 1.5)
			diamond(node, point + Vector2(x, y) * 4, 2.5, GOLD)


static func diamond(node: Control, point: Vector2, extent: float, color: Color) -> void:
	var h := Vector2(extent, 0)
	var v := Vector2(0, extent)
	node.draw_colored_polygon(PackedVector2Array([point - h, point - v, point + h, point + v]), color)
