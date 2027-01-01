extends RefCounted
## Keep both of field.gd's original settlement paths. Never consume input or recreate
## the action buttons. The same victory report can be opened many times at its gate.
const F := preload("res://scripts/hd2d/folio.gd")
const ATLAS := preload("res://scripts/hd2d/regions/entry_folio.gd")
const ART := preload("res://scripts/hd2d/alchemy_art.gd")
const MATERIALS := preload("res://data/materials/material_data.gd")
const REPORT := preload("res://ui/battle_summary.gd")


static func close_run(summary: VBoxContainer, level: StringName, kinds: int, field: Node) -> void:
	if summary.has_meta("hd_results"):
		return
	summary.set_meta("hd_results", true)
	var card := summary.get_parent() as PanelContainer
	var backdrop := card.get_parent() as CenterContainer
	backdrop.material = F.VEIL
	backdrop.draw.connect(_shade.bind(backdrop))
	card.custom_minimum_size.x = clampf(backdrop.get_viewport_rect().size.x - 96, 690, 976)
	summary.add_theme_constant_override("separation", 15)
	var frame := _frame()
	frame.set_content_margin_all(18)
	card.add_theme_stylebox_override("panel", frame)
	var view := _banner(level, Vector2(0, 40))
	if view:
		summary.add_child(view)
		summary.move_child(view, 1)
		view.self_modulate = Color(1, 0.95, 0.86, 0.11)
		var region = field.level_catalog.find_level(level) if field.level_catalog else null
		if region:
			var caption := _line(region.display_name, F.HONEY)
			view.add_child(caption)
			caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_metrics(summary, field)
	_ledger(summary, kinds)
	var title := summary.get_node("Title") as Label
	title.add_theme_font_override("font", F.display_font())
	title.add_theme_color_override("font_color", F.PAPER)
	title.add_theme_font_size_override("font_size", 32)
	title.draw.connect(_flourish.bind(title))
	var status := summary.get_node("Status") as Label
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_color_override("font_color", F.HONEY)
	status.add_theme_font_size_override("font_size", 16)
	var back := summary.get_node("Return") as Label
	back.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	back.add_theme_color_override("font_color", F.DEEP)
	back.add_theme_font_size_override("font_size", 18)
	back.add_theme_stylebox_override("normal", F.gold_plate())
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.custom_minimum_size = Vector2(530 if level == &"greyford_wilds" else 276, 48)
	back.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	back.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	back.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	back.mouse_entered.connect(func(): back.add_theme_stylebox_override("normal", F.gold_plate(true)))
	back.mouse_exited.connect(func(): back.add_theme_stylebox_override("normal", F.gold_plate()))
	back.gui_input.connect(_return_input.bind(back, field))


static func _return_input(event: InputEvent, back: Label, field: Node) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		back.accept_event()
		if field.ended and not field.story_leave_busy:
			field.call_deferred("leave_run", false)


static func _flourish(label: Label) -> void:
	var center := label.size * 0.5
	var gap := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x * 0.5 + 18.0
	if gap + 56.0 < center.x:
		for side in [-1, 1]:
			var p := center + Vector2(side * gap, 0)
			F.rule(label, p, p + Vector2(side * 56, 0))


static func _metrics(summary: VBoxContainer, field: Node) -> void:
	var row := HBoxContainer.new()
	row.name = "Metrics"
	summary.add_child(row)
	summary.move_child(row, summary.get_node("Materials").get_index())
	var seconds := maxi(0, floori(field.run_time))
	var values := ["%02d:%02d" % [seconds / 60, seconds % 60], str(field.kills), str(field.run_manager.ledger.total()), str(field.coins)]
	var names := ["探索时间", "击败敌人", "拾取材料", "本局金币"]
	for index in values.size():
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 5)
		row.add_child(column)
		column.add_child(_line(names[index], F.MUTED))
		var value := _line(values[index], F.GOLD)
		value.add_theme_font_size_override("font_size", 28)
		column.add_child(value)
		if index > 0:
			column.draw.connect(_divider.bind(column))


static func _divider(column: Control) -> void:
	F.rule(column, Vector2(0, 6), Vector2(0, column.size.y - 6))
	F.diamond(column, Vector2(0, column.size.y * 0.5), 3, F.BRASS)


static func _icon(text: String) -> Texture2D:
	for id in MATERIALS.inventory_ids():
		if MATERIALS.name_of(id) == text.get_slice(" ×", 0):
			return ART.ingredient(id)
	return null


static func _style_material(label: Label) -> void:
	label.add_theme_font_size_override("font_size", 14)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var icon := _icon(label.text)
	if icon:
		var inset := StyleBoxEmpty.new()
		inset.content_margin_top = 77
		label.add_theme_stylebox_override("normal", inset)
		label.draw.connect(_item.bind(label, icon))


static func _item(label: Label, icon: Texture2D) -> void:
	var at := Vector2(label.size.x * 0.5, 42)
	var r := 24
	F.medallion(label, at, 26, F.LINE)
	label.draw_texture_rect(icon, Rect2(at - Vector2.ONE * r, Vector2.ONE * r * 2), false)


static func _ledger(summary: VBoxContainer, kinds: int) -> void:
	# Keep the field's combined text at its public path. Split only for layout,
	# preserving all localized lines and live counts in their original order.
	var source := summary.get_node("Materials") as Label
	var lines := source.text.split("\n")
	source.hide()
	var scroll := ScrollContainer.new()
	scroll.name = "ReportScroll"
	scroll.tooltip_text = source.tooltip_text
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	summary.add_child(scroll)
	summary.move_child(scroll, source.get_index())
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	# A delivery or reclaimed bottle can precede the material total. Never
	# count these narrative rows as inventory, or the last item leaves the grid.
	var prefix:=0
	while prefix+1<lines.size() and not lines[prefix].begins_with("素材 +"):
		prefix+=1
	if not lines[prefix].begins_with("素材 +"): prefix=0
	for j in prefix:
		content.add_child(_line(lines[j],F.HONEY))
	var total := _line("带回材料" if kinds > 0 else lines[prefix], F.PAPER)
	total.add_theme_font_size_override("font_size", 17)
	total.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if kinds > 0 else HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(total)
	var grid := GridContainer.new()
	var max_columns := 8 if summary.get_viewport_rect().size.x >= 1030 else 6
	grid.columns = clampi(kinds, 1, max_columns)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 8)
	content.add_child(grid)
	for i in range(prefix+1, lines.size()):
		if i <= prefix+kinds:
			var label := _line(lines[i], F.PAPER)
			label.custom_minimum_size.x = 100
			_style_material(label)
			grid.add_child(label)
		else:
			var line := _line(lines[i], F.MUTED)
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			content.add_child(line)
	scroll.custom_minimum_size.y = minf(260, 34 + ceili(float(kinds) / grid.columns) * 107 + (lines.size() - 1 - kinds) * 32)


static func _line(text: String, ink: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", ink)
	label.add_theme_font_size_override("font_size", 16)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


static func victory(report: REPORT, level: StringName) -> void:
	# present() repopulates only the ledger lists on each visit.
	var grid := report._materials_list
	var lines := ceili(float(grid.get_child_count()) / grid.columns)
	var height := clampi(maxi(lines * 108, report._kills_list.get_child_count() * 29), 108, 216)
	for list: Container in [report._kills_list, grid]:
		list.get_parent().custom_minimum_size.y = height
		_rows(list)
	if report.has_meta("hd_results"):
		return
	report.set_meta("hd_results", true)
	var backdrop := report.get_child(0) as ColorRect
	var card := backdrop.get_child(0).get_child(0) as PanelContainer
	card.add_theme_stylebox_override("panel", _frame())
	report._heading.add_theme_font_override("font", F.display_font())
	report._heading.draw.connect(_flourish.bind(report._heading))
	var view := _banner(level, Vector2.ZERO)
	if view:
		report._boss.add_child(view)
		view.show_behind_parent = true
		view.self_modulate = Color(1, 0.95, 0.86, 0.11)
		view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for metric: Label in [report._kills_total, report._boss_time, report._materials_total, report._coins_total]:
		metric.add_theme_color_override("font_color", F.GOLD)
		var column := metric.get_parent()
		column.get_child(0).add_theme_color_override("font_color", F.MUTED)
		column.get_parent().get_parent().add_theme_stylebox_override("panel", F.box(Color.TRANSPARENT, F.EDGE, 0, 0))
	for list: Container in [report._kills_list, report._materials_list]:
		var titles := list.get_parent().get_parent().get_child(0)
		titles.get_child(0).add_theme_color_override("font_color", F.PAPER)
		titles.get_child(1).add_theme_color_override("font_color", F.MUTED)
	for line: ColorRect in card.find_children("*", "ColorRect", true, false):
		line.color = F.LINE
	report._reaction.add_theme_color_override("font_color", F.PAPER)
	report._reaction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	report._status.add_theme_color_override("font_color", F.HONEY)
	report._status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


static func _rows(list: Container) -> void:
	for item in list.get_children():
		if item is Label and list is GridContainer and item.text.contains(" ×"):
			_style_material(item)
		elif item is Label:
			item.add_theme_color_override("font_color", F.MUTED)
		elif item is PanelContainer:
			var fill := F.INK if item.get_index() % 2 == 0 else F.DEEP
			item.add_theme_stylebox_override("panel", F.box(fill, fill, 2, 0))
			var row := item.get_child(0).get_child(0)
			var label := row.get_child(0) as Label
			label.add_theme_color_override("font_color", F.PAPER)
			row.get_child(1).add_theme_color_override("font_color", F.HONEY)


static func _banner(level: StringName, dimensions: Vector2) -> TextureRect:
	var texture := ATLAS.picture(level)
	if not texture:
		return null
	var image := TextureRect.new()
	image.name = "RegionView"
	image.texture = texture
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.custom_minimum_size = dimensions
	image.draw.connect(F.draw_border.bind(image))
	return image


static func _frame() -> StyleBoxFlat:
	return F.box(Color("#15121b60"), Color.TRANSPARENT, 0, 0)


static func _shade(rect: Control) -> void:
	rect.draw_rect(Rect2(Vector2.ZERO, rect.size), Color(1, 1, 1, 0.87))
