extends RefCounted
## Presentation only. The village keeps ownership of selection, inventory and focus.
const F := preload("res://scripts/hd2d/folio.gd")
const FAMILIES := ["","star","tide","crystal","aether"]
const FAMILY_COLORS := [F.GOLD,Color("ffa368"),Color("6fe1cc"),Color("8dcfff"),Color("dbaffd")]
const PREVIEWS := "res://art/hd2d/regions/previews/"


class EntryButton extends Button:
	func _make_custom_tooltip(for_text: String) -> Object:
		var panel := PanelContainer.new()
		var style := F.box(Color("24150ffb"), F.BRASS, 6)
		style.set_content_margin_all(12)
		panel.add_theme_stylebox_override("panel",style)
		var label := Label.new()
		label.text = for_text
		label.add_theme_color_override("font_color",F.PAPER)
		label.add_theme_font_size_override("font_size",16)
		if "\n" in for_text:
			label.custom_minimum_size.x = 335
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		panel.add_child(label)
		return panel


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


static func draw_seal(node: Control) -> void:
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
	F.diamond(node, center, 5, F.HONEY)

## All geometry is in the workshop's 1440 x 810 reference space.
static func put(parent: Control, child: Control, rect: Rect2) -> void:
	parent.add_child(child)
	child.position = rect.position
	child.size = rect.size


static func label(parent: Control, rect: Rect2, text: String, pixels := 18, color := F.PAPER, centered := false) -> Label:
	var node := Label.new()
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_font_size_override("font_size", pixels)
	node.add_theme_color_override("font_color", color)
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if centered:
		node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.clip_text = true
	node.text = text
	put(parent, node, rect)
	return node


static func button(parent: Control, rect: Rect2, caption := "", pixels := 17) -> Button:
	var b := EntryButton.new()
	b.text = caption
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", pixels)
	b.add_theme_color_override("font_color", F.PAPER)
	b.add_theme_color_override("font_hover_color", F.HONEY)
	var empty := StyleBoxEmpty.new()
	for state in ["normal","hover","pressed","disabled","focus","hover_pressed"]:
		b.add_theme_stylebox_override(state, empty)
	b.add_theme_stylebox_override("focus", F.box(Color.TRANSPARENT, F.HONEY, 5))
	put(parent,b,rect)
	return b


static func clipped(rect: Rect2, cut: float) -> PackedVector2Array:
	var a := rect.position
	var b := rect.end
	return PackedVector2Array([a + Vector2(cut,0), Vector2(b.x-cut,a.y), Vector2(b.x,a.y+cut),
		b - Vector2(0,cut), b - Vector2(cut,0), Vector2(a.x+cut,b.y), Vector2(a.x,b.y-cut),a+Vector2(0,cut)])


static func plate(node: Control, rect: Rect2, top: Color, bottom: Color, line: Color, cut := 7.0, thickness := 1.2) -> void:
	var points := clipped(rect,cut)
	var colors := PackedColorArray([top,top,top,bottom,bottom,bottom,bottom,top])
	node.draw_polygon(points, colors)
	points.append(points[0])
	node.draw_polyline(points,line,thickness,true)


static func frame(node: Control, r: Rect2) -> void:
	plate(node, r.grow(4), Color("210f09df"), Color("150b08dd"), Color("1e0f0999"), 16)
	plate(node, r, Color("462c1efa"),Color("21140ffb"),Color("b57d43"),14,1.8)
	plate(node, r.grow(-5), Color.TRANSPARENT,Color.TRANSPARENT,Color("71492d"),11)
	for start in [r.position,Vector2(r.end.x,r.position.y),r.end,Vector2(r.position.x,r.end.y)]:
		var inward: Vector2 = (r.get_center() - start).sign()
		var corner: Vector2 = start + inward*7.0
		node.draw_polyline(PackedVector2Array([corner+inward*Vector2(0,27),corner+inward*Vector2(0,10),
			corner+inward*Vector2(10,0),corner+inward*Vector2(37,0)]),F.GOLD,1.35,true)
		F.diamond(node,start+inward*14,3.2,F.HONEY)
	F.diamond(node,Vector2(r.get_center().x,r.end.y),4,F.GOLD)


static func text(node: Control, center: Vector2, value: String, pixels: int, tint := F.PAPER, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var font := node.get_theme_default_font()
	var x := center.x
	if align != HORIZONTAL_ALIGNMENT_LEFT:
		x -= font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x * (0.5 if align == HORIZONTAL_ALIGNMENT_CENTER else 1.0)
	var y := center.y + (font.get_ascent(pixels)-font.get_descent(pixels))*0.5
	node.draw_string(font, Vector2(x,y).round(), value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, tint)


static func draw_action(b: Button, primary: bool) -> void:
	var hot := not b.disabled and (b.is_hovered() or b.has_focus())
	var rect := Rect2(Vector2.ZERO,b.size)
	if primary:
		plate(b,rect.grow(3),F.DEEP,F.DEEP,F.LINE,11,1.6)
		var a := Color("ffeca9") if hot else Color("ffe1a1")
		var z := Color("e9a962") if hot else Color("ce914b")
		plate(b,rect,z if b.button_pressed else a,z,F.HONEY,9)
		plate(b,rect.grow(-4),Color.TRANSPARENT,Color.TRANSPARENT,Color("b77b3e"),6)
		for x in [18.0,b.size.x-18]:
			F.diamond(b,Vector2(x,b.size.y/2),4,F.LINE)
	else:
		plate(b,rect,F.COPPER if hot else F.INK,F.INK,F.GOLD if hot else F.LINE)
	text(b,rect.size/2,b.text, b.get_theme_font_size("font_size"), F.INK if primary else F.PAPER)


static func action(parent: Control, rect: Rect2, caption: String, primary := false, pixels := 17) -> Button:
	var b := button(parent,rect,caption,pixels)
	for state in ["font_color", "font_pressed_color","font_hover_color","font_hover_pressed_color","font_disabled_color","font_focus_color"]:
		b.add_theme_color_override(state,Color.TRANSPARENT)
	b.draw.connect(draw_action.bind(b,primary))
	return b
