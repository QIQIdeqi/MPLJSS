extends Control

## Only the campaign connects these signals. Practice retains inspect-only hover.
signal edit_requested(host: String)
signal reaction_requested

const SPELLS := preload("res://scripts/hd2d/spell_icons.gd")
const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
const RUNE_TEXT := preload("res://ui/combat/rune_text.gd")
const QUALITY := preload("res://scripts/upgrade/skill_quality_visual.gd")
const LIGHT := preload("res://ui/combat/apothecary_light.gd")
const FLASK := preload("res://ui/combat/resonance_flask.gd")
const VIAL := preload("res://ui/combat/apothecary_vial.gd")
const STREAM := preload("res://ui/combat/resonance_stream.gdshader")
const TRACE := preload("res://art/vfx/eleven/sheets/star_trace.png")
const STEP := 57.0
const ORB := 5
const BOLT := 6
const SOCKETS := RUNES.SOCKET_COUNT
const SOCKET_CENTER := (SOCKETS-1)*.5
const SOCKET_STEP := 36.0
const ROW_Y := 250.0
const GOLD := Color("#ffdfa0")
const INK := Color("#f8eaca")
const DARK := Color("#28160f")
const BRASS := Color("#c29e60")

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
var _caption_hit: Control
var _bolt_hit: Control
var _magnified_hit: Control
var _pulses := PackedFloat32Array([0,0,0,0,0])
var _cooldowns := PackedFloat32Array([0,0,0,0,0])
var _last_beat := -1
var _warned_beat := -1
var _chime: AudioStreamPlayer
var _flash := 0.0
var _clock := 0.0
var _hover_age := 0.0
var _charge := 0.0
var _recipe := {}
var _first_x := 0.0
var _orb_x := 0.0
var _window := false
var _pair:Dictionary={}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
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
		for j in SOCKETS:
			_rune_hits.append(_hit("RuneHit%d_%d"%[i,j], i, j))
	_orb_hit = _hit("OrbHit", ORB, -1)
	_caption_hit = _hit("CaptionHit", ORB, -1)
	_bolt_hit = _hit("BoltHit", BOLT, -1)
	_magnified_hit = _hit("MagnifiedHit", -1, -1)
	_create_tip()
	visibility_changed.connect(_on_visibility)
	_layout()

func _hit(id: String, slot: int, rune: int) -> Control:
	var area := Control.new()
	area.name = id
	area.mouse_filter = Control.MOUSE_FILTER_PASS
	if slot >= 0:
		area.mouse_entered.connect(_point.bind(slot,rune))
	if edit_requested.has_connections():
		area.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		area.gui_input.connect(_on_hit.bind(slot,area))
	area.hide()
	add_child(area)
	return area

func _on_hit(event: InputEvent, slot: int, area: Control) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT or not event.pressed:
		return
	if not area.is_visible_in_tree() or not is_instance_valid(_world) or _battle != _world.quality_battle:
		return
	if slot < 0:
		slot = hovered_slot
	area.accept_event()
	if slot == ORB:
		reaction_requested.emit()
	elif slot == BOLT and _ids.is_empty() and _battle.runes.ten_bolt_slots:
		edit_requested.emit("magic_bolt")
	elif slot >= 0 and slot < _ids.size() and _ids == _battle.active:
		edit_requested.emit(_ids[slot])

func _place(node: Control, bounds: Rect2) -> void:
	node.position = bounds.position
	node.size = bounds.size

func _layout() -> void:
	# Keep the *visible* group centered. Only the full bottle has a caption.
	var n := _ids.size()
	_first_x = 330.0 - (STEP * (n-1) + 77.0) * 0.5 - (21.5 if n==5 else 0.0)
	_orb_x = _first_x + STEP * (n-1) + 77.0
	if n==0:
		_first_x = 253.0
		_orb_x = 388.0
	_bolt_hit.visible = n==0
	_place(_bolt_hit,Rect2(_center(BOLT)-Vector2(28,25),Vector2(124,54)))
	for i in ORB:
		_bottle_hits[i].visible = i < n
		_place(_bottle_hits[i],bottle_rect(i))
		for j in SOCKETS:
			_place(_rune_hits[SOCKETS*i+j],rune_rect(i,j))
		var flow := _streams[i]
		flow.size = Vector2(STEP if i<4 else 77,32)
		flow.position = _center(i) - Vector2(0,16)
		flow.material.set_shader_parameter("source_tint",segment_color(i))
	_place(_orb_hit,orb_rect())
	_orb_hit.show()
	_caption_hit.visible = n == 5 and reaction_requested.has_connections()
	_place(_caption_hit, Rect2(_center(ORB)+Vector2(35,-42),Vector2(96,70)))
	_dots.queue_redraw()

func _center(i: int) -> Vector2:
	if i==BOLT:
		return Vector2(_first_x,ROW_Y)
	return Vector2(_orb_x if i==ORB else _first_x+i*STEP,ROW_Y)

func _focus(i: int) -> Vector2:
	if i==ORB:
		return _center(i)-Vector2(0,124)
	# Keep the last rune clear of the glass stopper, even on a one-skill bar.
	return _center(i)-Vector2(0,153 if i==_ids.size()-1 else 138)

func bottle_rect(i: int) -> Rect2:
	return Rect2(_center(i)-Vector2(28,25),Vector2(56,54))

func rune_rect(i: int, j: int) -> Rect2:
	if j<0 or j>=SOCKETS:
		return Rect2()
	var slot := j-SOCKET_CENTER
	var center := _focus(i)+Vector2(slot*SOCKET_STEP,88.0-2.0*slot*slot)
	var bounds := Vector2.ONE*SOCKET_STEP
	return Rect2(center-bounds*.5,bounds)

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
		_magnified_hit.hide()
		for i in _rune_hits.size():
			_rune_hits[i].visible = slot >= 0 and slot < _ids.size() and i>=slot*SOCKETS and i<(slot+1)*SOCKETS
	hovered_slot = slot
	hovered_rune = rune
	if _battle and not _minis.is_empty():
		_sync_minis()
	_update_tip()
	queue_redraw()

func _input(event: InputEvent) -> void:
	if not event is InputEventMouseMotion or hovered_slot<0 or not is_visible_in_tree():
		return
	# A contiguous hover corridor connects the small icon, runes and card.
	# Check sockets first so a diagonal trip across the bottle never closes it.
	var p := make_canvas_position_local(event.position)
	if _bolt_hit.visible and _bolt_hit.get_rect().has_point(p):
		_point(BOLT,-1)
		return
	if hovered_slot<ORB:
		for j in SOCKETS:
			if rune_rect(hovered_slot,j).has_point(p):
				_point(hovered_slot,j)
				return
	for i in _ids.size():
		if bottle_rect(i).has_point(p):
			_point(i,-1)
			return
	if orb_rect().has_point(p) or (_caption_hit.visible and _caption_hit.get_rect().has_point(p)):
		_point(ORB,-1)
		return
	var pos := _focus(hovered_slot)
	var bridge := Rect2(pos-Vector2(94,92),Vector2(188,ROW_Y-pos.y+70))
	if hovered_slot!=BOLT and (hovered_slot!=ORB or not _recipe.is_empty()) and bridge.has_point(p):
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

func _warn_strong() -> void:
	if _chime == null:
		_chime = AudioStreamPlayer.new()
		_chime.name = "StrongResonanceCue"
		_chime.bus = &"SFX"
		_chime.stream = preload("res://audio/S_BrewDone.wav")
		_chime.volume_db = -16.0
		add_child(_chime)
	_chime.pitch_scale = 1.12
	_chime.play()
	create_tween().tween_property(_chime,"pitch_scale",1.72,0.35)

func refresh(field, battle, delta: float) -> void:
	if not is_node_ready() or battle == null:
		return
	_world = field
	var changed: bool = _battle != battle
	if changed:
		if _battle != null and _battle.skill_benefited.is_connected(_benefit):
			_battle.skill_benefited.disconnect(_benefit)
		_battle = battle
		_pair.clear()
		battle.skill_benefited.connect(_benefit)
		_last_beat = battle.beat
		_warned_beat = -1
		if _chime != null:
			_chime.stop()
		_flash = 0.0
		_pulses.fill(0)
		_cooldowns.fill(0)
	var order: Array = battle.active
	var relayout := changed or order != _ids
	if relayout:
		if changed or _ids.size()!=order.size():
			_point(-1,-1)
		_ids = order.duplicate()
		_layout()
	_clock = fmod(_clock+maxf(delta,0.0),600.0)
	if not _pair.is_empty() and not get_tree().paused:
		_pair.age+=maxf(0.0,delta)
		if _pair.age>2.55: _pair.clear()
	_hover_age += delta
	if edit_requested.has_connections() and _hover_age>.12 and (hovered_slot>=0 and hovered_slot<_ids.size() or hovered_slot==ORB and _ids.size()==5):
		var pos := _focus(hovered_slot)
		_place(_magnified_hit, Rect2(pos-Vector2(58,70),Vector2(116,133)))
		_magnified_hit.show()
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
		if _recipe.get("strong",false) and battle.elapsed >= battle.PERIOD-FLASK.WARNING_SECONDS and _warned_beat != battle.beat:
			_warned_beat = battle.beat
			_warn_strong()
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
	_sync_minis(relayout)
	_update_tip()
	queue_redraw()

func _owner(id: String) -> String:
	return _battle.runes.borrowed_owner if id==_battle.runes.borrowed_skill and not id.is_empty() else id

func _equipped(id: String, j: int) -> Dictionary:
	var slots: Array = _battle.runes.slots.get(_owner(id),[])
	if j<0 or j>=slots.size():
		return {}
	return _battle.runes.instances.get(slots[j],{})

func _level_description(rune: String, level: int) -> String:
	return RUNE_TEXT.effect(rune,level)

func _create_tip() -> void:
	tip.name = "RackTooltip"
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip.z_index = 2
	tip.add_theme_stylebox_override("panel",LIGHT.tip_box())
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
	LIGHT.tip_trim(tip,Rect2(Vector2.ZERO,tip.size),_detail.get_theme_color("font_color"))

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
	var clickable := edit_requested.has_connections()
	if orb:
		if _recipe.is_empty():
			heading = "空瓶"
			detail = "出战技能 %d / 5"%_ids.size()
			body = "携带五个技能出战后，瓶中才会产生炼金共鸣。"
			if is_instance_valid(_world) and _world.get("trial_battle") and _world.save.has_section_key("trial","starter"):
				var pairs:=preload("res://scripts/trial_battle.gd").pair_summary(_ids)
				heading="双药 · "+pairs if pairs!="" else "药剂搭配"
				body=preload("res://scripts/trial_battle.gd").mix_rule(_battle.gate_brew=="boil") if pairs!="" else "试试魂针配迷雾。带满五招后改为共鸣。"
		else:
			heading = str(_recipe.label)
			detail = "%s共鸣 · %s" % [SKILLS.FAMILY_NAMES[_recipe.family],_battle.REACTIONS.ratio(_recipe)]
			tint = SKILLS.COLORS[_recipe.family].lightened(0.21)
			state = _time_label()
			body = _battle.REACTIONS.summary(_recipe)
		if clickable:
			body += "\n点击查看共鸣详情" if _battle.catalyst.is_empty() else "\n点击查看共鸣详情与催化液"
	elif hovered_slot==BOLT:
		var slots: Array = _battle.runes.slots.get("magic_bolt",[])
		heading = "魔法弹"
		detail = "独立普攻 · 符文 %d / %d" % [slots.size()-slots.count(""),slots.size()]
		body = SKILLS.MAGIC_BOLT_DESCRIPTION % RUNES.TEN_BOLT_SOCKET_COUNT
		body += "带上技能后，这些符文会移到备用区。"
	else:
		var id := str(_ids[hovered_slot])
		var owner := _owner(id)
		var slots: Array = _battle.runes.slots.get(owner,[])
		var host := SKILLS.title(id)
		tint = segment_color(hovered_slot).lightened(0.22)
		if hovered_rune>=0:
			var item := _equipped(id,hovered_rune)
			detail = "%s · 符文位 %d / %d" % [host,hovered_rune+1,slots.size()]
			if item.is_empty():
				heading = "空符文位"
				body = "可镶嵌与本技能相容的符文。"
			else:
				var rune := str(item.rune)
				heading = "%s %s" % [RUNES.NAMES[rune],["Ⅰ","Ⅱ","Ⅲ"][clampi(item.level-1,0,2)]]
				body = "%s\n%s · 已装 %d / %d" % [_level_description(rune,item.level),SKILLS.title(owner),slots.size()-slots.count(""),slots.size()]
				var link: Dictionary = _battle.runes.partner_for(rune,owner,"",true)
				if not link.is_empty():
					body += "\n与%s联动 · %s" % [link.mate,RUNE_TEXT.short_link(link.hint)]
				if owner!=id:
					body += "\n当前催化技能%s此符文。" % ("借用" if RUNES.supports(id,rune) else "无法触发")
		else:
			heading = host
			detail = "%s · %s　符文 %d / %d" % [SKILLS.FAMILY_NAMES[SKILLS.family(id)],QUALITY.MARKS[SKILLS.quality(id)].label,slots.size()-slots.count(""),slots.size()]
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
	if clickable and not orb:
		body += "\n点击领取符文" if _battle.runes.has_pending() else "\n点击调整符文"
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
	if orb:
		# Extra lines for the borrowed reagent should grow upward, clear of the five skills.
		end.y = minf(end.y, ROW_Y - 40.0 - tip.size.y)
	var left := pos.x-tip.size.x-92
	var right := pos.x+92
	var start := left if (orb or pos.x>370) and left>=origin.x else right
	if start>end.x and left>=origin.x:
		start = left
	tip.position = Vector2(clampf(start,origin.x,maxf(origin.x,end.x)),clampf(pos.y-minf(82,tip.size.y*0.5),origin.y,maxf(origin.y,end.y)))

func _glyph(i: int) -> Texture2D:
	return SPELLS.glyph(_ids[i])

# Keep the original order within and between bottles. Godot retains each
# CanvasItem's commands: a moving liquid level need not redraw the rim, glyph,
# or sockets. The streams precede these items and the magnified vial follows.
var _minis: Array[Dictionary] = []


func _sync_minis(force := false) -> void:
	while _minis.size() < _ids.size():
		var i := _minis.size()
		var bottle := {"rim":Node2D.new(), "liquid":Node2D.new(), "glass":Node2D.new(),
			"flags":-1, "sockets":-1, "remaining":-1.0}
		_minis.append(bottle)
		for item: Node2D in [bottle.rim,bottle.liquid,bottle.glass]:
			item.show_behind_parent = true
			add_child(item)
		bottle.rim.draw.connect(_draw_rim.bind(bottle.rim,i))
		bottle.liquid.draw.connect(_draw_liquid.bind(bottle.liquid,i))
		bottle.glass.draw.connect(_draw_glass.bind(bottle.glass,i))
	for i in _minis.size():
		var bottle := _minis[i]
		var active := i < _ids.size()
		if bottle.rim.visible != active:
			bottle.rim.visible = active
			bottle.liquid.visible = active
			bottle.glass.visible = active
		if not active:
			continue
		var flags := int(hovered_slot==i) + 2*int(_cooldowns[i]<=0) + 4*int(_pulses[i]>0)
		var sockets := 0
		var ids: Array = _battle.runes.slots.get(_owner(_ids[i]),[])
		for j in mini(SOCKETS,ids.size()):
			if _battle.runes.instances.has(ids[j]) and not _battle.runes.instances[ids[j]].is_empty():
				sockets |= 1 << j
		if force or bottle.flags != flags:
			bottle.rim.queue_redraw()
		if force or bottle.remaining != _cooldowns[i]:
			bottle.liquid.queue_redraw()
		# Cooldown-ready glints and benefit pulses animate on every refresh.
		if force or bottle.flags != flags or flags >= 2 or bottle.sockets != sockets:
			bottle.glass.queue_redraw()
		bottle.flags = flags
		bottle.remaining = _cooldowns[i]
		bottle.sockets = sockets


func _draw_rim(view: Node2D, i: int) -> void:
	if i >= _ids.size():
		return
	var p := _center(i)
	var family := FLASK.ROWS.find(SKILLS.family(_ids[i]))
	var hot := hovered_slot==i
	var ready := _cooldowns[i]<=0.0
	var tint: Color = FLASK.RIM[family]
	LIGHT.halo(view,p,36,Color("#241209d0"))
	if hot or ready or _pulses[i]>0:
		LIGHT.halo(view,p,35,Color(tint,0.56 if ready else 0.28))
	view.draw_circle(p,23,DARK,true,-1,true)
	view.draw_circle(p,21.3,Color("#311e14"),true,-1,true)
	view.draw_arc(p,21.2,0,TAU,56,Color("#ba8b56"),1.8,true)
	view.draw_arc(p,21.2,-2.66,-0.56,24,Color("#ffdead"),1.45,true)
	view.draw_arc(p,18.9,0,TAU,52,Color("#795d3d"),1.0,true)

func _draw_liquid(view: Node2D, i: int) -> void:
	if i >= _ids.size():
		return
	var p := _center(i)
	var family := FLASK.ROWS.find(SKILLS.family(_ids[i]))
	var tint: Color = FLASK.RIM[family]
	# Only the liquid level represents cooldown. The brass rim stays fixed.
	const R := 18.3
	var fill := 1.0-_cooldowns[i]
	if fill >= 0.998:
		view.draw_circle(p,R,VIAL.FLUID[family],true,-1,true)
		LIGHT.halo(view,p+Vector2(0,4),R,Color(tint,0.67))
	elif fill>0.01:
		var a := asin(1.0-2.0*fill)
		var surface := PackedVector2Array()
		surface.resize(41)
		for k in 41:
			surface[k] = p+Vector2.from_angle(lerpf(a,PI-a,k/40.0))*R
		view.draw_colored_polygon(surface,VIAL.FLUID[family])
		view.draw_line(surface[0],surface[-1],FLASK.GLASS[family],2.0,true)
		view.draw_line(surface[0],surface[-1],Color("#fff9ce"),0.8,true)

func _draw_glass(view: Node2D, i: int) -> void:
	if i >= _ids.size():
		return
	var p := _center(i)
	var family := FLASK.ROWS.find(SKILLS.family(_ids[i]))
	var hot := hovered_slot==i
	var ready := _cooldowns[i]<=0.0
	view.draw_arc(p,16.4,.35,1.9,17,Color("#28132251"),2.3,true)
	var half := Vector2.ONE * 15.0
	view.draw_texture_rect(_glyph(i),Rect2(p-half,half*2),false)
	view.draw_arc(p,16,-2.74,-2.12,10,Color("#fffde8bd"),1.4,true)
	if hot:
		view.draw_arc(p,23.4,0,TAU,56,GOLD,1.3,true)
	if ready:
		LIGHT.halo(view,p+Vector2(14,-15),10,Color("#ffeb8eae"))
		LIGHT.star(view,p+Vector2(14,-15),4.7+0.8*sin(_clock*4+i),Color("#fffbd4"))
	if _pulses[i]>0:
		LIGHT.star(view,p,18,Color(INK,minf(1.0,_pulses[i]*3.8)))
	for j in SOCKETS:
		var offset := j-SOCKET_CENTER
		var point := p+Vector2(offset*9.5,26.6-absf(offset)*1.3)
		LIGHT.diamond(view,point,3.3,DARK)
		LIGHT.diamond(view,point,2.35,Color("#8e805e") if (_minis[i].sockets & (1 << j)) == 0 else FLASK.GLASS[family])

func _vial(i: int, amount: float, wobble: float) -> void:
	var family := FLASK.ROWS.find(SKILLS.family(_ids[i]))
	var tint: Color = FLASK.RIM[family]
	var center := _center(i).lerp(_focus(i),amount)-Vector2(0,wobble*6.4)
	var zoom := .28+.72*amount+.05*wobble
	draw_set_transform(center,-.09*wobble,Vector2.ONE*zoom)
	LIGHT.halo(self,Vector2(0,16),93,Color("#24150f9b"))
	LIGHT.halo(self,Vector2(0,22),77,Color(tint,.44+.08*sin(_clock*4)))
	var fill := 1.0-_cooldowns[i]
	VIAL.paint(self,family,fill,_clock,wobble)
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
	for j in SOCKETS:
		line.append(rune_rect(i,j).get_center())
	draw_polyline(line,DARK,5,true)
	draw_polyline(line,BRASS,1.6,true)
	for j in SOCKETS:
		var pos := line[j]
		var hot := j==hovered_rune
		var radius := 16.5 if hot else 15.5
		var item := _equipped(_ids[i],j)
		if hot:
			LIGHT.halo(self,pos,26,Color(segment_color(i),.78))
			LIGHT.star(self,pos-Vector2(0,17),3.5,INK)
		draw_circle(pos,radius+1.4,DARK,true,-1,true)
		draw_circle(pos,radius,segment_color(i).darkened(.49) if hot else Color("#311e14"),true,-1,true)
		draw_arc(pos,radius,0,TAU,36,GOLD if hot else BRASS,1.5 if hot else 1.0,true)
		if item.is_empty():
			LIGHT.diamond(self,pos,2.3,Color("#98855f"))
		else:
			var tint := Color.WHITE if RUNES.supports(_ids[i],item.rune) else Color("#aaa39a85")
			LIGHT.rune_mark(self,item.rune,pos-Vector2(0,1),22,tint)
			for k in int(item.level):
				LIGHT.diamond(self,pos+Vector2((k-(item.level-1)*.5)*4.5,11.5),1.75,GOLD)

func first_pair(a:String,b:String,kind:String,extra:float,heal:float,screen:Vector2) -> void:
	if not screen.is_finite(): return
	var text:=kind+"  增伤 "+String.num(extra,1).trim_suffix(".0")
	if kind=="凝露": text+=(" · 实回 "+String.num(heal,1).trim_suffix(".0")) if heal>0 else " · 生命已满"
	var quiet:=preload("res://scripts/settings/graphics.gd").workshop_low_flash(get_node_or_null("/root/GameSettings"))
	_pair={"a":a,"b":b,"origin":get_global_transform_with_canvas().affine_inverse()*screen,"title":text,"age":0.0,"quiet":quiet}

func _pair_link() -> void:
	var ia:=_ids.find(_pair.a)
	var ib:=_ids.find(_pair.b)
	if ia<0 or ib<0 or hovered_slot>=0: return
	var t:float=_pair.age
	var arrive:=1.0 if _pair.quiet else smoothstep(.13,.67,t)
	var alpha:=1.0-smoothstep(2.04,2.55,t)
	var dock:=(_center(ia)+_center(ib))*0.5-Vector2(0,65)
	var start:Vector2=_pair.origin-Vector2(0,38)
	var center:=start.lerp(dock,arrive)-Vector2(0,sin(arrive*PI)*30)
	var font:=get_theme_default_font()
	var caption:String=_pair.title
	var width:=font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+34
	var screen_origin:=get_global_transform_with_canvas().origin
	center.x=clampf(center.x,width*.5+8-screen_origin.x,get_viewport_rect().size.x-width*.5-8-screen_origin.x)
	center.y=maxf(center.y,108-screen_origin.y)
	if arrive>.92:
		for i in [ia,ib]:
			var p:=_center(i)
			var c:=Color(segment_color(i).lightened(.28),alpha)
			draw_line(p-Vector2(0,26),center+Vector2(0,14),Color(DARK,alpha),3.6,true)
			draw_line(p-Vector2(0,26),center+Vector2(0,14),c,1.6,true)
			draw_arc(p,27,0,TAU,40,c,2.0,true)
	var card:=Rect2((center-Vector2(width*.5,14)).round(),Vector2(width,28))
	draw_rect(card,Color(DARK,.92*alpha))
	draw_rect(card,Color(GOLD,.78*alpha),false,1)
	for i in [ia,ib]:
		LIGHT.diamond(self,card.position+Vector2(9 if i==ia else width-9,14),4.5,Color(segment_color(i).lightened(.36),alpha))
	draw_string(font,card.position+Vector2(0,20),caption,HORIZONTAL_ALIGNMENT_CENTER,width,16,Color(INK,alpha))

func _draw() -> void:
	if not _battle:
		return
	if not _pair.is_empty(): _pair_link()
	var orb := _center(ORB)
	FLASK.paint(self,orb,1.0,_recipe,_charge,_window,_flash,_clock,false,hovered_slot==ORB)
	if not _recipe.is_empty():
		_text_line(orb+Vector2(39,-4),_recipe.label,16,INK)
		_text_line(orb+Vector2(39,17),_time_label(),14,GOLD)
		if not _battle.catalyst.is_empty() and hovered_slot in [-1,ORB]:
			LIGHT.star(self,orb+Vector2(41,-31),4.0+sin(_clock*4.0),GOLD)
			_text_line(orb+Vector2(51,-26),"催化液",13,GOLD)
	elif _ids.is_empty():
		var p := _center(BOLT)
		LIGHT.halo(self,p,32,Color("#fcc26966") if hovered_slot==BOLT else Color("#28160fcc"))
		draw_circle(p,23,DARK,true,-1,true)
		draw_arc(p,21,0,TAU,52,GOLD if hovered_slot==BOLT else BRASS,1.7,true)
		draw_circle(p,18,Color("#9e6423"),true,-1,true)
		draw_arc(p,10,0,TAU,36,INK,1.2,true)
		LIGHT.star(self,p,14,INK)
		var slots: Array = _battle.runes.slots.get("magic_bolt",[])
		_text_line(p+Vector2(30,-4),"魔法弹",16,INK)
		_text_line(p+Vector2(30,16),"符文 %d/%d"%[slots.size()-slots.count(""),slots.size()],13,GOLD)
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
	elif hovered_slot<ORB:
		_vial(hovered_slot,amt,lift)

func _text_line(at: Vector2, text: String, font_size: int, tint: Color) -> void:
	var font := get_theme_default_font()
	draw_string_outline(font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,4,Color("#201e18"))
	draw_string(font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,tint)
