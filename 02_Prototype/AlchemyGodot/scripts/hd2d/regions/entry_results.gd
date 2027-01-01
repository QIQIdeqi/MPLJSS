extends RefCounted
## Keep both of field.gd's original settlement paths. Never consume input or recreate
## the action buttons. The same victory report can be opened many times at its gate.
const F := preload("res://scripts/hd2d/folio.gd")
const ATLAS := preload("res://scripts/hd2d/regions/entry_folio.gd")
const MATERIALS := preload("res://data/materials/material_data.gd")
const INPUT_LINE := preload("res://scripts/hd2d/input_line.gd")
const REPORT := preload("res://ui/battle_summary.gd")


static func close_run(summary: VBoxContainer, level: StringName, field: Node, reclaimed := "", action := "{key:interact} 返回村庄") -> void:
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
	_ledger(summary.get_node("ReportScroll"), field.run_manager.ledger, reclaimed)
	var title := summary.get_node("Title") as Label
	title.add_theme_font_override("font", F.display_font())
	title.add_theme_color_override("font_color", F.PAPER)
	title.add_theme_font_size_override("font_size", 32)
	title.draw.connect(_flourish.bind(title))
	var status := summary.get_node("Status") as Label
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_color_override("font_color", F.HONEY)
	status.add_theme_font_size_override("font_size", 16)
	var back := summary.get_node("Return") as INPUT_LINE
	back.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	back.add_theme_color_override("font_color", F.DEEP)
	back.add_theme_font_size_override("font_size", 18)
	back.add_theme_stylebox_override("normal", F.gold_plate())
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.custom_minimum_size = Vector2(530 if level == &"greyford_wilds" else 276, 48)
	back.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	back.set_copy(action)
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
	summary.move_child(row, summary.get_node("ReportScroll").get_index())
	var seconds := maxi(0, floori(field.run_time))
	var values := ["%02d:%02d" % [seconds / 60, seconds % 60], str(field.kills), str(field.run_manager.ledger.total()), str(field.coins)]
	var names := ["探索时间", "击败敌人", "拾取材料", "本局金币"]
	var icons := [null, REPORT.ENEMIES, REPORT.MATERIALS, REPORT.COINS]
	if field.boss_fight_seconds > 0:
		values.append("%.0f 秒" % field.boss_fight_seconds)
		names.append("首领战")
		icons.append(null)
	for index in values.size():
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 5)
		row.add_child(column)
		REPORT.add_metric(column, names[index], icons[index], values[index])
		if index > 0:
			column.draw.connect(_divider.bind(column))


static func _divider(column: Control) -> void:
	F.rule(column, Vector2(0, 6), Vector2(0, column.size.y - 6))
	F.diamond(column, Vector2(0, column.size.y * 0.5), 3, F.BRASS)


static func _ledger(scroll: ScrollContainer, ledger: RunMaterialLedger, reclaimed: String) -> void:
	var items := MATERIALS.inventory_ids().filter(func(id): return ledger.count(id) > 0)
	if items.is_empty() and reclaimed.is_empty():
		scroll.hide()
		return
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	if not reclaimed.is_empty():
		content.add_child(_line(reclaimed, F.HONEY))
		scroll.custom_minimum_size.y = 32
	if items.is_empty():
		return
	var heading := _line("带回材料", F.PAPER)
	heading.add_theme_font_size_override("font_size", 17)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	content.add_child(heading)
	var grid := GridContainer.new()
	var max_columns := 8 if scroll.get_viewport_rect().size.x >= 1030 else 6
	grid.columns = mini(items.size(), max_columns)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 8)
	content.add_child(grid)
	for id in items:
		var label := REPORT.material_item(id, ledger.count(id))
		label.custom_minimum_size.x = 100
		grid.add_child(label)
	scroll.custom_minimum_size.y = minf(260, scroll.custom_minimum_size.y + 34 + ceili(float(items.size()) / grid.columns) * 107)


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
	var available := 216 if report._notes.visible else 318
	var height := clampi(maxi(lines * 108, report._kills_list.get_child_count() * 29), 108, available)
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
		if item is Label and not list is GridContainer:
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
