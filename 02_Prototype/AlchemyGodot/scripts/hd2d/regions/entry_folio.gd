extends RefCounted
## Presentation only. The village keeps ownership of selection, inventory and focus.
const F := preload("res://scripts/hd2d/folio.gd")
const FAMILIES := ["","star","tide","crystal","aether"]
const FAMILY_COLORS := [F.GOLD,Color("ffa368"),Color("6fe1cc"),Color("8dcfff"),Color("dbaffd")]
const PREVIEWS := "res://art/hd2d/regions/previews/"


class EntryButton extends Button:
	func _make_custom_tooltip(for_text: String) -> Object:
		if for_text.strip_edges().is_empty():
			return null
		var panel := PanelContainer.new()
		var style := F.box(Color("17141dfb"), F.BRASS, 6)
		style.set_content_margin_all(12)
		panel.add_theme_stylebox_override("panel",style)
		var label := preload("res://scripts/hd2d/input_line.gd").new()
		label.add_theme_color_override("font_color",F.PAPER)
		label.add_theme_font_size_override("font_size",16)
		if "{" in for_text:
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			label.add_theme_constant_override("line_spacing", 8)
			label.custom_minimum_size.y = 34
		label.set_copy(for_text)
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
	_button_style(b,pixels)
	put(parent,b,rect)
	return b


static func _button_style(b: Button, pixels: int) -> void:
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", pixels)
	b.add_theme_color_override("font_color", F.PAPER)
	b.add_theme_color_override("font_hover_color", F.HONEY)
	var empty := StyleBoxEmpty.new()
	for state in ["normal","hover","pressed","disabled","focus","hover_pressed"]:
		b.add_theme_stylebox_override(state, empty)
	b.add_theme_stylebox_override("focus", F.box(Color.TRANSPARENT, F.HONEY, 5))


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


static func draw_action(b: Button, primary: bool, select_on_focus:=false) -> void:
	if select_on_focus: primary = b.has_focus()
	var hot := not b.disabled and (b.is_hovered() or b.has_focus())
	var rect := Rect2(Vector2.ZERO,b.size)
	if primary:
		for i in range(3,0,-1):
			var glow := Color("f7bb42",0.035 if hot else 0.018)
			plate(b,rect.grow(i*3),glow,glow,glow,11)
		var top := Color("ffda78") if hot else Color("edc362")
		var low := Color("c58328") if hot else Color("ae6b1f")
		plate(b,rect,low if b.button_pressed else top,low,F.HONEY,9)
		plate(b,rect.grow(-4),Color.TRANSPARENT,Color.TRANSPARENT,Color("ffdc8188"),6)
		for x in [18.0,b.size.x-18]:
			F.diamond(b,Vector2(x,b.size.y/2),3,F.HONEY)
	else:
		plate(b,rect,F.COPPER if hot else F.INK,F.INK,F.GOLD if hot else F.LINE)
	var pixels := b.get_theme_font_size("font_size")
	if primary: text(b,rect.size/2+Vector2.DOWN,b.text,pixels,Color("a06a2a"))
	text(b,rect.size/2,b.text,pixels,F.PAPER)


static func action(parent: Control, rect: Rect2, caption: String, primary := false, pixels := 17, select_on_focus := false) -> Button:
	var b := EntryButton.new()
	b.text = caption
	style_action(b,primary,pixels,select_on_focus)
	put(parent,b,rect)
	return b


## Native dialog buttons already own focus, hotkeys and their original callbacks.
static func style_action(b: Button, primary := false, pixels := 17, select_on_focus := false) -> void:
	_button_style(b,pixels)
	for state in ["font_color", "font_pressed_color","font_hover_color","font_hover_pressed_color","font_disabled_color","font_focus_color"]:
		b.add_theme_color_override(state,Color.TRANSPARENT)
	b.draw.connect(draw_action.bind(b,primary,select_on_focus))

static func rule(node: Control, p: Vector2, end: Vector2) -> void:
	node.draw_line(p,end,Color(F.GOLD,0.27),1.0,true)
	for at in [p,end]:
		F.diamond(node,at,2,Color(F.GOLD,0.65))


static func rail(node: Control, x: float) -> void:
	node.draw_line(Vector2(x,101),Vector2(x,727),Color(F.GOLD,0.24),1.0,true)
	F.diamond(node,Vector2(x,414),8,F.BRASS)
	F.diamond(node,Vector2(x,414),6,F.INK)
	F.diamond(node,Vector2(x,414),2,F.HONEY)


static func section(node:Control, pos:Vector2, title:String, width:float) -> void:
	var length := node.get_theme_default_font().get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,21).x
	text(node,pos,title,21,F.PAPER,HORIZONTAL_ALIGNMENT_LEFT)
	if length+32 < width:
		rule(node,pos+Vector2(length+24,0),pos+Vector2(width,0))


static func highlight(node:Control,bounds:Rect2,selected:bool) -> void:
	var a := bounds.position
	var b := bounds.end
	var tint := Color(F.GOLD,0.24 if selected else 0.12)
	node.draw_polygon(PackedVector2Array([a,Vector2(b.x,a.y),b,Vector2(a.x,b.y)]),
		PackedColorArray([tint,Color(tint,0),Color(tint,0),tint]))
	node.draw_line(a,Vector2(a.x,b.y),F.HONEY if selected else F.BRASS,2.0)


static func ring(node:Control,pos:Vector2,r:float,tint:Color,active:bool) -> void:
	node.draw_circle(pos,r,Color("18131cbb"),true,-1,true)
	node.draw_arc(pos,r,0,TAU,56,tint,1.4 if active else 1.0,true)
	if active:
		for i in 4:
			node.draw_arc(pos,r+4,i*PI/2+0.07,(i+1)*PI/2-0.07,20,tint,1.3,true)
		F.diamond(node,pos-Vector2(0,r+4),4,tint)
