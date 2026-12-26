extends RefCounted
## Keep both of field.gd's original settlement paths. Never consume input or recreate
## the action buttons. The same victory report can be opened many times at its gate.
const F := preload("res://scripts/hd2d/folio.gd")
const ATLAS := preload("res://scripts/hd2d/regions/entry_folio.gd")
const REPORT := preload("res://ui/battle_summary.gd")


static func close_run(summary: VBoxContainer, level: StringName, kinds: int) -> void:
	if summary.has_meta("hd_results"):
		return
	summary.set_meta("hd_results", true)
	var card := summary.get_parent() as PanelContainer
	var backdrop := card.get_parent() as CenterContainer
	backdrop.material = F.VEIL
	backdrop.draw.connect(_shade.bind(backdrop))
	card.custom_minimum_size.x = 516
	var frame := _frame()
	frame.set_content_margin_all(18)
	card.add_theme_stylebox_override("panel", frame)
	var view := _banner(level, Vector2(0, 122))
	if view:
		summary.add_child(view)
		summary.move_child(view, 0)
	_ledger(summary, kinds)
	var title := summary.get_node("Title") as Label
	title.add_theme_font_override("font", F.display_font())
	title.add_theme_color_override("font_color", F.PAPER)
	title.add_theme_font_size_override("font_size", 29)
	var status := summary.get_node("Status") as Label
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_color_override("font_color", F.HONEY)
	status.add_theme_font_size_override("font_size", 16)
	var back := summary.get_node("Return") as Label
	back.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	back.add_theme_color_override("font_color", F.GOLD)
	back.add_theme_font_size_override("font_size", 17)
	back.add_theme_stylebox_override("normal", F.plate(F.INK, F.LINE))
	back.custom_minimum_size.y = 42
	back.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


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
	var total := _line(lines[prefix], F.GOLD)
	total.add_theme_font_size_override("font_size", 18)
	content.add_child(total)
	var grid := GridContainer.new()
	grid.columns = 2 if kinds > 1 else 1
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 3)
	content.add_child(grid)
	for i in range(prefix+1, lines.size()):
		if i <= prefix+kinds:
			var label := _line(lines[i], F.PAPER)
			label.add_theme_stylebox_override("normal", F.box(F.INK, F.EDGE, 2))
			label.custom_minimum_size.y = 28
			grid.add_child(label)
		else:
			var line := _line(lines[i], F.MUTED)
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			content.add_child(line)
	scroll.custom_minimum_size.y = minf(300, 34 + ceili(kinds * 0.5) * 31 + (lines.size() - 1 - kinds) * 32)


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
	var rows := maxi(report._kills_list.get_child_count(), report._materials_list.get_child_count())
	for list: VBoxContainer in [report._kills_list, report._materials_list]:
		list.get_parent().custom_minimum_size.y = clampi(rows * 29, 76, 186)
		_rows(list)
	if report.has_meta("hd_results"):
		return
	report.set_meta("hd_results", true)
	var backdrop := report.get_child(0) as ColorRect
	var card := backdrop.get_child(0).get_child(0) as PanelContainer
	card.add_theme_stylebox_override("panel", _frame())
	var head := report._boss.get_parent().get_parent() as HBoxContainer
	var ribbon := head.get_parent().get_parent() as PanelContainer
	ribbon.add_theme_stylebox_override("panel", F.box(F.COPPER, F.LINE, 5))
	var badge := head.get_child(0) as PanelContainer
	badge.add_theme_stylebox_override("panel", F.box(F.INK, F.BRASS))
	var heading := report._boss.get_parent().get_child(0) as Label
	heading.add_theme_font_override("font", F.display_font())
	heading.add_theme_color_override("font_color", F.PAPER)
	report._boss.add_theme_color_override("font_color", F.HONEY)
	var view := _banner(level, Vector2(192, 62))
	if view:
		head.add_child(view)
		head.move_child(view, 2)
	for metric: Label in [report._kills_total, report._boss_time, report._materials_total]:
		metric.add_theme_color_override("font_color", F.GOLD)
		var column := metric.get_parent()
		column.get_child(0).add_theme_color_override("font_color", F.MUTED)
		column.get_parent().get_parent().add_theme_stylebox_override("panel", F.box(F.INK, F.EDGE))
	for list: VBoxContainer in [report._kills_list, report._materials_list]:
		var titles := list.get_parent().get_parent().get_child(0)
		titles.get_child(0).add_theme_color_override("font_color", F.PAPER)
		titles.get_child(1).add_theme_color_override("font_color", F.MUTED)
	for line: ColorRect in card.find_children("*", "ColorRect", true, false):
		line.color = F.LINE
	report._reaction.add_theme_color_override("font_color", F.PAPER)
	report._reaction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	report._status.add_theme_color_override("font_color", F.HONEY)
	report._status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


static func _rows(list: VBoxContainer) -> void:
	for item in list.get_children():
		if item is Label:
			item.add_theme_color_override("font_color", F.MUTED)
		elif item is PanelContainer:
			var fill := F.INK if item.get_index() % 2 == 0 else F.DEEP
			item.add_theme_stylebox_override("panel", F.box(fill, fill, 2, 0))
			var row := item.get_child(0).get_child(0)
			row.get_child(0).add_theme_color_override("font_color", F.PAPER)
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
	var style := F.box(F.DEEP, F.BRASS, 6)
	style.shadow_color = Color("#170904e0")
	style.shadow_size = 12
	return style


static func _shade(rect: Control) -> void:
	rect.draw_rect(Rect2(Vector2.ZERO, rect.size), Color(1, 1, 1, 0.87))
