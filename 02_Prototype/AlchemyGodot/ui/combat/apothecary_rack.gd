extends Control
## Five carried reagents and their shared reaction. Combat owns all cooldowns,
## recipe changes and rune instances. This view only owns motion and hover.
const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
const QUALITY := preload("res://scripts/upgrade/skill_quality_visual.gd")
const REACTIONS := preload("res://scripts/run/quality_reactions.gd")
const ART := "res://art/ui/combat/apothecary/"
const RAIL := preload(ART + "rail.png")
const SPHERE := preload(ART + "orb.png")
const GLYPHS := preload(ART + "glyphs.svg")
const VIALS := {
	"star":preload(ART + "star.png"), "tide":preload(ART + "tide.png"),
	"crystal":preload(ART + "crystal.png"), "aether":preload(ART + "aether.png")
}
const LIQUID := preload("res://ui/combat/vial_liquid.gdshader")
const STREAM := preload("res://ui/combat/resonance_stream.gdshader")
const GLASS := preload("res://ui/combat/resonance_glass.gdshader")
const TRACE := preload("res://art/vfx/eleven/sheets/star_trace.png")
const FAMILIES := ["star", "tide", "crystal", "aether"]
const RUNE_GLYPHS := ["split","quick","film","gather","concentrate","slowfield","stride","link","extract","overflow",
		"burst","bounce","pierce","reversal","follow","decoy","focus","pin","store","trap","reserve_damage",
		"gild","damage_up","area_up","heal_up","control_time","cast_range","zone_time","push_distance","shot_speed"]
# Six distinct emblems per family, indexed by the existing six combat recipes.
const SEALS := [[11,6,3,0,8,4],[23,21,19,12,14,22],[35,31,28,34,33,32],[47,38,41,42,45,44]]
const CELL := 32
const XS := [72.0,173.0,274.0,375.0,476.0,600.0]
const OFFSET_X := [-24.0,0.0,24.0,-12.0,12.0]
const ORB_POS := Vector2(600,51)
const BRASS := Color("#bd9b68")
const INK := Color("#f2e7cf")

var hovered_slot := -1
var hovered_rune := -1
var tip := PanelContainer.new()
var tip_title := Label.new()
var tip_body := Label.new()
var _world
var _battle
var _ids: Array = []
var _vials: Array[TextureRect] = []
var _icons: Array[TextureRect] = []
var _streams: Array[ColorRect] = []
var _bottle_hits: Array[Control] = []
var _grows := PackedFloat32Array([0,0,0,0,0])
var _swings := PackedFloat32Array([0,0,0,0,0])
var _speeds := PackedFloat32Array([0,0,0,0,0])
var _pulses := PackedFloat32Array([0,0,0,0,0])
var _cooldowns := PackedFloat32Array([0,0,0,0,0])
var _orb := TextureRect.new()
var _seal := TextureRect.new()
var _orb_mat := ShaderMaterial.new()
var _last_beat := -1
var _flash := 0.0
var _clock := 0.0
var _flow_clock := 0.0
var _charge := 0.0
var _active_count := 0
var _recipe := {}
var _preview_recipe := {}
var _icons_cache: Array[AtlasTexture] = []
var _tiers := RegEx.new()
var _pointer_epoch := 0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tiers.compile(r"([0-9.]+)／([0-9.]+)／([0-9.]+)")
	for i in 78:
		var frame := AtlasTexture.new()
		frame.atlas = GLYPHS
		frame.region = Rect2((i % 12)*CELL, floori(i / 12.0)*CELL,CELL,CELL)
		frame.filter_clip = true
		_icons_cache.append(frame)
	for i in 5:
		var flow := ColorRect.new()
		flow.name = "Stream%d" % i
		flow.position = Vector2(XS[i],37)
		flow.size = Vector2(XS[i+1]-XS[i],32)
		flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flow.material = _material(STREAM)
		flow.material.set_shader_parameter("beam",TRACE)
		flow.material.set_shader_parameter("lane",float(i))
		flow.hide()
		add_child(flow)
		_streams.append(flow)
	for i in 5:
		var vial := _quad()
		vial.name = "Vial%d" % i
		vial.material = _material(LIQUID)
		add_child(vial)
		_vials.append(vial)
		var icon := _quad()
		vial.add_child(icon)
		_icons.append(icon)
		_bottle_hits.append(_hit("BottleHit%d" % i,bottle_rect(i),i,-1))
		for j in 5:
			_hit("RuneHit%d_%d" % [i,j],rune_rect(i,j),i,j)
	_orb_mat.shader = GLASS
	_orb.material = _orb_mat
	_orb.texture = SPHERE
	_orb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_orb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_orb.position = ORB_POS-Vector2(37,37)
	_orb.size = Vector2(74,74)
	add_child(_orb)
	_seal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_seal.size = Vector2(42,42)
	_seal.position = Vector2(16,16)
	_orb.add_child(_seal)
	_hit("OrbHit",orb_rect(),5,-1)
	_create_tip()
	visibility_changed.connect(_on_visibility)

func _material(shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat

func _quad() -> TextureRect:
	var image := TextureRect.new()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return image

func bottle_rect(i: int) -> Rect2:
	var lift := _grows[i]
	return Rect2(Vector2(XS[i]-32.0-7.0*lift,9.0-38.0*lift),Vector2(64.0+14.0*lift,88.0+38.0*lift))

func rune_rect(i: int, j: int) -> Rect2:
	return Rect2(Vector2(XS[i]+OFFSET_X[j]-12.0,97 if j<3 else 119),Vector2(24,22))

func orb_rect() -> Rect2:
	return Rect2(ORB_POS-Vector2(45,45),Vector2(90,132))

func segment_color(i: int) -> Color:
	if i < 0 or i >= _ids.size():
		return Color.TRANSPARENT
	return SKILLS.COLORS.get(SKILLS.family(str(_ids[i])),Color.TRANSPARENT)

func _hit(id: String, rect: Rect2, slot: int, rune: int) -> Control:
	var area := Control.new()
	area.name = id
	area.position = rect.position
	area.size = rect.size
	area.mouse_filter = Control.MOUSE_FILTER_PASS
	area.mouse_entered.connect(_point.bind(slot,rune))
	area.mouse_exited.connect(_leave.bind(slot,rune))
	add_child(area)
	return area

func _create_tip() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color("#302922fa")
	box.border_color = BRASS
	box.set_border_width_all(1)
	box.set_corner_radius_all(5)
	box.shadow_size = 3
	box.content_margin_left = 13
	box.content_margin_right = 13
	box.content_margin_top = 8
	box.content_margin_bottom = 9
	tip.add_theme_stylebox_override("panel",box)
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip.z_index = 1
	tip.name = "RackTooltip"
	add_child(tip)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip.add_child(col)
	for label in [tip_title,tip_body]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = 270
		col.add_child(label)
	tip_title.add_theme_font_size_override("font_size",18)
	tip_title.add_theme_color_override("font_color",Color("#ffe5ae"))
	tip_body.add_theme_font_size_override("font_size",14)
	tip_body.add_theme_color_override("font_color",INK)
	tip.hide()

func _point(slot: int, rune: int) -> void:
	_pointer_epoch += 1
	if slot != hovered_slot and slot>=0 and slot<5 and slot<_ids.size():
		_speeds[slot] = 2.3
	hovered_slot = slot
	hovered_rune = rune
	_update_tip()
	queue_redraw()

func _leave(slot: int, rune: int) -> void:
	if hovered_slot == slot and hovered_rune == rune:
		_clear_hover.call_deferred(_pointer_epoch)

func _clear_hover(epoch: int) -> void:
	if epoch != _pointer_epoch:
		return
	hovered_slot = -1
	hovered_rune = -1
	tip.hide()
	queue_redraw()

func _on_visibility() -> void:
	if not is_visible_in_tree():
		_pointer_epoch += 1
		_clear_hover(_pointer_epoch)

func _benefit(host: String) -> void:
	var slot := _ids.find(host)
	if slot>=0:
		_pulses[slot] = 0.42

func refresh(field, battle, delta: float) -> void:
	if not is_node_ready() or battle == null:
		return
	_world = field
	if _battle != battle:
		if _battle != null and _battle.skill_benefited.is_connected(_benefit):
			_battle.skill_benefited.disconnect(_benefit)
		_battle = battle
		battle.skill_benefited.connect(_benefit)
		_last_beat = battle.beat
		_flash = 0.0
		_pulses.fill(0.0)
		_cooldowns.fill(0.0)
	var order: Array = battle.slot_order()
	if order != _ids:
		_ids = order
		_preview_recipe = REACTIONS.preview(_ids)
	_active_count = battle.active.size()
	_clock = fmod(_clock+maxf(delta,0.0),600.0)
	_flash = maxf(0.0,_flash-delta)
	if _last_beat != battle.beat:
		_last_beat = battle.beat
		_flash = 0.48
	var window: bool = battle.window_left>0.0
	# Twelve transits over the real 20 s charge. The last reaches the orb on
	# release; paused combat and a held charge cannot continue emitting packets.
	_flow_clock = battle.PERIOD+battle.WINDOW-battle.window_left if window else float(battle.elapsed)
	_recipe = battle.last if window else (battle.recipe if _active_count==5 else _preview_recipe)
	_charge = clampf(battle.window_left/battle.WINDOW if window else battle.elapsed/battle.PERIOD,0.0,1.0)
	for i in 5:
		_update_vial(i,delta)
	for i in 5:
		_update_stream(i)
	_update_orb()
	_update_tip()
	queue_redraw()

func _update_vial(i: int, delta: float) -> void:
	var id := str(_ids[i]) if i<_ids.size() else ""
	var active := i<_active_count
	var selected := i==hovered_slot and not id.is_empty()
	_grows[i] = move_toward(_grows[i],1.0 if selected else 0.0,delta*6.5)
	# Exact underdamped response keeps the bottle stable after large frame gaps.
	var dt := minf(delta,0.2)
	var a := _swings[i]
	var b := (_speeds[i]+6.0*a)/14.0
	var phase := dt*14.0
	var envelope := exp(-6.0*dt)
	_swings[i] = envelope*(a*cos(phase)+b*sin(phase))
	_speeds[i] = envelope*14.0*(-a*sin(phase)+b*cos(phase))-6.0*_swings[i]
	var h := 74.0+33.0*_grows[i]
	var vial := _vials[i]
	var family := SKILLS.family(id)
	vial.texture = VIALS.get(family,VIALS.star)
	vial.size = Vector2(h*0.75,h)
	vial.pivot_offset = Vector2(vial.size.x*0.5,h)
	vial.position = Vector2(XS[i],84.0-5.0*_grows[i])-vial.pivot_offset
	vial.rotation = _swings[i]
	vial.modulate.a = 1.0 if active else (0.65 if not id.is_empty() else 0.44)
	var mat: ShaderMaterial = vial.material
	mat.set_shader_parameter("clock",_clock+i*0.82)
	mat.set_shader_parameter("swing",_swings[i])
	mat.set_shader_parameter("focus",_grows[i])
	mat.set_shader_parameter("filled",0.0 if id.is_empty() else 1.0)
	mat.set_shader_parameter("available",1.0 if active else 0.0)
	var icon := _icons[i]
	icon.visible = not id.is_empty()
	if icon.visible:
		icon.texture = _icons_cache[FAMILIES.find(family)*12+SKILLS.recipe_index(id)-1]
		icon.size = Vector2.ONE*(30+14*_grows[i])
		icon.position = Vector2(vial.size.x*0.5,h*0.77)-icon.size*0.5
	var hit := bottle_rect(i)
	_bottle_hits[i].position = hit.position
	_bottle_hits[i].size = hit.size
	_pulses[i] = maxf(0.0,_pulses[i]-delta)
	var remaining := 0.0
	if active and is_instance_valid(_world.alchemy_system):
		var runtime: SkillRuntime = _world.alchemy_system.skills.runtime_for(id)
		if runtime and runtime.cooldown_total>0.0:
			remaining = clampf(runtime.cooldown_left/runtime.cooldown_total,0.0,1.0)
	if remaining>_cooldowns[i]+0.25:
		_pulses[i] = 0.26
	_cooldowns[i] = remaining

func _update_stream(i: int) -> void:
	var flow := _streams[i]
	flow.visible = i<_active_count and (i+1<_active_count or i==4 and _active_count==5)
	if not flow.visible:
		return
	var mat: ShaderMaterial = flow.material
	mat.set_shader_parameter("source_tint",segment_color(i))
	mat.set_shader_parameter("clock",_flow_clock)
	mat.set_shader_parameter("charge",_charge)
	mat.set_shader_parameter("highlight",_flash/0.48)
	mat.set_shader_parameter("lift",7.0*_grows[i])
	mat.set_shader_parameter("right_lift",7.0*_grows[i+1] if i<4 else 0.0)

func _update_orb() -> void:
	var family := str(_recipe.get("family",""))
	var shape := str(_recipe.get("shape",""))
	var index := FAMILIES.find(family)
	var original := family=="star" and shape=="2111"
	_orb_mat.set_shader_parameter("family",SKILLS.COLORS.get(family,BRASS))
	_orb_mat.set_shader_parameter("full",1.0 if _active_count==5 else 0.0)
	var arrival := smoothstep(0.87,1.0,fposmod(_flow_clock*0.60,1.0))
	_orb_mat.set_shader_parameter("energized",maxf(_flash/0.48,arrival*(0.17+0.24*_charge)))
	_orb_mat.set_shader_parameter("original_seal",1.0 if original else 0.0)
	_seal.visible = index>=0 and not original
	if _seal.visible:
		_seal.texture = _icons_cache[SEALS[index][REACTIONS.SHAPES.find(shape)]]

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

func _update_tip() -> void:
	if hovered_slot<0 or _battle==null or not is_visible_in_tree():
		tip.hide()
		return
	var heading := ""
	var body := ""
	if hovered_slot==5:
		heading = str(_recipe.get("label","炼金共鸣"))
		if _active_count<5:
			body = "已启用 %d / 5。五槽齐备后开始充能。" % _active_count
			if not _recipe.is_empty():
				body += "\n"+str(_recipe.description)
		else:
			body = "%s\n%s" % [_recipe.description, _recipe.details]
			body += "\n强化剩余 %.1f 秒" % _battle.window_left if _battle.window_left>0.0 else "\n距发动 %.1f 秒" % (_battle.PERIOD-_battle.elapsed)
	elif hovered_slot>=_ids.size():
		heading = "空药瓶"
		body = "此槽未携带技能。"
	else:
		var id := str(_ids[hovered_slot])
		var owner := _owner(id)
		var slots: Array = _battle.runes.slots.get(owner,[])
		if hovered_rune>=0:
			var item := _equipped(id,hovered_rune)
			if item.is_empty():
				heading = "空符文位"
				body = "%s · 符文位 %d / 5" % [SKILLS.title(id),hovered_rune+1]
			else:
				var rune := str(item.rune)
				heading = "%s　%s" % [RUNES.NAMES[rune],["Ⅰ","Ⅱ","Ⅲ"][clampi(item.level-1,0,2)]]
				body = "%s\n%s · 已装 %d / 5" % [_level_description(rune,item.level),SKILLS.title(owner),slots.size()-slots.count("")]
				if owner!=id:
					body += "\n当前催化技能%s此符文。" % ("借用" if RUNES.supports(id,rune) else "无法触发")
		else:
			var quality: Dictionary = QUALITY.MARKS[SKILLS.quality(id)]
			heading = "%s　·　%s" % [SKILLS.title(id),quality.label]
			body = "%s%s\n%s" % [SKILLS.FAMILY_NAMES[SKILLS.family(id)],
					" · 主属性" if hovered_slot==0 else (" · 可催化" if hovered_slot==4 else ""),
					SKILLS.TUNING[id].description]
			if owner!=id:
				body += "\n临时催化 · 借用%s的相容符文" % SKILLS.title(owner)
			if hovered_slot<_active_count and is_instance_valid(_world.alchemy_system):
				var status: String = _world.alchemy_system.skills.quality_status(id,false)
				if not status.is_empty():
					body += "\n"+status
		if hovered_slot>=_active_count:
			body += "\n角色 %d 级启用。" % hovered_slot
	if tip_title.text!=heading or tip_body.text!=body:
		tip_title.text = heading
		tip_body.text = body
		tip.reset_size()
	tip.show()
	var anchor: float = XS[hovered_slot]
	var canvas := get_global_transform_with_canvas()
	var inverse := canvas.affine_inverse()
	var viewport_box := get_viewport_rect()
	var left := (inverse*viewport_box.position).x+8.0
	var right := (inverse*viewport_box.end).x-tip.size.x-8.0
	tip.position = Vector2(clampf(anchor-tip.size.x*0.5,left,maxf(left,right)),
			maxf((inverse*viewport_box.position).y+4.0,-26.0-tip.size.y))

func _draw() -> void:
	if not _battle:
		return
	var orb_family := str(_recipe.get("family",""))
	var orb_color: Color = SKILLS.COLORS.get(orb_family,BRASS)
	for i in 6:
		var x: float = XS[i]
		var corners := PackedVector2Array([Vector2(x-36,88),Vector2(x+36,88),Vector2(x+39,110),
				Vector2(x+29,122),Vector2(x+11,136),Vector2(x,140),Vector2(x-14,136),Vector2(x-31,122),Vector2(x-39,110)])
		draw_colored_polygon(corners,Color("#443022"))
		corners.append(corners[0])
		draw_polyline(corners,Color("#7c6041"),1.5,true)
	draw_texture_rect(RAIL,Rect2(8,77,645,21),false)
	for i in 5:
		var x: float = XS[i]
		var id := str(_ids[i]) if i<_ids.size() else ""
		var active := i<_active_count
		var rim: Color = QUALITY.MARKS[SKILLS.quality(id)].edge if not id.is_empty() else Color("#675b49")
		draw_line(Vector2(x-25,87),Vector2(x+25,87),Color("#3a2c22"),4)
		draw_line(Vector2(x-25,87),Vector2(x+25,87),rim if active else rim.darkened(0.4),1.6)
		if active:
			var glow := Color(segment_color(i),0.12+0.8*minf(_pulses[i]*3.85,1.0))
			draw_line(Vector2(x-24,90),Vector2(x-24+48*(1-_cooldowns[i]),90),glow,2.4)
		for j in 5:
			var p := rune_rect(i,j).get_center()
			var selected := hovered_slot==i and hovered_rune==j
			var item := _equipped(id,j)
			var edge := Color("#f1d293") if selected else (Color("#a58b64") if active else Color("#70624b"))
			draw_circle(p,11.0,Color("#211c15"),true,-1,true)
			draw_circle(p,9.8,Color("#403a2b") if item.is_empty() else Color("#35362c"),true,-1,true)
			draw_arc(p,10,0,TAU,32,edge,1.6 if selected else 1.0,true)
			if item.is_empty():
				draw_circle(p,1.6,Color("#9f8e70") if active else Color("#6c604e"))
			else:
				var at := RUNE_GLYPHS.find(str(item.rune))
				if at>=0:
					var tint := Color.WHITE if active and RUNES.supports(id,item.rune) else Color("#aaa39a85")
					draw_texture_rect(_icons_cache[48+at],Rect2(p-Vector2(10,10),Vector2(20,20)),false,tint)
			if selected:
				draw_arc(p,12,0,TAU,32,Color("#fada96"),1.0,true)
		if not id.is_empty() and not active:
			_text_line(Vector2(x,96),"%d级" % i,11,INK)
	var orb_r := 40.5
	draw_circle(ORB_POS,orb_r+2.3,Color("#382e23"),true,-1,true)
	draw_arc(ORB_POS,orb_r,0,TAU,75,Color("#967950"),1.0,true)
	if _active_count==5 and _charge>0:
		draw_arc(ORB_POS,orb_r,-PI/2,-PI/2+TAU*_charge,75,orb_color.lightened(0.25),2.8,true)
	if _flash>0.0:
		draw_arc(ORB_POS,42.0+4.0*(1.0-_flash/0.48),0,TAU,80,Color(orb_color,_flash/0.48),2.0,true)
	var orb_name := str(_recipe.get("label","炼金共鸣"))
	_text_line(Vector2(600,115),orb_name,14,INK)
	var sub := "充能 %d%%" % roundi(_charge*100.0)
	if _active_count<5:
		sub = "%d / 5 已启用" % _active_count
	elif _battle.window_left>0.0:
		sub = "强化 %.1f 秒" % _battle.window_left
	_text_line(Vector2(600,133),sub,11,Color("#dfc8a1"))

func _text_line(center_baseline: Vector2, text: String, font_size: int, tint: Color) -> void:
	var at := center_baseline-Vector2(50,0)
	var font := get_theme_default_font()
	draw_string_outline(font,at,text,HORIZONTAL_ALIGNMENT_CENTER,100,font_size,3,Color("#2a2119"))
	draw_string(font,at,text,HORIZONTAL_ALIGNMENT_CENTER,100,font_size,tint)
