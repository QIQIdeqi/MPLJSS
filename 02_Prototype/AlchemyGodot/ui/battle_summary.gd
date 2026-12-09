extends CanvasLayer
## Presentation-only confirmation; the battle owns the rewards and transition.

signal return_requested
signal cancel_requested

const INK := Color("#342f21")
const SUBTLE := Color("#6f634b")
const OLIVE := Color("#393c32")
const GOLD := Color("#d4af74")
const PAPER := Color("#efe1c6")
const LIGHT_PAPER := Color("#f7ecd6")
const RULE := Color("#c9b58f")

var _boss: Label
var _kills_total: Label
var _boss_time: Label
var _materials_total: Label
var _kills_list: VBoxContainer
var _materials_list: VBoxContainer
var _reaction: Label
var _status: Label
var _cancel: Button

func _ready() -> void:
	layer = 94
	_build()
	hide()


func present(report: Dictionary) -> void:
	_boss.text = String(report.get("boss_name", "Boss"))
	_kills_total.text = str(maxi(0, int(report.get("total_kills", 0))))
	_boss_time.text = _duration(float(report.get("boss_seconds", 0.0)))
	_materials_total.text = str(maxi(0, int(report.get("total_materials", 0))))
	_fill_rows(_kills_list, report.get("kills", {}), "未记录击杀")
	_fill_rows(_materials_list, report.get("materials", {}), "没有获得材料")
	var lines: PackedStringArray = report.get("reactions", PackedStringArray())
	_reaction.visible = not lines.is_empty()
	_reaction.text = "\n".join(lines.slice(0, 2))
	_reaction.tooltip_text = "\n".join(lines)
	set_status(String(report.get("status", "")))
	show()
	_cancel.grab_focus()


func set_status(text: String) -> void:
	if _status != null:
		_status.text = text


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		cancel_requested.emit()


func _build() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.055, 0.048, 0.031, 0.64)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := PanelContainer.new()
	card.custom_minimum_size.x = 790
	card.add_theme_stylebox_override("panel", _box(PAPER, RULE, 8, 1))
	center.add_child(card)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 0)
	card.add_child(stack)

	var dark := PanelContainer.new()
	var header_style := _box(OLIVE, OLIVE, 0, 0)
	header_style.corner_radius_top_left = 7
	header_style.corner_radius_top_right = 7
	dark.add_theme_stylebox_override("panel", header_style)
	stack.add_child(dark)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	_pad(dark, head, 24, 18, 24, 18)
	var emblem := PanelContainer.new()
	emblem.custom_minimum_size = Vector2(48, 48)
	emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	emblem.add_theme_stylebox_override("panel", _box(Color("#484639"), GOLD, 5, 1))
	head.add_child(emblem)
	var star := _label("✦", 25, GOLD)
	star.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	star.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	emblem.add_child(star)
	var heading := VBoxContainer.new()
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_constant_override("separation", 4)
	head.add_child(heading)
	heading.add_child(_label("试炼告捷", 29, Color("#fff0ce")))
	_boss = _label("", 16, Color("#e4cba0"))
	heading.add_child(_boss)
	var confirm_label := _label("返回村庄确认", 16, Color("#dec8a2"))
	confirm_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(confirm_label)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 15)
	_pad(stack, content, 24, 20, 24, 22)
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 10)
	content.add_child(stats)
	_kills_total = _metric(stats, "总击杀")
	_boss_time = _metric(stats, "Boss 战耗时")
	_materials_total = _metric(stats, "材料总数")

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 14)
	content.add_child(columns)
	_kills_list = _column(columns, "怪物击杀", "击杀数")
	_materials_list = _column(columns, "材料收获", "数量")

	_reaction = _label("", 14, INK)
	_reaction.mouse_filter = Control.MOUSE_FILTER_PASS
	content.add_child(_reaction)
	content.add_child(_rule())
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	content.add_child(footer)
	_status = _label("", 14, SUBTLE)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(_status)
	_cancel = _button("取消", false)
	footer.add_child(_cancel)
	var depart := _button("返回村庄", true)
	footer.add_child(depart)
	_cancel.pressed.connect(func() -> void: cancel_requested.emit())
	depart.pressed.connect(func() -> void: return_requested.emit())
	_cancel.focus_neighbor_right = _cancel.get_path_to(depart)
	depart.focus_neighbor_left = depart.get_path_to(_cancel)


func _metric(row: HBoxContainer, title: String) -> Label:
	var tile := PanelContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.add_theme_stylebox_override("panel", _box(LIGHT_PAPER, RULE, 4, 1))
	row.add_child(tile)
	var items := VBoxContainer.new()
	items.add_theme_constant_override("separation", 3)
	_pad(tile, items, 13, 9, 13, 9)
	items.add_child(_label(title, 15, SUBTLE))
	var value := _label("0", 27, INK)
	items.add_child(value)
	return value


func _column(columns: HBoxContainer, title: String, suffix: String) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_stretch_ratio = 1.0
	column.add_theme_constant_override("separation", 7)
	columns.add_child(column)
	var heading := HBoxContainer.new()
	column.add_child(heading)
	var text := _label(title, 18, INK)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(text)
	heading.add_child(_label(suffix, 14, SUBTLE))
	column.add_child(_rule())
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 186)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 2)
	scroll.add_child(rows)
	return rows


func _fill_rows(list: VBoxContainer, counts: Dictionary, empty_hint: String) -> void:
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()
	var labels := counts.keys()
	labels.sort_custom(func(a: Variant, b: Variant) -> bool:
		var left := int(counts[a])
		var right := int(counts[b])
		return left > right if left != right else String(a) < String(b))
	for id: Variant in labels:
		var count := int(counts[id])
		if count <= 0:
			continue
		var row := PanelContainer.new()
		var color := Color("#f5e9d1") if list.get_child_count() % 2 == 0 else PAPER
		row.add_theme_stylebox_override("panel", _box(color, color, 2, 0))
		list.add_child(row)
		var pair := HBoxContainer.new()
		_pad(row, pair, 8, 3, 8, 3)
		var label := _label(String(id), 15, INK)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		pair.add_child(label)
		pair.add_child(_label(str(count), 15, INK))
	if list.get_child_count() == 0:
		list.add_child(_label(empty_hint, 15, SUBTLE))
	var scroll := list.get_parent() as ScrollContainer
	scroll.scroll_vertical = 0


func _duration(seconds: float) -> String:
	var total := floori(maxf(seconds, 0.0))
	@warning_ignore("integer_division")
	return "%02d:%02d" % [total / 60, total % 60]


func _button(title: String, primary: bool) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size = Vector2(134 if primary else 95, 37)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 16)
	var fill := OLIVE if primary else LIGHT_PAPER
	var text := Color("#fff0ce") if primary else INK
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, text)
	button.add_theme_stylebox_override("normal", _box(fill, RULE, 4, 1))
	button.add_theme_stylebox_override("hover", _box(fill.lightened(0.10), GOLD, 4, 1))
	button.add_theme_stylebox_override("pressed", _box(fill.darkened(0.08), GOLD, 4, 1))
	var focus := _box(Color.TRANSPARENT, GOLD, 4, 2)
	button.add_theme_stylebox_override("focus", focus)
	return button


func _rule() -> ColorRect:
	var line := ColorRect.new()
	line.color = RULE
	line.custom_minimum_size.y = 1
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


func _label(text: String, font_size: int, color: Color) -> Label:
	var result := Label.new()
	result.text = text
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.add_theme_font_size_override("font_size", font_size)
	result.add_theme_color_override("font_color", color)
	return result


func _pad(parent: Node, content: Control, l: int, t: int, r: int, b: int) -> void:
	var room := MarginContainer.new()
	room.add_theme_constant_override("margin_left", l)
	room.add_theme_constant_override("margin_top", t)
	room.add_theme_constant_override("margin_right", r)
	room.add_theme_constant_override("margin_bottom", b)
	parent.add_child(room)
	room.add_child(content)


func _box(fill: Color, border: Color, radius: int, width: int) -> StyleBoxFlat:
	var result := StyleBoxFlat.new()
	result.bg_color = fill
	result.border_color = border
	result.set_border_width_all(width)
	result.set_corner_radius_all(radius)
	return result
