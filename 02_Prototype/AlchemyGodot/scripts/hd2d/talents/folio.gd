extends RefCounted
## A presentation layer over the existing TalentTreeUI controls. The service
## owns prices, route selection and purchase confirmation in both art sets.
const F := preload("res://scripts/hd2d/folio.gd")
const TRIM := preload("res://scripts/hd2d/alchemy_art.gd")
const DIAL := preload("res://scripts/hd2d/talents/astrolabe.gd")
const SERVICE := preload("res://scripts/talents/talent_service.gd")
const EDGE := Color("#435763")
const LEGEND := [
	["未解锁", DIAL.DORMANT, SERVICE.STATUS_LOCKED, false],
	["金币不足", DIAL.SHORT, SERVICE.STATUS_NO_GOLD, false],
	["可点亮", DIAL.SILVER, SERVICE.STATUS_READY, false],
	["出战已点亮", DIAL.COPPER, SERVICE.STATUS_MAXED, true],
	["工房已点亮", DIAL.JADE, SERVICE.STATUS_MAXED, true],
	["最低投入路线", F.GOLD, &"route", false],
]

var legend := Control.new()
var progress := ProgressBar.new()
var badge := Control.new()
var route := HFlowContainer.new()
var _totals := PackedInt32Array([0, 0, 0, 0, 0])
var _state := {}
var _symbol: Texture2D
var _scroll: ScrollContainer
var _last_id := ""


func install(ui, fit: Button) -> void:
	var overlay := ui.get_node("Overlay") as ColorRect
	var layout := overlay.get_node("Layout") as VBoxContainer
	var header := layout.get_node("Header") as HBoxContainer
	var map := layout.get_node("Body/Map") as Panel
	var details := layout.get_node("Body/Details") as Panel
	var content := details.get_node("Scroll/Content") as VBoxContainer
	_scroll = details.get_node("Scroll")
	var root_theme := layout.get_tree().root.theme
	overlay.theme = root_theme if root_theme != null else F.theme()
	overlay.color = Color("#050f19c8")
	layout.offset_left = 40
	layout.offset_top = 29
	layout.offset_right = -40
	layout.offset_bottom = -34
	layout.draw.connect(_draw_frame.bind(layout))
	layout.add_theme_constant_override("separation", 13)
	header.add_theme_constant_override("separation", 12)
	for item: Control in [ui._gold, ui._back, header.get_node("Title"), map, details]:
		item.get_node("Background").hide()

	var title := header.get_node("Title") as Label
	title.text = "炼 金 天 赋"
	_label(title, 30, F.PAPER, true)
	var left := StyleBoxEmpty.new()
	left.content_margin_left = 62
	title.add_theme_stylebox_override("normal", left)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.draw.connect(_draw_instrument.bind(title))
	ui._gold.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var balance := F.plate(F.DEEP, Color("#544b3c"), 14.0)
	balance.content_margin_left = 41
	balance.content_margin_top = 6
	balance.content_margin_bottom = 6
	ui._gold.add_theme_stylebox_override("normal", balance)
	_label(ui._gold, 18, F.GOLD)
	ui._gold.draw.connect(_draw_coin.bind(ui._gold))
	for style in ["normal", "hover", "pressed"]:
		ui._back.remove_theme_stylebox_override(style)
	_button(fit)
	_button(ui._back)
	_button(ui._purchase)
	_purchase_style(ui._purchase)
	map.add_theme_stylebox_override("panel", F.box(F.DEEP, EDGE))
	details.add_theme_stylebox_override("panel", F.box(F.INK, F.LINE))
	details.draw.connect(TRIM.decorate_panel.bind(details))
	var graph := ui._graph as Control
	graph.offset_left = 2
	graph.offset_right = -2
	graph.offset_top = 2
	graph.offset_bottom = -2
	details.custom_minimum_size.x = 334
	_scroll.offset_left = 24
	_scroll.offset_right = -24
	_scroll.offset_top = 20
	_scroll.offset_bottom = -20
	content.add_theme_constant_override("separation", 10)
	_label(ui._tag, 15, F.GOLD)
	_label(ui._title, 28, F.PAPER, true)
	_label(ui._summary, 17, F.GOLD)
	_label(ui._description, 17, Color("#dce7df"))
	_label(ui._status, 16, F.PAPER)
	_label(ui._requirement, 16, F.MUTED)
	_label(ui._feedback, 16, F.MINT)
	ui._description.add_theme_constant_override("line_spacing", 3)
	TRIM.brass_rule(content.get_node("Divider"))

	# Keep the price button and migration feedback in their original order.
	progress.name = "ConstellationProgress"
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress.show_percentage = false
	progress.custom_minimum_size.y = 5
	progress.add_theme_stylebox_override("background", F.box(Color("#06141f"), EDGE, 2))
	progress.add_theme_stylebox_override("fill", F.box(F.GOLD, F.GOLD, 2, 0))
	content.add_child(progress)
	content.move_child(progress, ui._summary.get_index() + 1)
	legend.name = "StarKey"
	_scroll.resized.connect(_fit_legend)
	_fit_legend()
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legend.draw.connect(_draw_legend)
	content.add_child(legend)
	content.move_child(legend, ui._requirement.get_index())
	route.name = "QuotedStars"
	route.mouse_filter = Control.MOUSE_FILTER_IGNORE
	route.add_theme_constant_override("h_separation", 6)
	route.add_theme_constant_override("v_separation", 1)
	content.add_child(route)
	content.move_child(route, ui._requirement.get_index() + 1)
	badge.name = "SelectedSeal"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui._tag.add_child(badge)
	badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	badge.offset_left = -72
	badge.offset_top = 0
	badge.offset_right = 0
	badge.offset_bottom = 72
	badge.draw.connect(_draw_badge)


func refresh(ui, id: String, state: Dictionary) -> void:
	var root := id == "root"
	legend.visible = root
	route.hide()
	progress.visible = root
	ui._requirement.visible = not root
	_state = state
	_symbol = ui._graph.glyphs.get(id)
	badge.queue_redraw()
	if id != _last_id:
		_scroll.scroll_vertical = 0
		_last_id = id
	if root:
		_totals.fill(0)
		for current: Dictionary in ui._states.values():
			if current.route == "shared":
				continue
			if current.rank > 0:
				_totals[3 if current.route == "combat" else 4] += 1
			elif current.status == SERVICE.STATUS_READY:
				_totals[2] += 1
			elif current.status == SERVICE.STATUS_NO_GOLD:
				_totals[1] += 1
			else:
				_totals[0] += 1
		progress.max_value = ui._states.size() - 1
		progress.value = _totals[3] + _totals[4]
		legend.queue_redraw()
	ui._summary.add_theme_color_override("font_color", F.GOLD if root else DIAL.tone(state).lightened(.2))


func show_route(names: PackedStringArray, steps: Array, states: Dictionary) -> void:
	# Each name and price is a single wrapping unit, including at 960 x 540.
	for child in route.get_children():
		child.free()
	for i in names.size():
		var label := Label.new()
		label.text = names[i] if i == 0 else "→ " + names[i]
		_label(label, 15, DIAL.COPPER if states[steps[i]].route == "combat" else DIAL.JADE)
		route.add_child(label)
	route.show()


static func _label(node: Label, point: int, tint: Color, display := false) -> void:
	node.add_theme_font_size_override("font_size", point)
	node.add_theme_color_override("font_color", tint)
	if display:
		node.add_theme_font_override("font", F.display_font())


static func _button(button: Button) -> void:
	button.custom_minimum_size.y = 42
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 17)


static func _purchase_style(button: Button) -> void:
	button.add_theme_stylebox_override("normal", F.plate(F.GOLD, F.PAPER))
	button.add_theme_stylebox_override("hover", F.plate(F.PAPER, F.GOLD))
	button.add_theme_stylebox_override("pressed", F.plate(F.MINT, F.PAPER))
	button.add_theme_stylebox_override("focus", F.box(Color.TRANSPARENT, F.MINT, 4, 2))
	button.add_theme_stylebox_override("disabled", F.plate(Color("#172c36"), EDGE))
	for key in ["font_color", "font_pressed_color", "font_hover_color", "font_focus_color"]:
		button.add_theme_color_override(key, F.DEEP)
	button.add_theme_color_override("font_disabled_color", F.MUTED)


static func _draw_frame(box: Control) -> void:
	var paper := Rect2(Vector2.ZERO, box.size).grow(19)
	var panel := F.box(Color("#0a1924fa"), Color("#bb925e"), 8)
	panel.shadow_color = Color("#050c13a8")
	panel.shadow_size = 12
	box.draw_style_box(panel, paper)
	box.draw_style_box(F.box(Color.TRANSPARENT, Color("#594c38"), 5), paper.grow(-6))
	for y in [paper.position.y + 6, paper.end.y - 6]:
		var center := Vector2(box.size.x * .5, y)
		box.draw_line(center - Vector2(54, 0), center + Vector2(54, 0), F.LINE)
		TRIM.diamond(box, center, 9, F.DEEP)
		TRIM.diamond(box, center, 6, F.GOLD)
	var line_y: float = box.get_node("Header").size.y + 6.0
	box.draw_line(Vector2(0, line_y), Vector2(box.size.x, line_y), Color("#735838"))


static func _draw_coin(label: Label) -> void:
	var p := Vector2(22, label.size.y * .5)
	label.draw_circle(p, 10, Color("#805335"), true, -1, true)
	label.draw_circle(p - Vector2.ONE, 9, F.GOLD, true, -1, true)
	label.draw_circle(p - Vector2.ONE, 6.5, Color("#996334"), true, -1, true)
	TRIM.diamond(label, p - Vector2.ONE, 4.3, F.GOLD)


static func _draw_instrument(label: Label) -> void:
	var p := Vector2(27, label.size.y * .5)
	label.draw_arc(p, 21, 0, TAU, 56, F.LINE, 1.2, true)
	for i in 3:
		var dir := Vector2.UP.rotated(i * PI/3.0)
		var ring := PackedVector2Array()
		for j in 53:
			var a := j * TAU / 52.0
			ring.append(p + dir * cos(a) * 23 + dir.orthogonal() * sin(a) * 9)
		label.draw_polyline(ring, F.GOLD, 1.2, true)
	TRIM.diamond(label, p, 8.0, F.DEEP)
	TRIM.diamond(label, p, 5.5, F.MINT)


func _draw_badge() -> void:
	if _state.is_empty():
		return
	var p := badge.size * .5
	if _symbol:
		DIAL.seal(badge, p, 27, _symbol, _state)
	else:
		DIAL.star(badge, p, 21, DIAL.tone(_state), _state.rank > 0, _state.status)


func _fit_legend() -> void:
	legend.custom_minimum_size.y = 102 if _scroll.size.y < 470 else 186


func _draw_legend() -> void:
	var panel := F.box(Color("#0b1b26"), Color("#334852"))
	legend.draw_style_box(panel, Rect2(Vector2.ZERO, legend.size))
	var compact := legend.custom_minimum_size.y < 150
	var font := legend.get_theme_default_font()
	for i in LEGEND.size():
		var item: Array = LEGEND[i]
		var point := Vector2(23.0, 23.0 + i * 28)
		if compact:
			point = Vector2(18 + (i % 2) * legend.size.x * .5, 23 + floori(i * .5) * 28)
		if item[2] == &"route":
			legend.draw_line(point - Vector2(10, 0), point + Vector2(10, 0), F.GOLD, 2.4)
			TRIM.diamond(legend, point, 3.1, F.PAPER)
		else:
			DIAL.star(legend, point, 8.4, item[1], item[3], item[2])
			if not compact:
				legend.draw_string(font, Vector2(legend.size.x - 58, point.y + 6), str(_totals[i]),
					HORIZONTAL_ALIGNMENT_RIGHT, 40, 16, F.MUTED)
		legend.draw_string(font, point + Vector2(17 if compact else 22, 6), item[0],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 15 if compact else 16, item[1])
