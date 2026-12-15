extends RefCounted
## Presentation only. The village keeps ownership of selection, inventory and focus.
const F := preload("res://scripts/hd2d/folio.gd")
const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const PREVIEWS := "res://art/hd2d/regions/previews/"
const ICONS := preload("res://scripts/hd2d/spell_icons.gd")
const FAMILY := {
	"star": preload("res://ui/skill_alchemy/starfire.svg"),
	"tide": preload("res://ui/skill_alchemy/tide.svg"),
	"crystal": preload("res://ui/skill_alchemy/crystal_core.svg"),
	"aether": preload("res://ui/skill_alchemy/aether.svg"),
}


static func picture(level_id: StringName, fallback: Texture2D = null) -> Texture2D:
	var key := String(level_id).trim_suffix("_boss")
	# An editor assignment always wins over our replacements for the old ground tiles.
	if fallback and fallback.resource_path != "res://art/regions/%s/ground.png" % key \
			and fallback.resource_path != "res://art/expedition_rebuild/wilds_preview.jpg":
		return fallback
	if not key.is_valid_filename():
		return fallback
	var path := PREVIEWS + key + ".png"
	return load(path) as Texture2D if ResourceLoader.exists(path, "Texture2D") else fallback


static func install(panel: Control, talent: Button) -> void:
	var margin := panel.get_node("Margin") as MarginContainer
	var background := panel.get_node("Background") as NinePatchRect
	# Other pages live under this same panel and keep their own authored theme.
	var root_theme := panel.get_tree().root.theme
	margin.theme = root_theme if root_theme != null else F.theme()
	background.hide()
	margin.visibility_changed.connect(func(): background.visible = not margin.visible)
	margin.draw.connect(F.draw_frame.bind(margin))
	margin.add_theme_constant_override("margin_top", 21)
	margin.add_theme_constant_override("margin_bottom", 22)
	var content := margin.get_node("Content") as VBoxContainer
	content.add_theme_constant_override("separation", 8)
	var header := content.get_node("Header") as HBoxContainer
	var compass := Control.new()
	compass.custom_minimum_size.x = 52
	compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	compass.draw.connect(_draw_seal.bind(compass))
	header.add_child(compass)
	header.move_child(compass, 0)
	_text(header.get_node("Titles/Title"), F.PAPER, 30, true)
	_text(header.get_node("Titles/Subtitle"), F.MUTED, 14)
	F.action(header.get_node("Close"), false, 21)
	var columns := content.get_node("Columns") as HBoxContainer
	columns.add_theme_constant_override("separation", 18)
	for separator: Separator in [content.get_node("HeaderLine"), content.get_node("FooterLine"), columns.get_node("Divider")]:
		separator.modulate = Color.WHITE
		separator.add_theme_constant_override("separation", 1)
		var line := StyleBoxLine.new()
		line.color = Color("#655641")
		line.vertical = separator is VSeparator
		line.thickness = 1
		separator.add_theme_stylebox_override("separator", line)
	var destination := columns.get_node("Destination") as VBoxContainer
	var abilities := columns.get_node("Abilities") as VBoxContainer
	destination.size_flags_stretch_ratio = 1.56
	_heading(destination, "选择目的地")
	_heading(abilities, "出战编成")
	var scroll := destination.get_node("Row/LevelScroll") as ScrollContainer
	scroll.custom_minimum_size.x = 226
	scroll.follow_focus = true
	scroll.get_node("LevelList").size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.get_node("LevelList").add_theme_constant_override("separation", 6)
	var details := destination.get_node("Row/Details") as VBoxContainer
	details.add_theme_constant_override("separation", 7)
	var preview := details.get_node("LevelPreview") as TextureRect
	preview.custom_minimum_size.y = 204
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	preview.draw.connect(F.draw_border.bind(preview))
	_text(details.get_node("DestinationTitle"), F.GOLD, 21, true)
	var description := details.get_node("DescriptionScroll") as ScrollContainer
	description.custom_minimum_size.y = 85
	description.size_flags_vertical = Control.SIZE_FILL
	var notes := description.get_node("DescriptionContent") as VBoxContainer
	notes.add_theme_constant_override("separation", 4)
	_text(notes.get_node("DestinationDescription"), Color("#d5dfda"), 15)
	_text(notes.get_node("ChooseHint"), F.MUTED, 13)
	abilities.get_node("SkillList").size_flags_vertical = Control.SIZE_EXPAND_FILL
	abilities.get_node("SkillList").add_theme_constant_override("separation", 6)
	F.action(abilities.get_node("EditSkills"))
	F.action(talent)
	talent.custom_minimum_size.y = 36
	_text(content.get_node("Feedback"), F.MUTED, 14)
	var footer := content.get_node("Footer") as HBoxContainer
	footer.get_node("AbilityInfo").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.get_node("AbilityInfo").custom_minimum_size.x = 286
	for side in ["DestinationInfo", "AbilityInfo"]:
		var info := footer.get_node(side) as VBoxContainer
		info.add_theme_constant_override("separation", 0)
		_text(info.get_child(0), F.MUTED, 13)
		_text(info.get_child(1), F.PAPER if side == "DestinationInfo" else F.MINT, 17)
	F.action(footer.get_node("Cancel"))
	F.action(footer.get_node("Confirm"), true, 18)


static func card(button: Button, entry: LevelEntry, ordinal: int) -> void:
	var title := entry.display_name
	var badge := "%02d" % ordinal
	if title.begins_with("第") and title.contains("关 · "):
		title = title.get_slice(" · ", 1)
	elif entry.level_id == &"greyford_wilds":
		title = title.get_slice(" · ", 0)
		badge = "∞"
	button.text = title
	button.accessibility_name = entry.display_name
	button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	button.custom_minimum_size.y = 51
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.autowrap_mode = TextServer.AUTOWRAP_OFF
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.add_theme_font_size_override("font_size", 15)
	button.draw.connect(_draw_card.bind(button, picture(entry.level_id, entry.preview), badge))


static func select(button: Button, chosen: bool) -> void:
	button.set_meta("hd_selected", chosen)
	var fill := F.TEAL if chosen else Color("#132731")
	var edge := F.GOLD if chosen else F.EDGE
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var highlight := state == "hover" or state == "pressed"
		var box := F.box(fill.lightened(0.07) if highlight else fill, F.BRASS if highlight else edge, 3)
		box.content_margin_left = 81
		box.content_margin_right = 20
		button.add_theme_stylebox_override(state, box)
	button.add_theme_stylebox_override("focus", F.box(Color.TRANSPARENT, F.GOLD if chosen else F.MINT, 3, 2))
	button.add_theme_color_override("font_color", F.GOLD if chosen else F.PAPER)
	button.add_theme_color_override("font_focus_color", F.GOLD if chosen else F.MINT)
	button.add_theme_color_override("font_hover_color", F.GOLD)
	button.modulate = Color(1, 1, 1, 0.62) if button.disabled else Color.WHITE
	button.queue_redraw()


static func skill(row: HBoxContainer, id: String) -> void:
	var family := SKILLS.family(id)
	var accent: Color = SKILLS.COLORS.get(family, F.EDGE)
	var icon: Texture2D = FAMILY.get(family)
	var backing := true
	if not id.is_empty():
		var spell := ICONS.texture(StringName(id))
		if spell:
			icon = spell
			backing = false
	row.custom_minimum_size.y = 45
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.draw.connect(_draw_slot.bind(row, icon, accent, backing))
	var activation := row.get_child(0) as Label
	var title := row.get_child(1) as Label
	activation.custom_minimum_size.x = 122
	activation.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_text(activation, F.MUTED if id.is_empty() else F.MINT, 14)
	_text(title, Color("#869a9f") if id.is_empty() else F.PAPER, 17)
	if not id.is_empty():
		var stock := row.get_child(2) as Label
		var quality := stock.get_theme_color("font_color").lightened(0.45)
		_text(stock, quality, 14)
		var end := row.get_child(-1) as Label
		var pad := StyleBoxEmpty.new()
		pad.content_margin_right = 12
		end.add_theme_stylebox_override("normal", pad)
		end.custom_minimum_size.x = 113 if end == stock else 54
		if end != stock:
			_text(end, F.GOLD, 13)


static func _heading(section: VBoxContainer, title: String) -> void:
	section.add_theme_constant_override("separation", 8)
	var label := section.get_node("Heading") as Label
	label.text = title
	_text(label, F.PAPER, 21, true)
	var pad := StyleBoxEmpty.new()
	pad.content_margin_left = 21
	label.add_theme_stylebox_override("normal", pad)
	label.draw.connect(func(): F.diamond(label, Vector2(7, label.size.y / 2), 6, F.GOLD))


static func _text(label: Label, tint: Color, size: int, display := false) -> void:
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	if display:
		label.add_theme_font_override("font", F.display_font())


static func _draw_card(button: Button, image: Texture2D, number: String) -> void:
	var chosen := bool(button.get_meta("hd_selected", false))
	var rect := Rect2(7, roundf((button.size.y - 36) / 2.0), 64, 36)
	if image:
		button.draw_texture_rect(image, rect, false, Color.WHITE if chosen else Color("#d3d8da"))
	button.draw_rect(rect, F.BRASS if chosen else F.EDGE, false, 1)
	button.draw_rect(Rect2(rect.position, Vector2(22, 17)), Color("#081724ed"))
	button.draw_string(button.get_theme_font("font"), rect.position + Vector2(0, 13), number, HORIZONTAL_ALIGNMENT_CENTER, 22, 12, F.GOLD if chosen else F.PAPER)
	if chosen:
		F.diamond(button, Vector2(button.size.x - 13, button.size.y / 2), 5, F.GOLD)


static func _draw_slot(row: HBoxContainer, icon: Texture2D, accent: Color, backing: bool) -> void:
	var middle := Vector2(27, roundf(row.size.y / 2))
	var panel := F.box(F.INK.lerp(accent, 0.075) if icon else Color("#101f29"), F.EDGE if icon else Color("#233740"), 3)
	row.draw_style_box(panel, Rect2(Vector2.ZERO, row.size))
	if icon:
		row.draw_rect(Rect2(0, 4, 3, row.size.y - 8), accent)
		if backing:
			F.diamond(row, middle, 19, accent.lightened(0.58))
		var side := 21 if backing else 36
		row.draw_texture_rect(icon, Rect2((middle - Vector2.ONE * side * 0.5).round(), Vector2.ONE * side), false)
	else:
		F.diamond(row, middle, 15, F.EDGE)
		F.diamond(row, middle, 13, F.DEEP)
		F.diamond(row, middle, 4, Color("#507077"))


static func _draw_seal(node: Control) -> void:
	var center := (node.size * 0.5).round()
	node.draw_circle(center, 22, F.LINE, false, 1.0, true)
	node.draw_circle(center, 18, F.BRASS, false, 1.0, true)
	for i in 8:
		var axis := Vector2.UP.rotated(PI * i / 4)
		var wing := axis.orthogonal() * 4
		var tip := center + axis * (26 if i % 2 == 0 else 14)
		node.draw_colored_polygon(PackedVector2Array([center - wing, tip, center]), F.GOLD)
		node.draw_colored_polygon(PackedVector2Array([center + wing, tip, center]), F.LINE)
	F.diamond(node, center, 8, F.DEEP)
	F.diamond(node, center, 5, F.MINT)
