extends RefCounted
## Small common palette for the atlas, forge, title and system controls.
const INPUT := preload("res://scripts/hd2d/input_hint.gd")
const VEIL := preload("res://ui/workshop_veil.tres")
const IMPRINT := preload("res://ui/workshop_imprint.tres")
const INK := Color("#241e2a")
const DEEP := Color("#15121b")
const LINE := Color("#856b50")
const GOLD := Color("#ffda91")
const PAPER := Color("#fff7e3")
const MINT := Color("#83efdc")
const HONEY := Color("#ffdf9d")
const MUTED := Color("#c6b9b3")
const EDGE := Color("#514455")
const COPPER := Color("#423441")
const BRASS := Color("#b89460")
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


# The same tooltip skin and text layout for native menu tips and non-interactive HUD tips.
static func tooltip(for_text: String, compact_width := 0.0) -> PanelContainer:
	if for_text.strip_edges().is_empty():
		return null
	var panel := PanelContainer.new()
	var style := box(Color("17141dfb"), BRASS, 6)
	style.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel",style)
	var label := preload("res://scripts/hd2d/input_line.gd").new()
	label.add_theme_color_override("font_color",PAPER)
	label.add_theme_font_size_override("font_size",16)
	if "{" in for_text:
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_constant_override("line_spacing", 8)
		label.custom_minimum_size.y = 34
	label.set_copy(for_text)
	if compact_width > 0.0 or "\n" in for_text:
		label.custom_minimum_size.x = compact_width if compact_width > 0.0 else 335
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(label)
	return panel


static func display_font() -> SystemFont:
	if not _display_font:
		_display_font = SystemFont.new()
		_display_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC"])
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
	t.set_color("font_disabled_color", "PopupMenu", Color("#9e9091"))
	t.set_constant("v_separation", "PopupMenu", 10)
	t.set_constant("h_separation", "PopupMenu", 9)
	t.set_color("font_color", "Label", PAPER)
	t.set_color("default_color", "RichTextLabel", PAPER)
	var focus := box(Color.TRANSPARENT, GOLD, 4, 2)
	var normal := plate(INK, LINE)
	var hover := plate(COPPER, GOLD)
	var pressed := plate(Color("#654a31"), GOLD)
	var disabled := plate(Color("#1e1a21"), Color("#423643"))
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
		t.set_color("font_disabled_color", kind, Color("#9e9091"))
	t.set_stylebox("normal", "LineEdit", plate(DEEP, LINE))
	t.set_stylebox("focus", "LineEdit", focus)
	t.set_color("font_color", "LineEdit", PAPER)
	t.set_color("caret_color", "LineEdit", GOLD)
	t.set_color("selection_color", "LineEdit", Color("#654a31"))
	t.set_stylebox("tab_unselected", "TabContainer", normal)
	t.set_stylebox("tab_selected", "TabContainer", pressed)
	t.set_stylebox("tab_hovered", "TabContainer", hover)
	t.set_stylebox("panel", "TabContainer", box(DEEP, LINE))
	t.set_color("font_selected_color", "TabContainer", GOLD)
	t.set_color("font_unselected_color", "TabContainer", MUTED)
	t.set_color("font_hovered_color", "TabContainer", HONEY)
	for kind: String in ["HScrollBar", "VScrollBar"]:
		var track := box(Color("#100e15"), Color.TRANSPARENT, 3, 0)
		track.set_content_margin_all(4)
		var grip := box(Color("#a98b60"), Color.TRANSPARENT, 3, 0)
		grip.set_content_margin_all(4)
		t.set_stylebox("scroll", kind, track)
		t.set_stylebox("grabber", kind, grip)
		t.set_stylebox("grabber_highlight", kind, box(GOLD, Color.TRANSPARENT, 3, 0))
		t.set_stylebox("grabber_pressed", kind, box(HONEY, Color.TRANSPARENT, 3, 0))
	var tooltip := plate(Color("#18151ffa"), LINE, 12.0)
	tooltip.content_margin_top = 8
	tooltip.content_margin_bottom = 8
	t.set_stylebox("panel", "TooltipPanel", tooltip)
	t.set_color("font_color", "TooltipLabel", PAPER)
	t.set_font_size("font_size", "TooltipLabel", 16)
	return t


## Keep native focus, modal lifetime and callbacks when displaying the shared backdrop.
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
	action(dialog.get_cancel_button())
	action(dialog.get_ok_button(), true)


static func _sync_shade(dialog: ConfirmationDialog, shade: ColorRect) -> void:
	if is_instance_valid(shade):
		shade.visible = dialog.visible


static func action(button: Button, primary := false, size := 16) -> void:
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", size)
	button.add_theme_stylebox_override("normal", gold_plate() if primary else plate(INK, LINE))
	button.add_theme_stylebox_override("hover", gold_plate(true) if primary else plate(COPPER, GOLD))
	var pressed := plate(BRASS if primary else DEEP, HONEY)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover_pressed", pressed)
	button.add_theme_stylebox_override("disabled", plate(INK, EDGE))
	button.add_theme_stylebox_override("focus", box(Color.TRANSPARENT, HONEY if primary else GOLD, 4, 2))
	for state in ["font_color", "font_pressed_color", "font_focus_color", "font_hover_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, Color("#271907") if primary else (PAPER if state == "font_color" else GOLD))
	button.add_theme_color_override("font_disabled_color", MUTED)


static func draw_frame(node: Control) -> void:
	var area := Rect2(Vector2.ZERO, node.size)
	var rim := box(Color("#1b161ff7"), BRASS, 8)
	rim.shadow_color = Color("#07050aa0")
	rim.shadow_size = 14
	node.draw_style_box(rim, area)
	for y: float in [0.0, node.size.y]:
		var center := Vector2(node.size.x / 2, y)
		node.draw_line(center - Vector2(54, 0), center + Vector2(54, 0), BRASS)
		diamond(node, center, 8, DEEP)
		diamond(node, center, 4, GOLD)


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


static func gold_plate(hot := false) -> StyleBoxFlat:
	var tile := plate(Color("#ffda83") if hot else Color("#efb443"), Color("#ffde94"))
	tile.border_width_bottom = 3
	tile.shadow_size = 9 if hot else 5
	tile.shadow_color = Color("#ffb03845") if hot else Color("#ffa5282b")
	return tile


## Entries are "key|action". Draw only on the host's normal redraw (not per frame).
static func keys(node: Control, items: Array, bottom_right := Vector2.ZERO, field := false) -> void:
	if items.is_empty():
		return
	var anchor: Vector2 = bottom_right if bottom_right != Vector2.ZERO else node.size
	var font := node.get_theme_default_font()
	var fs := 15
	var rows := []
	var length := 0.0
	for raw in items:
		var parts := str(raw).split("|", true, 1)
		if parts.size() < 2 or parts[0].is_empty():
			continue
		var key_w := INPUT.width(font,parts[0],fs - 1)
		var text_w := ceilf(font.get_string_size(parts[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		length += key_w + text_w + 26
		rows.append([parts[0], parts[1], key_w, text_w])
	if rows.is_empty():
		return
	var x := anchor.x - length - 20.0
	var y := anchor.y - 28.0
	if field:
		# At compact widths lift the group above the skill rack.
		if x < anchor.x * 0.5 + 264:
			y -= 90
		var rect := Rect2(x-20,y-21,length+37,42)
		var backing := box(Color("#15121bde"), Color(LINE,0.75), 7)
		backing.shadow_color = Color("#150b0866")
		backing.shadow_size = 3
		backing.shadow_offset = Vector2(0,2)
		node.draw_style_box(backing,rect)
		node.draw_line(rect.position+Vector2(8,1),Vector2(rect.end.x-8,rect.position.y+1),Color(HONEY,0.26))
	else:
		node.draw_rect(Rect2(x-16,y-19,length+36,38),Color("#18141df2"))
		for i in 16:
			node.draw_rect(Rect2(x-80+i*4,y-19,4,38),Color(0.094,0.078,0.114,0.95*i/16.0))
		for offset in [-19,19]:
			node.draw_line(Vector2(x-16,y+offset),Vector2(anchor.x,y+offset),Color("#bb925875"))
	for row in rows:
		INPUT.draw(node,Vector2(x,y),row[0],fs-1)
		x += row[2]+8
		node.draw_string(font,Vector2(x,y+5),row[1],HORIZONTAL_ALIGNMENT_LEFT,-1,fs,PAPER)
		x += row[3]+18


static func rule(node: Control, a: Vector2, b: Vector2) -> void:
	node.draw_line(a,b,Color("#c39f6855"),1,true)
	diamond(node,a,2.3,BRASS)
	diamond(node,b,2.3,BRASS)


static func medallion(node: Control, at: Vector2, radius: float, tint := GOLD, active := false) -> void:
	node.draw_circle(at,radius,Color("#18141eb8"))
	node.draw_arc(at,radius,0,TAU,80,tint,1.4 if active else 1.0,true)
	node.draw_arc(at,radius+6,0,TAU,80,Color(tint,0.42),1.0,true)
	for i in 8:
		var a := i*PI/4
		node.draw_arc(at,radius+3,a-0.26,a+0.26,16,Color(tint,0.6),1.0,true)
		var p := at+Vector2.from_angle(a)*(radius+6)
		diamond(node,p,4.5 if i%2==0 else 2.5,tint)
		diamond(node,p,2.2 if i%2==0 else 1.0,DEEP)
