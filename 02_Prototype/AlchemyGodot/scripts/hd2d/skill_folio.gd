extends RefCounted
## Shared presentation for the codex, deployment, rune rewards and practice.
## All data, access checks, selection and focus stay in the owning panels.

const ART := preload("res://scripts/hd2d/alchemy_art.gd")
const F := ART.FOLIO
const SPELLS := preload("res://scripts/hd2d/spell_icons.gd")
const RUNES := preload("res://scripts/hd2d/rune_icons.gd")


static func install(node: Control) -> void:
	# Deployment has an authored theme between this page and the root.
	var shared := node.get_tree().root.theme
	node.theme = shared if shared != null else F.theme()


static func heading(label: Label, points: int, mark := "", extent := 26) -> void:
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_font_override("font", F.display_font())
	label.add_theme_color_override("font_color", F.PAPER)
	if not mark.is_empty():
		ART.heading(label, mark, extent)
		label.custom_minimum_size.y = extent
	else:
		var pad := StyleBoxEmpty.new()
		pad.content_margin_left = 18
		label.add_theme_stylebox_override("normal", pad)
		label.draw.connect(func(): F.diamond(label, Vector2(6, label.size.y * 0.5), 5, F.GOLD))


static func rule(parent: Container, vertical := false) -> void:
	var line: Separator = VSeparator.new() if vertical else HSeparator.new()
	line.add_theme_constant_override("separation", 1)
	ART.brass_rule(line, vertical)
	parent.add_child(line)


static func badge(image: Texture2D, extent: int) -> TextureRect:
	var mark := ART.icon(image, extent)
	mark.custom_minimum_size.y = extent
	mark.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return mark


static func picture(button: Button, image: Texture2D, extent: int) -> void:
	button.icon = image
	button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	button.add_theme_constant_override("icon_max_width", extent)
	button.add_theme_constant_override("h_separation", 7)


static func menu(field: OptionButton, extent := 22) -> void:
	field.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	field.add_theme_constant_override("arrow_margin", 6)
	field.add_theme_constant_override("icon_max_width", extent)
	field.get_popup().add_theme_constant_override("icon_max_width", extent)
	field.get_popup().add_theme_font_size_override("font_size", 15)
	field.get_popup().max_size = Vector2i(0, 420)
	field.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


static func panel(pane: PanelContainer, pad: int) -> void:
	var edge := F.box(Color("#16121cf5"), Color("#9579588c"), 3)
	edge.set_content_margin_all(pad)
	edge.shadow_size = 8
	edge.shadow_color = Color("#0a070ea0")
	pane.add_theme_stylebox_override("panel", edge)


static func tab_bar(tabs: TabBar) -> void:
	tabs.add_theme_font_size_override("font_size", 15)
	for state in ["tab_selected", "tab_unselected", "tab_hovered"]:
		var selected: bool = state == "tab_selected"
		var bg := Color("#e9ae411c") if selected else Color("#e9ae4110") if state == "tab_hovered" else Color.TRANSPARENT
		var tab := F.plate(bg, F.GOLD if selected else Color("#bd9b6350"))
		tab.set_border_width_all(0)
		tab.border_width_bottom = 2 if selected else 1
		tab.set_corner_radius_all(0)
		tab.content_margin_bottom = 7
		tabs.add_theme_stylebox_override(state, tab)
	tabs.add_theme_color_override("font_selected_color", F.GOLD)
	tabs.add_theme_color_override("font_unselected_color", F.MUTED)
	tabs.add_theme_color_override("font_hovered_color", F.HONEY)


static func reader(list: ItemList, with_icons: bool) -> void:
	list.add_theme_stylebox_override("panel", F.plate(F.INK, F.EDGE, 6))
	list.add_theme_stylebox_override("focus", F.box(Color.TRANSPARENT, F.LINE))
	var selected := F.box(F.COPPER, F.GOLD, 3)
	selected.border_width_left = 3
	for state in ["selected", "selected_focus", "hovered_selected", "hovered_selected_focus"]:
		list.add_theme_stylebox_override(state, selected)
	list.add_theme_stylebox_override("hovered", F.box(F.COPPER, F.EDGE))
	for state in ["cursor", "cursor_unfocused"]:
		list.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	list.add_theme_color_override("font_color", F.PAPER if with_icons else F.MUTED)
	list.add_theme_color_override("font_selected_color", F.PAPER)
	list.add_theme_font_size_override("font_size", 17 if with_icons else 14)
	list.add_theme_constant_override("v_separation", 6 if with_icons else 2)
	if with_icons:
		list.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		list.fixed_icon_size = Vector2i(32, 32)
		list.add_theme_constant_override("icon_margin", 12)


static func slot(button: Button) -> void:
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size.y = 57
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_stylebox_override("normal", F.plate(F.INK, F.EDGE, 5))
	button.add_theme_stylebox_override("pressed", F.plate(F.COPPER, F.GOLD, 5))
	button.add_theme_stylebox_override("hover_pressed", F.plate(F.COPPER, F.HONEY, 5))
	button.draw.connect(func():
		if button.button_pressed:
			F.diamond(button, Vector2(button.size.x - 9, 9), 4, F.GOLD))


static func draw_dial(node: Control, at: Vector2, radius: float) -> void:
	node.draw_circle(at, radius, F.DEEP)
	node.draw_circle(at, radius, F.LINE, false, 1, true)
	node.draw_circle(at, radius - 5, Color(F.BRASS, 0.6), false, 1, true)
	for i in 24:
		var direction := Vector2.UP.rotated(i * TAU / 24)
		var point := at + direction * radius
		if i % 6 == 0:
			F.diamond(node, point, 6, F.DEEP)
			F.diamond(node, point, 4, F.GOLD)
		else:
			node.draw_line(point - direction * 4, point, F.LINE, 1, true)
	for side: int in [-1, 1]:
		var offset := (node.size.x * 0.46 - radius) * 0.75
		var axis := Vector2.RIGHT * side
		var tip := at + axis * (radius + offset)
		node.draw_line(at + axis * (radius + 9), tip, Color(F.LINE, 0.75))
		F.diamond(node, tip, 4, F.BRASS)
		F.diamond(node, tip + axis * 10, 2, F.LINE)


static func formation(node: Control, accents: Array[Color]) -> void:
	if node.size.y < 70:
		return
	var center := (node.size * 0.5).round()
	var radius := minf(91, (node.size.y - 16) * 0.46)
	draw_dial(node, center, radius)
	var points := PackedVector2Array()
	for i in 5:
		points.append((center + Vector2.UP.rotated(TAU * i / 5) * radius * 0.68).round())
	for i in 5:
		node.draw_line(points[i], points[(i + 1) % 5], Color(F.BRASS, 0.55), 1, true)
		node.draw_line(points[i], points[(i + 2) % 5], F.EDGE, 1, true)
	for i in 5:
		var at := points[i]
		var tint := accents[i] if i < accents.size() else F.EDGE
		F.diamond(node, at, radius * 0.18, tint)
		F.diamond(node, at, radius * 0.15, F.DEEP)
		F.diamond(node, at, radius * 0.10 if i < accents.size() else 2, tint)
	F.diamond(node, center, radius * 0.15, F.BRASS)
	F.diamond(node, center, radius * 0.10, F.DEEP)
	F.diamond(node, center, radius * 0.06, F.GOLD)


static func rune_card(pick: Button, texture: Texture2D) -> void:
	pick.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pick.custom_minimum_size.y = 214
	for state in ["normal", "hover", "pressed"]:
		var style := pick.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		style.content_margin_top = 144
		style.content_margin_bottom = 6
		pick.add_theme_stylebox_override(state, style)
	pick.draw.connect(func():
		var center := Vector2(roundf(pick.size.x * 0.5), 80)
		draw_dial(pick, center, 61)
		if texture:
			pick.draw_texture_rect(texture, Rect2(center - Vector2(48, 48), Vector2(96, 96)), false))
