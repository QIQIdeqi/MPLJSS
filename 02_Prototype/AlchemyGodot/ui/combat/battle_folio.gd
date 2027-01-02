extends Control
## Information layer only. Native controls in the adjoining column own focus and input.
const F := preload("res://scripts/hd2d/folio.gd")
const SPELL := preload("res://scripts/hd2d/spell_icons.gd")
const RUNES := preload("res://scripts/hd2d/rune_icons.gd")
const PAGE := preload("res://scripts/hd2d/regions/entry_folio.gd")
const SK := SPELL.CATALOG
const BASE := Vector2(1280,720)
var field
var mode := ""
var critical := Vector2i(-1,-1)


func refresh_critical() -> void:
	var value := Vector2i(roundi(field.critical_chance()*100),roundi(field.critical_multiplier()*100))
	if value != critical:
		critical = value
		queue_redraw()

func present(source, kind: String) -> void:
	field = source
	mode = kind
	if kind == "pause":
		refresh_critical()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func _text(s: String, x: float, y: float, w: float, px := 18, tone := F.PAPER, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var font := F.display_font() if px >= 21 else get_theme_default_font()
	draw_string(font,Vector2(x,y + px * 0.35),s,align,w,px,tone)


func _draw() -> void:
	if not is_instance_valid(field) or mode.is_empty():
		return
	var k := minf(size.x/BASE.x,size.y/BASE.y)
	draw_set_transform((size-BASE*k)*0.5,0,Vector2.ONE*k)
	var paused := mode == "pause"
	_text("暂停" if paused else "炼金共鸣",44,40,400,26,F.PAPER,HORIZONTAL_ALIGNMENT_LEFT)
	F.rule(self,Vector2(44,73),Vector2(1236,73))
	var border := 433.0 if paused else 672.0
	F.rule(self,Vector2(border,132),Vector2(border,590))
	F.diamond(self,Vector2(border,352),6,F.BRASS)
	F.diamond(self,Vector2(border,352),4,F.DEEP)
	var build = field.get("quality_battle")
	var order: Array = build.slot_order() if build else []
	if paused:
		_pause_side(build,order)
	elif build:
		_wheel(build,order)
	F.keys(self,["鼠标|选择","Esc|继续战斗" if paused else "Esc|关闭"],BASE)
	draw_set_transform(Vector2.ZERO)


func _pause_side(build, order: Array) -> void:
	F.diamond(self,Vector2(228,196),9,F.BRASS)
	F.diamond(self,Vector2(228,196),6,F.DEEP)
	PAGE.rule(self,Vector2(102,196),Vector2(208,196))
	PAGE.rule(self,Vector2(248,196),Vector2(354,196))
	var x := 111.0
	for pair in [["@movement","移动"],["@dodge","闪避"]]:
		x += F.INPUT.draw(self,Vector2(x,492),pair[0])+8
		_text(pair[1],x,492,43,15,F.PAPER,HORIZONTAL_ALIGNMENT_LEFT)
		x += 53
	var caption := "战斗"
	if field.get("level_catalog"):
		var def = field.level_catalog.find_level(field.level_id)
		if def:
			caption = String(def.display_name)
	var parts := caption.split(" · ",false,1)
	if parts.size() > 1:
		_text(parts[0],493,146,690,17,F.HONEY,HORIZONTAL_ALIGNMENT_LEFT)
	_text(parts[-1],493,195,690,35,F.PAPER,HORIZONTAL_ALIGNMENT_LEFT)
	PAGE.rule(self,Vector2(492,236),Vector2(1184,236))
	var seconds := int(field.run_time)
	var metrics := ["%02d:%02d" % [floori(seconds / 60.0),seconds%60],str(field.kills),str(field.coins)]
	for i in 3:
		var at := 493 + i * 244
		_text(["探索时间","击败敌人","本局金币"][i],at,272,190,17,F.MUTED,HORIZONTAL_ALIGNMENT_LEFT)
		_text(metrics[i],at,315,190,30,F.HONEY,HORIZONTAL_ALIGNMENT_LEFT)
		if i > 0:
			PAGE.rule(self,Vector2(at-42,267),Vector2(at-42,326))
	PAGE.rule(self,Vector2(492,352),Vector2(1184,352))
	for i in 2:
		var at := 493 + i*378
		_text(["暴击率","暴击伤害"][i],at,385,140,17,F.MUTED,HORIZONTAL_ALIGNMENT_LEFT)
		_text("%d%%" % critical[i],at,385,256 + i*54,22,F.HONEY,HORIZONTAL_ALIGNMENT_RIGHT)
	F.diamond(self,Vector2(498,447),6,F.GOLD)
	_text("已装备技能",514,447,200,20,F.GOLD,HORIZONTAL_ALIGNMENT_LEFT)
	var info := "未形成共鸣"
	if build and not build.recipe.is_empty():
		info = build.CATALOG.FAMILY_NAMES[build.recipe.family] + "共鸣　" + str(build.recipe.label)
	var end := 1184.0 - get_theme_default_font().get_string_size(info,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
	if end > 658:
		PAGE.rule(self,Vector2(632,447),Vector2(end-18,447))
	_text(info,640,447,544,16,F.PAPER,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 5:
		var p := Vector2(551+i*143,521)
		var key := str(order[i]) if i < order.size() else ""
		if order.is_empty() and i == 0:
			key = "magic_bolt"
		if key.is_empty():
			draw_circle(p,40,F.DEEP)
			draw_arc(p,40,0,TAU,64,Color(F.BRASS,0.38),1.1,true)
			F.diamond(self,p,5,F.LINE)
		else:
			_glyph(key,p,88)
			_text(_name_of(key),p.x-71,588,142,18,SPELL.family_ink(key))


func _name_of(key: String) -> String:
	return "魔法弹" if key == "magic_bolt" else SK.title(key)


func _glyph(key: String, p: Vector2, extent: int) -> void:
	if key != "magic_bolt":
		SPELL.draw_seal(self,key,p,extent)
		return
	var mark := RUNES.host_texture(key)
	extent = mini(extent,56)
	if mark:
		draw_texture_rect(mark,Rect2(p-Vector2.ONE*extent*0.5,Vector2.ONE*extent),false)


func _wheel(build, order: Array) -> void:
	var center := Vector2(353,347)
	var points := PackedVector2Array()
	for i in 5:
		points.append(center+Vector2.UP.rotated(TAU*i/5)*203)
	draw_arc(center,203,0,TAU,150,Color("#bc965854"),1.2,true)
	for i in 5:
		draw_line(points[i],points[(i+2)%5],Color("#bc965894"),1,true)
		draw_line(points[i],center,Color("#bc965860"),1,true)
	for i in 5:
		var key := str(order[i]) if i < order.size() else ""
		var p := points[i]
		var tone: Color = SPELL.family_ink(key) if not key.is_empty() else F.EDGE
		draw_circle(p,42,F.DEEP)
		draw_arc(p,42,0,TAU,64,tone,1.5,true)
		draw_arc(p,46,-2.72,-0.43,30,tone,1.5,true)
		if key.is_empty():
			F.diamond(self,p,5,F.LINE)
		else:
			_glyph(key,p,86)
			_text(_name_of(key),p.x-75,p.y+61,150,16,tone)
	var active: bool = not build.recipe.is_empty()
	F.medallion(self,center,77,F.GOLD if active else F.LINE,active)
	if order.is_empty():
		_glyph("magic_bolt",center+Vector2.UP*16,56)
		_text("魔法弹",center.x-70,center.y+31,140,18,F.GOLD)
	else:
		var caption := str(build.recipe.label) if active else "%d / 5" % order.size()
		_text(caption,center.x-75,center.y-11,150,20,F.GOLD)
		_text("共鸣中" if build.window_left > 0 else "蓄能" if active else "已装备",center.x-70,center.y+21,140,15,F.MUTED)
	if active:
		var live: bool = build.window_left > 0
		var now: float = build.window_left if live else build.elapsed
		var total: float = build.WINDOW if live else build.PERIOD
		var amount := clampf(now/total,0.0,1.0)
		if amount>0.0:
			draw_arc(center,89,-PI/2,TAU*amount-PI/2,92,F.MINT,3,true)
		_text(("剩余 " if live else "蓄能 ")+"%.1f / %d 秒" % [now,total],120,618,466,17,F.MINT)
