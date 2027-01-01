extends "res://scripts/alchemy/workshop_canvas.gd"
## The dial, sockets and trim come from the sixth workshop sketch. All item art,
## labels and rates are bound to the active save and the current recipe preview.
const WHITE := Color("#fff7eb")
const BRASS := Color("#ab8f65")
const AMBER := Color("#ffda86")
const AQUA := Color("#92f7eb")
const QUIET := Color("#c4b9ae")
const BASE := Color("#17141c")
const LEFT := HORIZONTAL_ALIGNMENT_LEFT
const RIGHT := HORIZONTAL_ALIGNMENT_RIGHT
const DIAL := Vector2(720,363)
const TRAYS := [Vector2(541,466),Vector2(899,466),Vector2(720,156)]

func _ready() -> void:
	super()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

func _piece(src: Rect2, point: Vector2, scale_factor := 0.9) -> void:
	var extent := src.size * scale_factor
	draw_texture_rect_region(WHEEL,Rect2(point - extent*0.5,extent),src)

func _bar(y: float, x := 1080, end := 1395) -> void:
	draw_line(Vector2(x,y),Vector2(end,y),Color(BRASS,.46),1.0,true)
	for edge in [x,end]:
		diamond(Vector2(edge,y),2.3,BRASS)

func _focus(button: Button) -> bool:
	return not button.disabled and (button.is_hovered() or (button.has_focus() and not get_viewport().gui_is_dragging()))

func _trim() -> void:
	draw_line(Vector2(38,73),Vector2(1402,73),Color(BRASS,.36),1.0,true)
	var x := 813 if ui.potion_mode else 627
	light(Vector2(x,67),110,GOLD,.18,.49)
	draw_line(Vector2(x-77,73),Vector2(x+77,73),AMBER,1.6,true)
	diamond(Vector2(x,73),4.6,AMBER)
	draw_line(Vector2(720,32),Vector2(720,53),Color(BRASS,.68),1.0,true)
	diamond(Vector2(720,42),3,GOLD)
	for at in [395,1045]:
		for dir in [-1,1]:
			draw_line(Vector2(at,409+dir*16),Vector2(at,409+dir*323),Color(BRASS,.43),1.0,true)
		var p := Vector2(at,409)
		diamond(p,8,BRASS)
		diamond(p,6,BASE)
		diamond(p,3,AMBER)

func _token(id: String, pos: Vector2, count: int, picked: bool, hot: bool, matchable: bool = false, enabled: bool = true, modifier: bool = false) -> void:
	var accent := AMBER if modifier else AQUA
	var rad := 35 if modifier else 32
	var active := hot or picked
	draw_circle(pos,rad,BASE)
	if active or matchable:
		light(pos,rad+14,accent,.24 if active else .10)
		for angle in [0.0,PI]:
			draw_arc(pos,rad+4,angle+.3,angle+PI-.3,30,accent if active else GOLD,1.4,true)
	if active:
		diamond(pos+Vector2.UP*(rad+3),3.8,accent)
	draw_arc(pos,rad,0,TAU,54,accent if active else (GOLD if matchable else Color(BRASS,.58)),1.1,true)
	var p := pos + Vector2.UP*(4 if hot else 1)
	if modifier:
		potion_vial(id,p,57 if hot else 51,1 if enabled else .52)
	else:
		material(id,p,52 if hot else 44,1 if enabled else .41)
	if picked:
		var check := pos - Vector2(22,22)
		draw_circle(check,9,BASE)
		draw_circle(check,8,accent)
		draw_polyline(PackedVector2Array([check+Vector2(-4,0),check+Vector2(-1,3),check+Vector2(4,-3)]),BASE,2.2,true)
	_badge(pos+Vector2(22,23),str(count),accent if active else BRASS)

func _badge(pos: Vector2, txt: String, line: Color) -> void:
	var width := maxf(27,txt.length()*8+10)
	var r := Rect2(pos.x-width*.5,pos.y-10,width,20)
	draw_rect(r,BASE)
	draw_rect(r,line,false,1.0,true)
	label(txt,pos,14,WHITE,HORIZONTAL_ALIGNMENT_CENTER,true)

func _materials() -> void:
	var count := 0
	var partial: bool = not ui.pairing.is_empty() and ui.selected_tray < 0
	for id: String in ui.material_rows:
		var b: Button = ui.material_rows[id].button
		if not b.visible:
			continue
		count += 1
		var on: bool = id in ui.selected_materials
		var eligible: bool = partial and ui.pairing.any(func(d): return d.id == id)
		_token(id,b.get_rect().get_center(),ui.profile.material_count(id),on,_focus(b),eligible,not partial or on or eligible)
	if count == 0:
		label("素材库空空的",Vector2(199,314),19,WHITE)
		label("去格雷弗德外围打怪或采集吧",Vector2(199,350),16,QUIET)
	elif partial and ui.bag_hint.text.is_empty():
		label("可搭配材料已点亮",Vector2(355,133),15,QUIET,RIGHT)
	_bar(527,44,355)
	label("变剂",Vector2(44,570),21,WHITE,LEFT,true)
	label("可选",Vector2(356,571),16,QUIET,RIGHT)
	for id: String in FORGE.POTIONS:
		var b: Button = ui.potion_buttons[id]
		var p := Vector2(b.get_rect().get_center().x,644)
		var picked: bool = id == ui.brew_potion
		_token(id,p,ui.modifier_stock[id],picked,_focus(b),false,not b.disabled,true)
		label(FORGE.POTIONS[id],p+Vector2.DOWN*67,16,AMBER if picked else (QUIET if b.disabled else WHITE))

func _formulas() -> void:
	var plan: Dictionary = ui.forecast
	var i := 0
	for id: String in MAT.MANOR:
		var p := Vector2(84+113*i,214)
		var active: bool = plan.unlocked and id in [plan.main,plan.aux]
		_token(id,p,ui.profile.material_count(id),active,false)
		label(MAT.name_of(id),p+Vector2.DOWN*60,16,WHITE if active else QUIET)
		i += 1
	_bar(324,44,355)
	label("药剂配方",Vector2(44,370),21,WHITE,LEFT,true)
	label("持有",Vector2(355,370),16,QUIET,RIGHT)
	for kind: String in ui.formula_buttons:
		var b: Button = ui.formula_buttons[kind]
		var y := b.get_rect().get_center().y
		var selected: bool = ui.formula_kind == kind
		var r: Dictionary = ui.formula_previews[kind]
		if _focus(b) or selected:
			_highlight(b.get_rect())
		potion_vial(kind,Vector2(72,y),54,1 if r.unlocked else .48)
		label(FORGE.POTIONS[kind],Vector2(120,y-15),19,AMBER if selected else WHITE,LEFT,true)
		label("× %d" % r.stock,Vector2(355,y-15),17,GOLD,RIGHT)
		var pair := "%s ＋ %s" % [MAT.name_of(r.main),MAT.name_of(r.aux)] if r.unlocked else "击败庄园主解锁"
		label(pair,Vector2(120,y+16),15,QUIET,LEFT)

func _highlight(r: Rect2) -> void:
	draw_rect(r,Color("#dfae5621"))
	draw_rect(Rect2(r.position,Vector2(3,r.size.y)),AMBER)

func _wheel() -> void:
	var potion: bool = ui.potion_mode
	var pre: Dictionary = ui.forecast
	var skill: String = ui.selected_skill
	var known: bool = not skill.is_empty() and ui.profile.has_crafted_skill(skill)
	var family := FORGE.FAMILY_NAMES.keys().find(SKILLS.family(skill)) if known else 0
	var index := 5 if potion else (0 if skill.is_empty() else family+1)
	_piece(Rect2(720 if potion else 0,0,720,720),DIAL)
	for i in (2 if potion else 3):
		var id: String
		if potion:
			id = (pre.main if i==0 else pre.aux) if pre.unlocked else ""
		else:
			id = ui.selected_materials[i] if i<2 else ui.brew_potion
		_socket(i,id)
	_piece(Rect2(index*238,930,238,238),DIAL)
	var title := "待炼制"
	if potion:
		title = FORGE.POTIONS[ui.formula_kind]
		potion_vial(ui.formula_kind,DIAL+Vector2.UP*17,86)
	elif known:
		title = SKILLS.title(skill)
		flask(skill,DIAL+Vector2.UP*16,104)
	elif not skill.is_empty():
		title = "尚未炼成"
		label("?",DIAL+Vector2.UP*17,80,AMBER,HORIZONTAL_ALIGNMENT_CENTER,true)
	label(title,DIAL+Vector2.DOWN*48,18 if not known and not potion else (21 if title.length()>3 else 24),SOFT if index == 0 else WHITE,HORIZONTAL_ALIGNMENT_CENTER,true)

func _socket(i: int,id: String) -> void:
	var p: Vector2 = TRAYS[i]
	var b: Button = ui.potion_buttons[""] if i==2 else ui.slot_buttons[i]
	var hot: bool = not ui.potion_mode and (b.is_hovered() or i == ui.selected_tray)
	var accent := AMBER if i==2 else AQUA
	var filled := not id.is_empty()
	var state := (3 if i == 2 else 0) + (0 if not filled else (2 if hot else 1))
	if filled and not ui.potion_mode:
		var ray := (p-DIAL).normalized()
		draw_line(DIAL+ray*99,p-ray*55,accent,1.55,true)
		diamond(DIAL+ray*130,4.1,accent)
	if hot and not filled:
		draw_arc(p,68,0,TAU,76,accent,1.5,true)
	_piece(Rect2(state*210,720,210,210),p)
	var caption := "变剂 · 可选" if i == 2 else "放入材料"
	if filled:
		if i == 2:
			potion_vial(id,p+Vector2.UP*2,64)
			caption = FORGE.POTIONS[id]
		else:
			if ui.potion_mode or not ui.pot.arriving(i):
				material(id,p+Vector2.UP*2,64)
			caption = MAT.name_of(id)
		if hot:
			caption = "取下变剂" if i == 2 else ("更换材料" if get_viewport().gui_is_dragging() else "取回材料")
		_badge(p+Vector2(36,34),"×%d" % ui.batch_count,SOFT)
	elif ui.potion_mode:
		caption = "等待解锁"
	draw_rect(Rect2(p.x-58,p.y+60,116,30),Color(BASE,.84))
	label(caption,p+Vector2.DOWN*75,18,accent if hot else (WHITE if filled else SOFT),HORIZONTAL_ALIGNMENT_CENTER,true)

func _suggestions() -> void:
	_bar(173)
	if ui.pairing.is_empty():
		var titles := ["选取材料","搭配炼金","添加变剂"]
		var hints := ["从左侧选择第一份材料。","再选一份亮起的材料，预览技能。","想改变技能时，可在顶部加入变剂。"]
		for i in 3:
			var p := Vector2(1091,236+i*131)
			if i < 2:
				draw_line(p+Vector2.DOWN*20,p+Vector2.DOWN*111,Color(BRASS,.60))
			diamond(p,9,BRASS)
			diamond(p,7,BASE)
			diamond(p,4,AMBER if i==0 else BRASS)
			label(titles[i],p+Vector2(27,0),19,AMBER if i==0 else WHITE,LEFT,true)
			label(hints[i],p+Vector2(27,38),15,QUIET,LEFT)
		return
	label("%d 种搭配" % ui.pairing.size(),Vector2(1395,134),16,GOLD,RIGHT)
	for i in ui.pairing.size():
		var pair: Dictionary = ui.pairing[i]
		var b: Button = ui.pair_buttons[i]
		var y := b.get_rect().get_center().y
		var have: bool = ui.profile.material_count(pair.id)>0
		if _focus(b):
			_highlight(b.get_rect())
		label(SKILLS.title(pair.skill) if pair.known else "？？？",Vector2(1080,y-12),18,WHITE,LEFT,true)
		label("搭配" + MAT.name_of(pair.id),Vector2(1080,y+14),15,QUIET,LEFT)
		label("%d%%" % pair.rate if have else "寻材 ›",Vector2(1395,y),17,GOLD if have else SOFT,RIGHT,true)

func _usage() -> void:
	var pre: Dictionary = ui.forecast
	var potion: bool = ui.potion_mode
	_bar(280)
	label("本次用量",Vector2(1080,319),19,WHITE,LEFT,true)
	label("消耗 / 持有",Vector2(1395,319),15,QUIET,RIGHT)
	if potion and not pre.unlocked:
		label("击败庄园主，取得配方与专属素材。",Vector2(1080,404),16,SOFT,LEFT)
		return
	for i in 2:
		var id: String = pre.main if i == 0 else pre.aux
		var y := 387 + i*68
		var cost: int = ui.batch_count * ui._units(id)
		var count: int = ui.profile.material_count(id)
		material(id,Vector2(1100,y),42)
		label(MAT.name_of(id),Vector2(1134,y),18,WHITE,LEFT)
		label("%d / %d" % [cost,count],Vector2(1395,y),17 if count < 100000 else 14,AMBER if cost<=count else ui.WARN,RIGHT,true)
	if potion:
		label("药剂",Vector2(1395,134),16,GOLD,RIGHT)
	else:
		if ui.profile.has_crafted_skill(ui.selected_skill):
			label(FORGE.FAMILY_NAMES[SKILLS.family(ui.selected_skill)],Vector2(1395,134),16,GOLD,RIGHT)
		_piece(Rect2(1190,1214,48,46),Vector2(1100,535))
		label("未添加变剂",Vector2(1134,535),17,QUIET,LEFT)

func _variants() -> void:
	var kind: String = ui.brew_potion
	potion_vial(kind,Vector2(1102,201),46)
	label(FORGE.POTIONS[kind],Vector2(1137,190),18,AMBER,LEFT,true)
	label(FORGE.POTION_HINT[kind],Vector2(1137,220),16,QUIET,LEFT)
	_bar(265)
	label("随机炼成其中一种",Vector2(1080,307),19,WHITE,LEFT,true)
	for i in 3:
		var row: Control = ui.modifier_info[i]
		var id: String = ui.forecast.options[i]
		var y := row.get_rect().get_center().y
		if row.visible:
			if row.get_rect().has_point(get_local_mouse_position()):
				_highlight(row.get_rect())
			flask(id,Vector2(1107,y),58)
			label(SKILLS.title(id),Vector2(1150,y-14),19,WHITE,LEFT,true)
			var description: String = SKILLS.definition(id).get("description","")
			label(description if description.length() <= 16 else description.left(15)+"…",Vector2(1150,y+15),15,QUIET,LEFT)
		else:
			draw_circle(Vector2(1107,y),21,BASE)
			label("?",Vector2(1107,y),24,GOLD)
			label("？？？",Vector2(1150,y),18,SOFT,LEFT)

func _info() -> void:
	var p: Dictionary = ui.forecast
	if ui.potion_mode:
		_usage()
	elif p.is_empty():
		if ui.selected_materials.has(""):
			_suggestions()
		else:
			_bar(280)
			label("点击材料槽取回，或拖入新材料。",Vector2(1080,334),16,SOFT,LEFT)
	elif ui.brew_potion.is_empty():
		_usage()
	else:
		_variants()
	_bar(615)
	var hint := "两种材料配对后显示"
	if ui.potion_mode:
		hint = "每炉炼成 1 瓶" if p.ready else ("缺少专属素材" if p.unlocked else "配方未解锁")
	elif not p.is_empty():
		if p.teaching:
			hint = "教学首炉必成"
		else:
			hint = "下一炉保底必成" if p.failures >= 3 else "连续失手 3 次后必成"
			for i in 3:
				var pos := Vector2(1346+21*i,707)
				diamond(pos,6,AMBER if i < p.failures else BRASS)
				if i >= p.failures:
					diamond(pos,4,BASE)
	label(hint,Vector2(1080,707),16,GOLD if p.get("teaching",false) else QUIET,LEFT)

func _controls() -> void:
	var brew: Button = ui.get_node("%Brew")
	var clear: Button = ui.get_node("%Clear")
	draw_rect(Rect2(640,616,160,35),Color("#0d0c12cf"))
	for x in [642,798]:
		draw_circle(Vector2(x,634),19,BASE)
		draw_arc(Vector2(x,634),19,0,TAU,44,BRASS,1.2,true)
	if clear.visible:
		_piece(Rect2(1140,1214,48,46),Vector2(578,634),1.06 if clear.is_hovered() else .90)
	draw_button(brew)
	var feedback: String = ui.feedback.text
	if ui.guide_toggle.visible and not feedback.is_empty():
		label(feedback,Vector2(720,746),15,AMBER)
	elif ui.potion_mode and ui.clock-ui.potion_made_at < 2.0:
		label(feedback,Vector2(720,746),15,AQUA)
	elif not feedback.is_empty() and ("失败" in feedback or "变化" in feedback or "不足" in feedback or "缺少" in feedback):
		label(feedback.left(48),Vector2(720,746),15,ui.WARN)
	elif not feedback.is_empty() and (ui.potion_mode or ui.brew_potion != ""):
		label(feedback.left(48),Vector2(720,746),15,AMBER)

func _keys() -> void:
	var drag: Variant = get_viewport().gui_get_drag_data()
	var keys := [["Esc","关闭工房"]]
	if drag is Dictionary:
		keys = [["Esc","取消拖动"],["L","拖至变剂槽后松开" if drag.has("workbench_modifier") else "拖至料槽后松开"]]
	else:
		if ui.forecast.get("ready",false):
			keys.append(["Enter","炼制药剂" if ui.potion_mode else "开始炼金"])
			if ui.forecast.max_batch > 1:
				keys.append(["− +","炉数"])
		keys.append(["Tab","切换页签"])
		if not ui.potion_mode:
			var take_back := false
			for i in ui.slot_buttons.size():
				if ui.selected_materials[i].is_empty():
					continue
				var tray: Button = ui.slot_buttons[i]
				if tray.has_focus():
					keys.append(["Del","取回选中槽"])
				if tray.is_hovered():
					take_back = true
			if ui.get_node("%Clear").visible:
				keys.append(["R","取回"])
			keys.append(["L","取回材料" if take_back else "选择 / 拖入"])
		else:
			keys.append(["L","选择配方"])
	var x := 1414.0
	for item in keys:
		var code: String = item[0]
		var desc: String = item[1]
		var mouse := code in ["L","R"]
		var w := 20 if mouse else (52 if code=="Enter" else 39)
		var len_text := get_theme_default_font().get_string_size(desc,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
		var width := w + len_text + 35
		x -= width
		draw_rect(Rect2(x,760,width,40),Color("#1b161eed"))
		for y in [760,800]:
			draw_line(Vector2(x,y),Vector2(x+width,y),Color(BRASS,.36))
		if mouse:
			_piece(Rect2(1080 if code=="L" else 1122,1168,42,46),Vector2(x+23,780))
		else:
			draw_rect(Rect2(x+13,770,w,21),Color("#f1cf91"))
			label(code,Vector2(x+13+w*.5,780),13,BASE,HORIZONTAL_ALIGNMENT_CENTER,true)
		label(desc,Vector2(x+21+w,780),16,WHITE,LEFT)
	for i in 15:
		draw_rect(Rect2(x-(i+1)*5,760,5,40),Color(BASE,(15-i)*.06))

func _trajectory() -> void:
	var drag: Variant = get_viewport().gui_get_drag_data()
	if not (drag is Dictionary):
		return
	var modifier: bool = drag.has("workbench_modifier")
	var id: String = drag.get("workbench_modifier",drag.get("workbench_material",""))
	var b: Button = ui.potion_buttons.get(id) if modifier else ui.material_rows.get(id,{}).get("button")
	if not b:
		return
	var src := b.get_rect().get_center()
	var dst := get_local_mouse_position()
	var mid := src.lerp(dst,.38) + Vector2.UP*126
	var accent := AMBER if modifier else AQUA
	for i in range(0,74,2):
		var k := i/74.0
		var at := src.lerp(mid,k).lerp(mid.lerp(dst,k),k)
		draw_circle(at,1.6,accent)
	light(dst,57,accent,.38)

func selection() -> void:
	if not ui or not ui.visible or not ui.profile:
		return
	time = ui.clock
	_trim()
	if ui.potion_mode:
		_formulas()
	else:
		_materials()
	_wheel()
	_info()
	_controls()
	_keys()
	_trajectory()
