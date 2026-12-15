extends Control

const BINDINGS := preload("res://scripts/settings/controls.gd")
const ICONS := preload("res://scripts/hd2d/rune_icons.gd")
## Both the arena and the campaign use the same compact, read-only battle view.
const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
const QUALITY := preload("res://scripts/upgrade/skill_quality_visual.gd")
const LIGHT := preload("res://ui/combat/apothecary_light.gd")
const FLASK := preload("res://ui/combat/resonance_flask.gd")
const GLYPHS := preload("res://art/ui/combat/apothecary/glyphs.svg")
const VIAL := preload("res://art/ui/combat/apothecary/focus_vial.png")
const STREAM := preload("res://ui/combat/resonance_stream.gdshader")
const TRACE := preload("res://art/vfx/eleven/sheets/star_trace.png")
const RUNE_GLYPHS := RUNES.GENERAL + RUNES.SPECIAL
const STEP := 57.0
const ORB := 5
const ROW_Y := 250.0
const GOLD := Color("#ffdfa0")
const INK := Color("#f8eaca")
const DARK := Color("#171915")
const BRASS := Color("#c29e60")
const FLUID := [Color("#ae3516"),Color("#028e80"),Color("#4478cb"),Color("#8b51cf")]

var hovered_slot := -1
var hovered_rune := -1
var tip := PanelContainer.new()
var tip_title := Label.new()
var tip_body := Label.new()
var _status := Label.new()
var _detail := Label.new()
var _dots := Control.new()
var _world
var _battle
var _ids: Array = []
var _streams: Array[ColorRect] = []
var _bottle_hits: Array[Control] = []
var _rune_hits: Array[Control] = []
var _orb_hit: Control
var _pulses := PackedFloat32Array([0,0,0,0,0])
var _cooldowns := PackedFloat32Array([0,0,0,0,0])
var _last_beat := -1
var _flash := 0.0
var _clock := 0.0
var _hover_age := 0.0
var _charge := 0.0
var _recipe := {}
var _icons_cache: Array[AtlasTexture] = []
var _tiers := RegEx.new()
var _first_x := 0.0
var _orb_x := 0.0
var _window := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_tiers.compile(r"([0-9.]+)／([0-9.]+)／([0-9.]+)")
	var cell := GLYPHS.get_width() / 12.0
	for i in 48 + RUNE_GLYPHS.size():
		var frame := AtlasTexture.new()
		frame.atlas = GLYPHS
		frame.region = Rect2((i % 12)*cell, floori(i / 12.0)*cell,cell,cell)
		frame.filter_clip = true
		_icons_cache.append(frame)
	for i in ORB:
		var flow := ColorRect.new()
		flow.name = "Stream%d" % i
		flow.show_behind_parent = true
		flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flow.material = ShaderMaterial.new()
		flow.material.shader = STREAM
		flow.material.set_shader_parameter("beam",TRACE)
		flow.material.set_shader_parameter("lane",float(i))
		flow.hide()
		add_child(flow)
		_streams.append(flow)
		_bottle_hits.append(_hit("BottleHit%d"%i, i, -1))
		for j in 5:
			_rune_hits.append(_hit("RuneHit%d_%d"%[i,j], i, j))
	_orb_hit = _hit("OrbHit", ORB, -1)
	_create_tip()
	visibility_changed.connect(_on_visibility)
	_layout()

func _hit(id: String, slot: int, rune: int) -> Control:
	var area := Control.new()
	area.name = id
	area.mouse_filter = Control.MOUSE_FILTER_PASS
	area.mouse_entered.connect(_point.bind(slot,rune))
	area.hide()
	add_child(area)
	return area

func _place(node: Control, bounds: Rect2) -> void:
	node.position = bounds.position
	node.size = bounds.size

func _layout() -> void:
	# Keep the *visible* group centered. Only the full bottle has a caption.
	var n := _ids.size()
	_first_x = 330.0 - (STEP * (n-1) + 77.0) * 0.5 - (21.5 if n==5 else 0.0)
	_orb_x = _first_x + STEP * (n-1) + 77.0
	if n==0:
		_first_x = 271.0
		_orb_x = 388.0
	for i in ORB:
		_bottle_hits[i].visible = i < n
		_place(_bottle_hits[i],bottle_rect(i))
		for j in 5:
			_place(_rune_hits[5*i+j],rune_rect(i,j))
		var flow := _streams[i]
		flow.size = Vector2(STEP if i<4 else 77,32)
		flow.position = _center(i) - Vector2(0,16)
		flow.material.set_shader_parameter("source_tint",segment_color(i))
	_place(_orb_hit,orb_rect())
	_orb_hit.show()
	_dots.queue_redraw()

func button_left() -> float:
	return _first_x - 132.0

func button_right() -> float:
	return _orb_x + (142.0 if _ids.size()==5 else 61.0)

func _center(i: int) -> Vector2:
	return Vector2(_orb_x if i==ORB else _first_x+i*STEP,ROW_Y)

func _focus(i: int) -> Vector2:
	if i==ORB:
		return _center(i)-Vector2(0,124)
	# Keep the last rune clear of the glass stopper, even on a one-skill bar.
	return _center(i)-Vector2(0,153 if i==_ids.size()-1 else 138)

func bottle_rect(i: int) -> Rect2:
	return Rect2(_center(i)-Vector2(28,25),Vector2(56,54))

func rune_rect(i: int, j: int) -> Rect2:
	var slot := j-2
	return Rect2(_focus(i)+Vector2(slot*32-16,72.0-1.45*slot*slot),Vector2(32,32))

func orb_rect() -> Rect2:
	return Rect2(_center(ORB)-Vector2(35,46),Vector2(70,82))

func segment_color(i: int) -> Color:
	if i < 0 or i >= _ids.size():
		return Color.TRANSPARENT
	return SKILLS.COLORS.get(SKILLS.family(str(_ids[i])),Color.TRANSPARENT)

func _point(slot: int, rune: int) -> void:
	if hovered_slot==slot and hovered_rune==rune:
		return
	if hovered_slot != slot:
		_hover_age = 0.0
		for i in _rune_hits.size():
			_rune_hits[i].visible = slot >= 0 and slot < _ids.size() and floori(i / 5.0) == slot
	hovered_slot = slot
	hovered_rune = rune
	_update_tip()
	queue_redraw()

func _input(event: InputEvent) -> void:
	if not event is InputEventMouseMotion or hovered_slot<0 or not is_visible_in_tree():
		return
	# A contiguous hover corridor connects the small icon, five runes and card.
	# Check sockets first so a diagonal trip across the bottle never closes it.
	var p := make_canvas_position_local(event.position)
	if hovered_slot<ORB:
		for j in 5:
			if rune_rect(hovered_slot,j).has_point(p):
				_point(hovered_slot,j)
				return
	for i in _ids.size():
		if bottle_rect(i).has_point(p):
			_point(i,-1)
			return
	if orb_rect().has_point(p):
		_point(ORB,-1)
		return
	var pos := _focus(hovered_slot)
	var bridge := Rect2(pos-Vector2(94,92),Vector2(188,ROW_Y-pos.y+70))
	if (hovered_slot!=ORB or not _recipe.is_empty()) and bridge.has_point(p):
		_point(hovered_slot,-1)
	elif tip.visible and tip.get_rect().grow(14).has_point(p):
		return
	else:
		_point(-1,-1)

func _on_visibility() -> void:
	if not is_visible_in_tree():
		_point(-1,-1)

func _benefit(host: String) -> void:
	var slot := _ids.find(host)
	if slot>=0:
		_pulses[slot] = 0.42

func refresh(field, battle, delta: float) -> void:
	if not is_node_ready() or battle == null:
		return
	_world = field
	var changed: bool = _battle != battle
	if changed:
		if _battle != null and _battle.skill_benefited.is_connected(_benefit):
			_battle.skill_benefited.disconnect(_benefit)
		_battle = battle
		battle.skill_benefited.connect(_benefit)
		_last_beat = battle.beat
		_flash = 0.0
		_pulses.fill(0)
		_cooldowns.fill(0)
	var order: Array = battle.active
	if changed or order != _ids:
		if changed or _ids.size()!=order.size():
			_point(-1,-1)
		_ids = order.duplicate()
		_layout()
	_clock = fmod(_clock+maxf(delta,0.0),600.0)
	_hover_age += delta
	_flash = maxf(0.0,_flash-delta)
	if _last_beat != battle.beat:
		_last_beat = battle.beat
		_flash = 0.48
	_window = battle.window_left>0.0
	_recipe = {}
	_charge = 0.0
	if _ids.size()==5:
		_recipe = battle.last if _window or battle.impact_time_left>0 else battle.recipe
		_charge = clampf(battle.window_left/battle.WINDOW if _window else battle.elapsed/battle.PERIOD,0.0,1.0)
	for i in _ids.size():
		_pulses[i] = maxf(0.0,_pulses[i]-delta)
		var remaining := 0.0
		if is_instance_valid(_world.alchemy_system):
			var runtime: SkillRuntime = _world.alchemy_system.skills.runtime_for(_ids[i])
			if runtime and runtime.cooldown_total>0.0:
				remaining = clampf(runtime.cooldown_left/runtime.cooldown_total,0.0,1.0)
		if remaining>_cooldowns[i]+0.25 and not changed:
			_pulses[i] = 0.26
		_cooldowns[i] = remaining
	for flow in _streams:
		flow.visible = not _recipe.is_empty()
		if flow.visible:
			var mat: ShaderMaterial = flow.material
			mat.set_shader_parameter("clock",battle.PERIOD+battle.WINDOW-battle.window_left if _window else battle.elapsed)
			mat.set_shader_parameter("charge",_charge)
			mat.set_shader_parameter("highlight",_flash/0.48)
	_update_tip()
	queue_redraw()

func _owner(id: String) -> String:
	return _battle.runes.borrowed_owner if id==_battle.runes.borrowed_skill and not id.is_empty() else id

func _equipped(id: String, j: int) -> Dictionary:
	var slots: Array = _battle.runes.slots.get(_owner(id),[])
	if j>=slots.size():
		return {}
	return _battle.runes.instances.get(slots[j],{})

func _level_description(rune: String, level: int) -> String:
	if rune=="gild":
		var extras := ["1 金和 1 经验","1 金和 2 经验","2 金和 2 经验"]
		return "本招击杀额外掉落%s。" % extras[clampi(level-1,0,2)]
	var description := str(RUNES.DESCRIPTIONS.get(rune,""))
	var found := _tiers.search(description)
	if found:
		description = description.replace(found.get_string(),found.get_string(clampi(level,1,3)))
	return description

func _create_tip() -> void:
	tip.name = "RackTooltip"
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip.z_index = 2
	var box := StyleBoxFlat.new()
	box.bg_color = Color("#14221ffb")
	box.border_color = BRASS
	box.set_border_width_all(1)
	box.set_corner_radius_all(8)
	box.corner_detail = 1
	box.shadow_color = Color("#0a16169a")
	box.shadow_size = 9
	box.content_margin_left = 17
	box.content_margin_right = 17
	box.content_margin_top = 13
	box.content_margin_bottom = 14
	tip.add_theme_stylebox_override("panel",box)
	tip.draw.connect(_draw_tip_trim)
	add_child(tip)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation",6)
	tip.add_child(col)
	for row: Array in [[tip_title,_status],[ _detail,_dots]]:
		var line := HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(line)
		for node: Control in row:
			node.mouse_filter = Control.MOUSE_FILTER_IGNORE
			line.add_child(node)
		row[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dots.custom_minimum_size.x = 81
	_dots.draw.connect(_draw_elements)
	var rule := ColorRect.new()
	rule.color = Color("#967442")
	rule.custom_minimum_size.y = 1
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(rule)
	col.add_child(tip_body)
	tip_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_body.custom_minimum_size.x = 284
	for label: Label in [tip_title,tip_body,_status,_detail]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size",21 if label==tip_title else (15 if label==tip_body else 14))
		label.add_theme_color_override("font_color",INK if label==tip_body else GOLD)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tip.hide()

func _draw_tip_trim() -> void:
	var s := tip.size
	var accent := _detail.get_theme_color("font_color")
	tip.draw_rect(Rect2(Vector2(4,4),s-Vector2(8,8)),Color("#99815a55"),false,1.0)
	tip.draw_line(Vector2(s.x*.28,1),Vector2(s.x*.72,1),accent,1.3,true)
	LIGHT.diamond(tip,Vector2(s.x*.5,1),3.6,accent)
	for x in [7.0,s.x-7]:
		for y in [7.0,s.y-7]:
			LIGHT.diamond(tip,Vector2(x,y),1.7,GOLD)

func _draw_elements() -> void:
	for i in _ids.size():
		LIGHT.diamond(_dots,Vector2(14+i*15,_dots.size.y*.5),4,segment_color(i))

func _time_label() -> String:
	if _window:
		return "强化 %.1f 秒" % _battle.window_left
	if _battle.impact_time_left>0.0:
		return "已发动"
	var left: float = _battle.PERIOD-_battle.elapsed
	if left<=0.0:
		return "已就绪"
	return ("蓄势 " if not _battle.windup_visual.is_empty() else "蓄能 ") + "%.1f 秒"%left

func _reaction_text() -> String:
	if _recipe.kind != "star_2111":
		return _recipe.description
	var senders := PackedStringArray()
	var receivers := PackedStringArray()
	for id in _recipe.members:
		if SKILLS.family(id)==_recipe.family:
			senders.append(SKILLS.title(id))
		elif _battle.REACTIONS.capable(id,"damage") or _battle.REACTIONS.capable(id,"heal") or _battle.REACTIONS.capable(id,"shield"):
			receivers.append(SKILLS.title(id))
	if receivers.is_empty():
		return "两招组可储存溢伤，当前三个单招均无法取用。"
	return "%s击杀时，储存 %d%% 溢伤供%s取用。" % ["或".join(senders),roundi(_battle.EFFECTS.EMBER_SHARE*100),"、".join(receivers)]

func _update_tip() -> void:
	if hovered_slot<0 or _battle==null or not is_visible_in_tree():
		tip.hide()
		return
	var heading := ""
	var body := ""
	var detail := ""
	var state := ""
	var tint := GOLD
	var orb := hovered_slot==ORB
	if orb:
		if _recipe.is_empty():
			heading = "空瓶"
			detail = "出战技能 %d / 5"%_ids.size()
			body = "携带五个技能出战后，瓶中才会产生炼金共鸣。"
		else:
			heading = str(_recipe.label)
			detail = SKILLS.FAMILY_NAMES[_recipe.family]+"共鸣"
			tint = SKILLS.COLORS[_recipe.family].lightened(0.21)
			state = _time_label()
			body = _reaction_text()
	else:
		var id := str(_ids[hovered_slot])
		var owner := _owner(id)
		var slots: Array = _battle.runes.slots.get(owner,[])
		var host := SKILLS.title(id)
		tint = segment_color(hovered_slot).lightened(0.22)
		if hovered_rune>=0:
			var item := _equipped(id,hovered_rune)
			detail = "%s · 符文位 %d / 5" % [host,hovered_rune+1]
			if item.is_empty():
				heading = "空符文位"
				body = "按 %s 查看可装备的符文。" % BINDINGS.label("alchemy")
			else:
				var rune := str(item.rune)
				heading = "%s %s" % [RUNES.NAMES[rune],["Ⅰ","Ⅱ","Ⅲ"][clampi(item.level-1,0,2)]]
				body = "%s\n%s · 已装 %d / 5" % [_level_description(rune,item.level),SKILLS.title(owner),slots.size()-slots.count("")]
				if owner!=id:
					body += "\n当前催化技能%s此符文。" % ("借用" if RUNES.supports(id,rune) else "无法触发")
		else:
			heading = host
			detail = "%s · %s　符文 %d / 5" % [SKILLS.FAMILY_NAMES[SKILLS.family(id)],QUALITY.MARKS[SKILLS.quality(id)].label,slots.size()-slots.count("")]
			if hovered_slot==4:
				detail += " · 可催化"
			body = SKILLS.TUNING[id].description
			if owner!=id:
				body += "\n临时催化 · 借用%s的相容符文" % SKILLS.title(owner)
			if is_instance_valid(_world.alchemy_system):
				var manager = _world.alchemy_system.skills
				var runtime: SkillRuntime = manager.runtime_for(id)
				if runtime:
					state = "冷却 %.1f 秒" % runtime.cooldown_left if runtime.cooldown_left>0 else "已就绪"
				var status: String = manager.quality_status(id,false)
				if not status.is_empty():
					body += "\n"+status
	if tip_title.text!=heading or tip_body.text!=body or _detail.text!=detail:
		tip_title.text = heading
		tip_body.text = body
		_detail.text = detail
		_detail.add_theme_color_override("font_color",tint)
		_dots.visible = orb and not _recipe.is_empty()
		tip.reset_size()
		tip.queue_redraw()
	_status.text = state
	tip.show()
	var pos := _focus(hovered_slot)
	var inverse := get_global_transform_with_canvas().affine_inverse()
	var bounds := get_viewport_rect()
	var origin := inverse*bounds.position+Vector2(8,8)
	var end := inverse*bounds.end-tip.size-Vector2(8,8)
	var left := pos.x-tip.size.x-92
	var right := pos.x+92
	var start := left if (orb or pos.x>370) and left>=origin.x else right
	if start>end.x and left>=origin.x:
		start = left
	tip.position = Vector2(clampf(start,origin.x,maxf(origin.x,end.x)),maxf(origin.y,pos.y-minf(82,tip.size.y*0.5)))

func _glyph(i: int) -> Texture2D:
	var id: String = _ids[i]
	var original := _icons_cache[FLASK.ROWS.find(SKILLS.family(id))*12+SKILLS.recipe_index(id)-1]
	return ICONS.host_texture(StringName(id), original)

func _mini(i: int) -> void:
	var p := _center(i)
	var family := FLASK.ROWS.find(SKILLS.family(_ids[i]))
	var hot := hovered_slot==i
	var ready := _cooldowns[i]<=0.0
	var tint: Color = FLASK.RIM[family]
	LIGHT.halo(self,p,36,Color("#081412d0"))
	if hot or ready or _pulses[i]>0:
		LIGHT.halo(self,p,35,Color(tint,0.56 if ready else 0.28))
	draw_circle(p,23,DARK,true,-1,true)
	draw_circle(p,21.3,Color("#14212b"),true,-1,true)
	draw_arc(p,21.2,0,TAU,56,Color("#ba8b56"),1.8,true)
	draw_arc(p,21.2,-2.66,-0.56,24,Color("#ffdead"),1.45,true)
	draw_arc(p,18.9,0,TAU,52,Color("#795d3d"),1.0,true)
	# Only the liquid level represents cooldown. The brass rim stays fixed.
	const R := 18.3
	var fill := 1.0-_cooldowns[i]
	if fill >= 0.998:
		draw_circle(p,R,FLUID[family],true,-1,true)
		LIGHT.halo(self,p+Vector2(0,4),R,Color(tint,0.67))
	elif fill>0.01:
		var a := asin(1.0-2.0*fill)
		var surface := PackedVector2Array()
		for k in 41:
			surface.append(p+Vector2.from_angle(lerpf(a,PI-a,k/40.0))*R)
		draw_colored_polygon(surface,FLUID[family])
		draw_line(surface[0],surface[-1],FLASK.GLASS[family],2.0,true)
		draw_line(surface[0],surface[-1],Color("#fff9ce"),0.8,true)
	var half := Vector2.ONE * (16.0 if ICONS.DIRECTION.enabled() else 14.0)
	draw_texture_rect(_glyph(i),Rect2(p-half,half*2),false)
	draw_arc(p,16,-2.74,-2.12,10,Color("#fffde8bd"),1.4,true)
	if hot:
		draw_arc(p,23.4,0,TAU,56,GOLD,1.3,true)
	if ready:
		LIGHT.halo(self,p+Vector2(14,-15),10,Color("#ffeb8eae"))
		LIGHT.star(self,p+Vector2(14,-15),4.7+0.8*sin(_clock*4+i),Color("#fffbd4"))
	if _pulses[i]>0:
		LIGHT.star(self,p,18,Color(INK,minf(1.0,_pulses[i]*3.8)))
	for j in 5:
		var point := p+Vector2((j-2)*6.5,26.6-absf(j-2)*.9)
		LIGHT.diamond(self,point,2.75,DARK)
		LIGHT.diamond(self,point,1.9,Color("#8e805e") if _equipped(_ids[i],j).is_empty() else FLASK.GLASS[family])

func _vial(i: int, amount: float, wobble: float) -> void:
	var family := FLASK.ROWS.find(SKILLS.family(_ids[i]))
	var tint: Color = FLASK.RIM[family]
	var center := _center(i).lerp(_focus(i),amount)-Vector2(0,wobble*6.4)
	var zoom := .28+.72*amount+.05*wobble
	draw_set_transform(center,-.09*wobble,Vector2.ONE*zoom)
	LIGHT.halo(self,Vector2(0,16),93,Color("#0d191b9b"))
	LIGHT.halo(self,Vector2(0,22),77,Color(tint,.44+.08*sin(_clock*4)))
	var bottom := PackedVector2Array([Vector2(51,46),Vector2(49,52),Vector2(40,56),Vector2(-40,56),Vector2(-49,52),Vector2(-51,46)])
	var hollow := PackedVector2Array([Vector2(-11,-24),Vector2(-11,-43),Vector2(11,-43),Vector2(11,-24)])
	hollow.append_array(bottom)
	draw_colored_polygon(hollow,Color("#15222ceb"))
	var fill := 1.0-_cooldowns[i]
	if fill>0.015:
		var level := 54.0-77.0*fill
		var wave := PackedVector2Array()
		var ripple := 4.0*fill*(1.0-fill)
		var width := minf(50.0,11.0+(level+24.0)*.56)
		for k in 33:
			var x := width*(k/16.0-1.0)
			var offset := (sin(x*.113+_clock*2.75)*(1.0+absf(wobble)*3)+x*(.012*sin(_clock*2.26)+wobble*.18))
			wave.append(Vector2(x,level+ripple*offset))
		var liquid := wave.duplicate()
		for pt in bottom:
			if pt.y > level+1.0:
				liquid.append(pt)
		draw_colored_polygon(liquid,FLUID[family])
		draw_polyline(wave,FLASK.GLASS[family],2.4,true)
		draw_polyline(wave,INK,.9,true)
		for j in 13:
			var t := fposmod(_clock*(.24+.05*(j%4))+.377*j,1.0)
			var y := lerpf(50.0,level+2,t)
			var p := Vector2(sin(4.66*j+t*2)*(8.0+(y+24)*.45),y)
			draw_circle(p,1.05+.66*(j%3),Color(FLASK.GLASS[family],.86*sin(t*PI)),false,.9,true)
		LIGHT.halo(self,Vector2(0,32),33,Color(tint,.36*fill))
	draw_texture_rect(VIAL,Rect2(-57.6,-64,115.2,128),false)
	if fill>=1.0:
		LIGHT.star(self,Vector2(26,-4),7.8+sin(_clock*5),INK)
		for j in 5:
			var t := fposmod(_clock*.43+j*.24,1)
			var p := Vector2((-1 if j%2==0 else 1)*(44+cos(j*145)*10+t*8),60-t*86)
			LIGHT.star(self,p,2.5,Color(FLASK.GLASS[family],sin(PI*t)*.78))
	var pulse := sin(clampf((_hover_age-.14)/.50,0.0,1.0)*PI)
	var icon := Vector2(0,26)
	var rot := 0.0
	match family:
		0: LIGHT.halo(self,icon,32,Color(Color("#fff39b"),pulse*.75))
		1: icon += Vector2(sin(_clock*2),1.2*sin(_clock*3))
		2: rot = pulse*.31
		3: icon += Vector2(5,-5)*pulse
	var side := 44.0+5.0*pulse
	draw_set_transform(center+icon.rotated(-.09*wobble)*zoom,rot-.09*wobble,Vector2.ONE*zoom)
	draw_texture_rect(_glyph(i),Rect2(-Vector2.ONE*side*.5,Vector2.ONE*side),false)
	draw_set_transform(Vector2.ZERO)
	if amount>.65:
		_runes(i)

func _runes(i: int) -> void:
	var line := PackedVector2Array()
	for j in 5:
		line.append(rune_rect(i,j).get_center())
	draw_polyline(line,DARK,5,true)
	draw_polyline(line,BRASS,1.6,true)
	for j in 5:
		var pos := line[j]
		var hot := j==hovered_rune
		var radius := 15.5 if hot else 14.0
		var item := _equipped(_ids[i],j)
		if hot:
			LIGHT.halo(self,pos,26,Color(segment_color(i),.78))
			LIGHT.star(self,pos-Vector2(0,17),3.5,INK)
		draw_circle(pos,radius+1.4,DARK,true,-1,true)
		draw_circle(pos,radius,segment_color(i).darkened(.49) if hot else Color("#182521"),true,-1,true)
		draw_arc(pos,radius,0,TAU,36,GOLD if hot else BRASS,1.5 if hot else 1.0,true)
		if item.is_empty():
			LIGHT.diamond(self,pos,2.3,Color("#98855f"))
		else:
			var at := RUNE_GLYPHS.find(str(item.rune))
			var glyph := ICONS.texture(StringName(item.rune), _icons_cache[48+at] if at>=0 else null)
			if glyph:
				var tint := Color.WHITE if RUNES.supports(_ids[i],item.rune) else Color("#aaa39a85")
				draw_texture_rect(glyph,Rect2(pos-Vector2(10,11),Vector2(20,20)),false,tint)
			for k in int(item.level):
				LIGHT.diamond(self,pos+Vector2((k-(item.level-1)*.5)*4.5,11.5),1.75,GOLD)

func _draw() -> void:
	if not _battle:
		return
	for i in _ids.size():
		_mini(i)
	var orb := _center(ORB)
	FLASK.paint(self,orb,1.0,_recipe,_charge,_window,_flash,_clock,false,hovered_slot==ORB)
	if not _recipe.is_empty():
		_text_line(orb+Vector2(39,-4),_recipe.label,16,INK)
		_text_line(orb+Vector2(39,17),_time_label(),14,GOLD)
	elif _ids.is_empty():
		var slots: Array = _battle.runes.slots.get("magic_bolt",[])
		_text_line(Vector2(_first_x-18,ROW_Y-4),"魔法弹",16,INK)
		_text_line(Vector2(_first_x-18,ROW_Y+16),"符文 %d/%d"%[slots.size()-slots.count(""),slots.size()],13,GOLD)
	if hovered_slot<0:
		return
	var t := clampf(_hover_age/.17,0.0,1.0)
	var amt: float = 1.0-pow(1.0-t,3)
	var age := maxf(0,_hover_age-.06)
	var lift := sin(age*18.0)*exp(-age*5.0)
	tip.modulate.a = smoothstep(.35,1.0,amt)
	if hovered_slot==ORB:
		if not _recipe.is_empty():
			var point := orb.lerp(_focus(ORB),amt)-Vector2(0,8*lift)
			FLASK.paint(self,point,1+1.04*amt+.07*lift,_recipe,_charge,_window,_flash,_clock,true,true)
	else:
		_vial(hovered_slot,amt,lift)

func _text_line(at: Vector2, text: String, font_size: int, tint: Color) -> void:
	var font := get_theme_default_font()
	draw_string_outline(font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,4,Color("#201e18"))
	draw_string(font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,tint)
