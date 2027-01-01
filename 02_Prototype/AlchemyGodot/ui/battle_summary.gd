extends CanvasLayer
## Presentation-only confirmation; the battle owns the rewards and transition.

signal return_requested
signal cancel_requested

const INK := Color("#342f21")
const SUBTLE := Color("#6f634b")
const F := preload("res://scripts/hd2d/folio.gd")
const PAGE := preload("res://scripts/hd2d/regions/entry_folio.gd")
const ITEMS := preload("res://data/materials/material_data.gd")
const ART := preload("res://scripts/hd2d/alchemy_art.gd")
const ENEMIES := preload("res://art/ui/combat/icon_skull.png")
const MATERIALS := preload("res://art/ui/combat/icon_skill_bag.png")
const COINS := preload("res://art/ui/combat/icon_coin.png")
const PAPER := Color("#efe1c6")
const RULE := Color("#c9b58f")

static var _marks: Dictionary[Texture2D, Texture2D] = {}

var _heading: Label
var _boss: Label
var _kills_total: Label
var _boss_time: Label
var _materials_total: Label
var _coins_total: Label
var _kills_list: VBoxContainer
var _materials_list: GridContainer
var _reaction: Label
var _notes: ScrollContainer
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
	_coins_total.text = str(maxi(0, int(report.get("coins", 0))))
	_fill_rows(_kills_list, report.get("kills", {}), "未记录击杀")
	_fill_rows(_materials_list, report.get("materials", {}), "没有获得材料")
	var lines: PackedStringArray = report.get("reactions", PackedStringArray())
	_notes.visible = not lines.is_empty()
	_reaction.visible = _notes.visible
	_reaction.text = "\n".join(lines)
	_notes.custom_minimum_size.y = clampi((lines.size()+1)*21,42,84)
	_notes.scroll_vertical = 0
	set_status(String(report.get("status", "")))
	show()
	_cancel.grab_focus()


func set_status(text: String) -> void:
	if _status != null:
		_status.text = text
		_status.visible = not text.is_empty()


func _input(event: InputEvent) -> void:
	if visible and _notes.visible and event is InputEventKey and event.pressed and event.keycode in [KEY_PAGEUP,KEY_PAGEDOWN]:
		_notes.scroll_vertical += 54 if event.keycode==KEY_PAGEDOWN else -54
		get_viewport().set_input_as_handled()
		return
	if visible and event.is_action_pressed(&"ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		cancel_requested.emit()


func _build() -> void:
	var backdrop := ColorRect.new()
	F.veil(backdrop)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := PanelContainer.new()
	card.custom_minimum_size.x = clampf(get_viewport().get_visible_rect().size.x - 84, 720, 936)
	card.add_theme_stylebox_override("panel", _box(PAPER, RULE, 8, 1))
	center.add_child(card)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 0)
	card.add_child(stack)

	_heading = _label("试炼告捷", 32, F.PAPER)
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(_heading)
	_boss = _label("", 17, F.HONEY)
	_boss.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_boss.custom_minimum_size.y = 38
	stack.add_child(_boss)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 15)
	_pad(stack, content, 24, 20, 24, 22)
	var stats := HBoxContainer.new()
	stats.name = "Metrics"
	stats.add_theme_constant_override("separation", 10)
	content.add_child(stats)
	_kills_total = _metric(stats, "总击杀", ENEMIES)
	_boss_time = _metric(stats, "首领战耗时")
	_materials_total = _metric(stats, "材料总数", MATERIALS)
	_coins_total = _metric(stats, "本局金币", COINS)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 14)
	content.add_child(columns)
	_kills_list = _column(columns, "怪物击杀", "击杀数") as VBoxContainer
	_materials_list = _column(columns, "带回材料", "", true) as GridContainer

	_notes=ScrollContainer.new()
	_notes.name="AlchemyNotes"
	_notes.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(_notes)
	_reaction = _label("", 14, INK)
	_reaction.mouse_filter = Control.MOUSE_FILTER_PASS
	_reaction.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_reaction.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_notes.add_child(_reaction)
	content.add_child(_rule())
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 16)
	content.add_child(footer)
	_status = _label("", 14, SUBTLE)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(_status)
	var extent := Vector2(182, 44)
	_cancel = PAGE.action(footer, Rect2(Vector2.ZERO, extent), "取消")
	var depart := PAGE.action(footer, Rect2(Vector2.ZERO, extent), "返回村庄", true)
	_cancel.custom_minimum_size = extent
	depart.custom_minimum_size = extent
	_cancel.pressed.connect(func() -> void: cancel_requested.emit())
	depart.pressed.connect(func() -> void: return_requested.emit())
	_cancel.focus_neighbor_right = _cancel.get_path_to(depart)
	depart.focus_neighbor_left = depart.get_path_to(_cancel)


func _metric(row: HBoxContainer, title: String, icon: Texture2D = null) -> Label:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	var inset := _pad(row, column, 13, 9, 13, 9)
	inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return add_metric(column, title, icon)


# The large HUD originals have no mipmaps. Downsample only the three small
# settlement marks, leaving the source textures and other screens unchanged.
static func metric_texture(source: Texture2D) -> Texture2D:
	if not _marks.has(source):
		var pixels := source.get_image()
		if not pixels or pixels.is_empty():
			return source
		pixels.generate_mipmaps()
		_marks[source] = ImageTexture.create_from_image(pixels)
	return _marks[source]


# Both reports own their layout and data. Keep the raw value label live on re-open.
static func add_metric(column: VBoxContainer, title: String, icon: Texture2D, initial := "0") -> Label:
	var caption := _label(title, 16, Color("#e4d9cb"))
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(caption)
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 6)
	column.add_child(line)
	if icon:
		var mark := ART.icon(metric_texture(icon), 27)
		mark.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		line.add_child(mark)
	var ink := Color("#fff0d2")
	if icon == MATERIALS:
		ink = Color("#92dfcb")
	elif icon == COINS:
		ink = Color("#ffda94")
	var value := _label(initial, 27, ink)
	value.add_theme_font_override("font", F.display_font())
	line.add_child(value)
	return value


func _column(columns: HBoxContainer, title: String, suffix: String, grid := false) -> Container:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_stretch_ratio = 2.0 if grid else 1.0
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
	var rows: Container
	if grid:
		var materials := GridContainer.new()
		materials.columns = 5 if get_viewport().get_visible_rect().size.x >= 1000 else 4
		materials.add_theme_constant_override("v_separation", 8)
		rows = materials
	else:
		rows = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 2)
	scroll.add_child(rows)
	return rows


static func material_item(id: String, count: int) -> Label:
	var item := _label("%s ×%d" % [ITEMS.name_of(id), count], 14, F.PAPER)
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var icon := ART.ingredient(id)
	if icon:
		var inset := StyleBoxEmpty.new()
		inset.content_margin_top = 77
		item.add_theme_stylebox_override("normal", inset)
		item.draw.connect(_item.bind(item, icon))
	return item


static func _item(label: Label, icon: Texture2D) -> void:
	var at := Vector2(label.size.x * 0.5, 42)
	var r := 24
	F.medallion(label, at, 26, F.LINE)
	label.draw_texture_rect(icon, Rect2(at - Vector2.ONE * r, Vector2.ONE * r * 2), false)


func _fill_rows(list: Container, counts: Dictionary, empty_hint: String) -> void:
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
		if list is GridContainer:
			list.add_child(material_item(str(id), count))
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
		list.add_child(_label(empty_hint, 15, F.MUTED))
	var scroll := list.get_parent() as ScrollContainer
	scroll.scroll_vertical = 0


func _duration(seconds: float) -> String:
	var total := floori(maxf(seconds, 0.0))
	@warning_ignore("integer_division")
	return "%02d:%02d" % [total / 60, total % 60]


func _rule() -> ColorRect:
	var line := ColorRect.new()
	line.color = RULE
	line.custom_minimum_size.y = 1
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


static func _label(text: String, font_size: int, color: Color) -> Label:
	var result := Label.new()
	result.text = text
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.add_theme_font_size_override("font_size", font_size)
	result.add_theme_color_override("font_color", color)
	return result


func _pad(parent: Node, content: Control, l: int, t: int, r: int, b: int) -> MarginContainer:
	var room := MarginContainer.new()
	room.add_theme_constant_override("margin_left", l)
	room.add_theme_constant_override("margin_top", t)
	room.add_theme_constant_override("margin_right", r)
	room.add_theme_constant_override("margin_bottom", b)
	parent.add_child(room)
	room.add_child(content)
	return room


func _box(fill: Color, border: Color, radius: int, width: int) -> StyleBoxFlat:
	var result := StyleBoxFlat.new()
	result.bg_color = fill
	result.border_color = border
	result.set_border_width_all(width)
	result.set_corner_radius_all(radius)
	return result
