extends "res://scripts/expedition_lab/lab_map.gd"
## A real survey map: all floor strokes rasterize the same gameplay mask as
## collision and monsters. No disconnected abstract room cards masquerade as floor.
const BLACK := Color("#101a19")
const EDGE_INK := Color("#b6ae8d")
const FLOOR_INK := Color("#55695c")
const VAULT_INK := Color("#6d625a")
const ROUTE_INK := Color("#ceb383")
const CYAN_INK := Color("#accfc8")
const RED_INK := Color("#eaa081")

var charts: Dictionary = {}
var picked := -1
var c_font: Font
var _ui_seed := 0

func setup(source: Node2D) -> void:
	super.setup(source)
	c_font = get_theme_default_font()
	_ui_seed = int(source.layout.seed)
	name = "HollowsSurvey"
	texture_filter = TEXTURE_FILTER_NEAREST
	for section: Dictionary in source.layout.sections:
		_prepare_chart(section)

func cycle_layer(step: int) -> void:
	if not atlas or field.layout.sections.is_empty():
		return
	var sections: Array = field.layout.sections
	picked = posmod((_section_index() if picked < 0 else picked)+step,sections.size())
	queue_redraw()

func toggle_atlas() -> void:
	picked = -1
	super.toggle_atlas()

func _section_index() -> int:
	var list: Array = field.layout.sections
	for i in list.size():
		if String(list[i].id)==String(field.current_section):
			return i
	return 0

func _prepare_chart(section: Dictionary) -> void:
	var mask: Dictionary = field.layout.grid
	var extent: Vector2i = mask.size
	var csize := float(mask.cell_size)
	var offset: Vector2 = mask.get("origin",Vector2.ZERO)
	var rect: Rect2 = section.bounds
	var first := Vector2i(((rect.position-offset)/csize).floor()).max(Vector2i.ZERO)
	var last := Vector2i(((rect.end-offset)/csize).ceil()).min(extent)
	var sz := last-first
	if sz.x<1 or sz.y<1:
		return
	var img := Image.create_empty(sz.x,sz.y,false,Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	var base := FLOOR_INK if int(section.get("layer", 0))==0 and String(section.get("kind","")) in ["exterior","outdoor","overworld","moor","surface"] else VAULT_INK
	var data: PackedByteArray = mask.open
	for py in sz.y:
		for px in sz.x:
			var x := first.x+px
			var y := first.y+py
			if data[y*extent.x+x] == 0:
				continue
			var outline: bool = x <= 0 or y <= 0 or x >= extent.x-1 or y >= extent.y-1 \
				or data[y*extent.x+x-1]==0 or data[y*extent.x+x+1]==0 or data[(y+1)*extent.x+x]==0 or data[(y-1)*extent.x+x]==0
			img.set_pixel(px,py,Color(EDGE_INK,0.84) if outline else base.lightened(float(posmod(x*37+y*97,5))*0.012))
	charts[String(section.id)]={"rect":Rect2(offset+Vector2(first)*csize,Vector2(sz)*csize),"ink":ImageTexture.create_from_image(img)}

func _draw_chart(c: Control, section: Dictionary, bounds: Rect2, compact: bool) -> void:
	var id := String(section.id)
	if not charts.has(id):
		return
	var chart: Dictionary = charts[id]
	var source: Rect2 = chart.rect
	var whole := source
	if compact and int(field.layout.get("edition",3)) >= 4:
		# The atlas keeps the entire floor. Only the HUD's minimap follows
		# the player, so a larger map does not shrink nearby door cues.
		var ratio := bounds.size.x / bounds.size.y
		var span := Vector2(1840.0 * ratio,1840.0).min(whole.size)
		var corner: Vector2 = (field.player.position-span*0.5).clamp(whole.position,whole.end-span)
		source = Rect2(corner,span)
	var frame := _map_rect(source,source,bounds)
	var occupied: Array[Rect2] = []
	var tex: Texture2D = chart.ink
	var factor := tex.get_size() / whole.size
	c.draw_texture_rect_region(tex,frame,Rect2((source.position-whole.position)*factor,source.size*factor))
	if not compact:
		for path: Dictionary in field.layout.get("paths",[]):
			if String(path.get("section",""))!=id:
				continue
			if not String(path.get("kind","")).contains("main"):
				continue
			var pts := PackedVector2Array()
			for point: Vector2 in path.points:
				pts.append(_map_at(point,source,bounds))
			if pts.size()>1:
				c.draw_polyline(pts,Color(ROUTE_INK,0.32),1.6,true)
	for lm: Dictionary in field.layout.get("landmarks",[]):
		if String(lm.get("section","")) != id:
			continue
		var r: Rect2 = lm.get("bounds",Rect2())
		var at: Vector2 = lm.get("center",r.get_center())
		if compact and not source.grow(-field.v3_space.cell).has_point(at):
			continue
		var p := _map_at(at,source,bounds)
		if compact:
			c.draw_circle(p,2.3,ROUTE_INK,false,1.0,true)
		else:
			var display := String(lm.get("label",""))
			_chart_label(c,display,p,PAPER,16,occupied,bounds,true)
	for door: Dictionary in field.layout.gates:
		var room: Dictionary = field.area_index.get(door.area,{})
		if String(room.get("section",""))!=id:
			continue
		if compact and not source.grow(-field.v3_space.cell).has_point(door.position):
			continue
		var p := _map_at(door.position,source,bounds)
		var tint := BOSS_COLOR if door.kind=="boss" else CYAN_INK
		if field.gate_locked(door):
			tint=Color("#a7a699")
		_diamond(c,p,4.2 if compact else 6.0,tint)
		if not compact:
			# Door labels name the destination; they never draw a walkable
			# connection through void between two independent floors.
			var label := String(door.label).split("·")[0].strip_edges()
			_chart_label(c,label,p,tint,14,occupied,bounds,false)
	for mark: Dictionary in field.layout.elites:
		var room: Dictionary = field.area_index.get(mark.area,{})
		if String(room.get("section",""))!=id:
			continue
		if compact and not source.grow(-field.v3_space.cell).has_point(mark.position):
			continue
		var p := _map_at(mark.position,source,bounds)
		var state: Dictionary = field.encounter.elite_states.get(String(mark.id),{})
		var tint := Color("#a69a89") if String(state.get("state",""))=="cleared" else RED_INK
		c.draw_circle(p,2.8 if compact else 4.6,tint,false,1.5,true)
	if String(field.current_section)==id and source.has_point(field.player.position):
		var at := _map_at(field.player.position,source,bounds)
		c.draw_circle(at,4.4 if compact else 7,Color(BLACK,0.82),true,-1,true)
		c.draw_circle(at,3.2 if compact else 5.0,Color("#fff5d7"),true,-1,true)

func _chart_label(c: Control, label: String, point: Vector2, tint: Color, font_px: int,
		occupied: Array[Rect2], frame: Rect2, is_landmark: bool) -> void:
	if label.is_empty():
		return
	var width := c_font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,font_px).x
	var size_ := Vector2(width+12.0,22.0)
	var slots := [Vector2(-size_.x*0.5,-32),Vector2(-size_.x*0.5,12),Vector2(12,-10),Vector2(-size_.x-12,-10)]
	if not is_landmark:
		slots = [Vector2(12,10),Vector2(-size_.x-12,10),Vector2(12,-30),Vector2(-size_.x-12,-30),Vector2(-size_.x*0.5,22)]
	for offset: Vector2 in slots:
		var plate := Rect2(point+offset,size_)
		if not frame.grow(8).encloses(plate) or occupied.any(func(other: Rect2)->bool: return plate.grow(3.0).intersects(other)):
			continue
		occupied.append(plate)
		if not is_landmark:
			var to := point.clamp(plate.position,plate.end)
			c.draw_line(point,to,Color(tint,0.6),1.1,true)
		c.draw_rect(plate,Color(BLACK,0.87))
		c.draw_string(c_font,plate.position+Vector2(6,16),label,HORIZONTAL_ALIGNMENT_LEFT,-1,font_px,tint)
		return

func draw_minimap_layer(control: Control) -> void:
	if charts.is_empty() or control.size.x < 30:
		return
	control.draw_rect(Rect2(Vector2.ZERO,control.size),BLACK)
	var s: Dictionary = field.layout.sections[_section_index()]
	_draw_chart(control,s,Rect2(Vector2(6,6),control.size-Vector2(12,12)),true)

func _draw() -> void:
	if not is_instance_valid(field) or charts.is_empty() or c_font==null:
		return
	var room: Dictionary = field.area_index.get(field.current_area,{})
	var section: Dictionary = field.layout.sections[_section_index()]
	var title := String(room.get("label",section.label))
	draw_rect(Rect2(20,20,380,75),Color(BLACK,0.89))
	draw_line(Vector2(20,20),Vector2(400,20),Color("#acb499"),1.1)
	var expedition := "灰渡 · 沉谷外野" if int(field.layout.get("edition",3)) >= 4 else "灰渡 · 沉谷远征"
	draw_string(c_font,Vector2(35,43),"%s  /  #%d" % [expedition,_ui_seed],HORIZONTAL_ALIGNMENT_LEFT,-1,14,LIGHT)
	draw_string(c_font,Vector2(35,67),title,HORIZONTAL_ALIGNMENT_LEFT,-1,22,PAPER)
	draw_string(c_font,Vector2(35,87),"M 实际地形图   ·   F6 重开   ·   F7/F8 换种子",HORIZONTAL_ALIGNMENT_LEFT,-1,13,LIGHT)
	if not atlas and not retry:
		_draw_world_marks()
	if atlas:
		_draw_atlas()
	if retry:
		var p := size*0.5-Vector2(196,48)
		draw_rect(Rect2(p,Vector2(392,96)),Color(BLACK,0.98))
		draw_rect(Rect2(p,Vector2(392,96)),RED_INK,false,1)
		draw_string(c_font,p+Vector2(22,39),"本次探索结束",HORIZONTAL_ALIGNMENT_LEFT,-1,27,PAPER)
		draw_string(c_font,p+Vector2(22,73),"F6 重开本图  /  F7 新地图",HORIZONTAL_ALIGNMENT_LEFT,-1,16,LIGHT)

func _draw_world_marks() -> void:
	super._draw_world_marks()
	var locked: Dictionary=field.nearest_gate
	if not locked.is_empty() and field.gate_locked(locked):
		var pt: Vector2=field.screen_at(locked.position)-Vector2(0,107)
		_mark(pt,"从暗渠内侧开通",Color("#d5bd95"),false)
	var key: String=field.current_area
	if field.side_stores().has(key) and not field._discovered_caches.has(key):
		var at: Vector2=field.area_index[key].center
		if at.distance_to(field.player.position)<225.0:
			_mark(field.screen_at(at)-Vector2(0,55),field.side_stores()[key],ROUTE_INK,false)

func _draw_atlas() -> void:
	var sections: Array = field.layout.sections
	var idx := _section_index() if picked<0 else picked
	var s: Dictionary = sections[idx]
	var outer := Rect2(size*Vector2(0.048,0.073),size*Vector2(0.904,0.854))
	var map_frame := Rect2(outer.position+Vector2(21,112),outer.size-Vector2(42,160))
	draw_rect(Rect2(Vector2.ZERO,size),Color("#101818e6"))
	draw_rect(outer,BLACK)
	draw_rect(outer,Color("#7f8872"),false,1.2)
	draw_string(c_font,outer.position+Vector2(20,36),"实际通行图   /   %s   /   #%d" % [String(s.label),_ui_seed],HORIZONTAL_ALIGNMENT_LEFT,-1,24,PAPER)
	draw_line(outer.position+Vector2(20,49),outer.position+Vector2(outer.size.x-20,49),Color("#525e51"),1.0)
	var tabs := ""
	for i in sections.size():
		tabs += ("  [ %s ]" if idx==i else "     %s") % String(sections[i].label)
	draw_string(c_font,outer.position+Vector2(20,78),tabs,HORIZONTAL_ALIGNMENT_LEFT,outer.size.x-40,16,ROUTE_INK)
	_draw_chart(self,s,map_frame,false)
	draw_string(c_font,outer.end-Vector2(outer.size.x-20,16),"金菱 首领门   /   青菱 区域门   /   橙圈 精英场   /   白点 当前位置     ·     Tab 换图层   /   M 关闭",HORIZONTAL_ALIGNMENT_LEFT,-1,15,LIGHT)

func _input(event: InputEvent) -> void:
	if atlas and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_TAB:
		cycle_layer(-1 if event.shift_pressed else 1)
		get_viewport().set_input_as_handled()
