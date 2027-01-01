extends Control
## Read-only view of live effects. Timers remain owned by the cast, encounter,
## hero or foe. No shadow timers, stacks, or writes to combat dictionaries.
const BADGE := preload("res://ui/combat/status_badge.gd")
const MANOR := preload("res://scripts/manor/manor_art.gd")
const DATA := preload("res://data/skills/skill_data.gd")
const DUEL := preload("res://scripts/manor/duel_fx.gd")
const QUEST := preload("res://ui/story_ui/quest_hud.gd")
const MINT := Color("#8cf4cb")
const GOLD := Color("#ffe097")
const THREATS := ["family_burn_left","fracture_left","family_tide_left","freeze_left","slow_left","root_left","root_ember"]

var mechanism := QUEST.new()
var _hud
var _field
var _ears := false
var _meter := -1.0
var _meter_color := GOLD
var _duel_color := -1


func _ready() -> void:
	name = "BattleStatus"
	_hud = get_parent()
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mechanism.name = "BossMechanism"
	add_child(mechanism)
	for id in ["TaskDetail","TaskExtraDetail"]:
		var row: Label = mechanism.get_node(id)
		row.add_theme_font_size_override("font_size",16)
		row.draw.connect(_draw_mechanic.bind(row,id == "TaskDetail"))


func refresh(field, active: bool, boss_active: bool) -> void:
	_field = field
	visible = active
	if not active:
		return
	if boss_active:
		_update_mechanic(field.boss)
	elif mechanism.visible:
		mechanism.present("","")
	queue_redraw()


static func _status(kind: String, up: bool, left := 0.0, total := 0.0, value := "") -> Dictionary:
	return {"kind":kind,"up":up,"left":left,"total":total,"value":value}


static func effects_on(entry: Dictionary) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	var cold := float(entry.get("freeze_left",0.0))
	if cold > 0:
		list.append(_status("ice",false,cold,entry.get("freeze_total",0.0)))
	var burn := float(entry.get("family_burn_left",0.0))
	if burn > 0:
		list.append(_status("burn",false,burn,entry.get("family_burn_total",DATA.BURN_SECONDS)))
	var fracture := float(entry.get("fracture_left",0.0))
	if fracture > 0:
		list.append(_status("fracture",false,fracture,entry.get("fracture_total",DATA.FRACTURE_SECONDS)))
	var tide := float(entry.get("family_tide_left",0.0))
	if entry.get("boss",false) or entry.get("control_immune",false) or entry.get("slow_immune",false):
		tide = 0
	var slow := float(entry.get("slow_left",0.0))
	if tide > 0 or slow > 0:
		var span: float = entry.get("family_tide_total",DATA.TIDE_SLOW_SECONDS) if tide >= slow else entry.get("slow_total",0.0)
		list.append(_status("tide",false,maxf(tide,slow),span))
	if entry.get("root_left",0.0)>0:
		list.append(_status("bind",false,entry.root_left,entry.get("root_total",0.0)))
	if entry.get("root_ember",0.0)>0:
		list.append(_status("burn",false,0,0,"1"))
	var body = entry.get("body")
	if is_instance_valid(body) and body.get("haste") != null and body.haste > 0:
		list.append(_status("haste",true,body.haste,body.HASTE_SECONDS))
	return list


static func hero_effects(field) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	var build = field.quality_battle
	var boss = field.boss
	if build:
		if build.window_left > 0:
			list.append(_status("spark",true,build.window_left,build.WINDOW))
		if build.gate_brew == "reserve":
			list.append(_status("reserve",true,0,0,"1"))
		if build.seal > 0:
			list.append(_status("armor",true,0,0,str(ceili(build.seal))))
		if build.assay_ward > 0:
			list.append(_status("film",true,0,0,str(ceili(build.assay_ward))))
		if build.film_charges > 0:
			list.append(_status("film",true,0,0,str(build.film_charges)))
		if build.film_heat > 0:
			list.append(_status("burn",true,0,0,"+"+str(build.film_heat)))
		if build.gate_brew == "boil":
			list.append(_status("burn",true))
		if build.spring == "spark":
			list.append(_status("spark",true,0,0,"+50%"))
	if is_instance_valid(boss):
		if boss.ward_ready:
			list.append(_status("armor",true,0,0,"1"))
		if boss.quenched:
			list.append(_status("spark",true,0,0,"+24"))
	var speed: float = field.player.walk_speed_scale
	if speed > 1.001:
		var ev = field.world_events
		if ev and ev.root_rush() and ev.rush_until > ev.elapsed:
			list.append(_status("haste",true,ev.rush_until-ev.elapsed,ev.RUSH_SECONDS))
		else:
			# A ground-only speed bonus has no deadline. Timed skills use their active cast.
			var source: Dictionary = field.alchemy_system.skills.walk_source if field.alchemy_system else {}
			var left := maxf(float(source.get("left",0.0)),0.0)
			var span: float = source.get("gust_duration",source.get("duration",0.0)) if left>0.0 else 0.0
			list.append(_status("haste",true,left,span))
	elif speed < .999:
		list.append(_status("tide",false))
	return list


func _draw() -> void:
	if not is_instance_valid(_field) or _field.ended:
		return
	var hero := hero_effects(_field)
	if not hero.is_empty():
		_strip(hero,Vector2(size.x*.5,size.y-123),false)
		_overhead(hero,_hud.actor_head(_field.player.art),0)
	if is_instance_valid(_field.boss) and _hud.get_node("Boss").visible:
		var states := effects_on(_field.boss.entry)
		if not states.is_empty():
			_strip(states,Vector2(size.x*.5,_hud.get_node("Boss").get_rect().end.y+19),false)
	for enemy: Dictionary in _field.enemies:
		if enemy.get("boss",false) or enemy.get("hp",0) <= 0:
			continue
		var mob = enemy.get("body")
		if not is_instance_valid(mob):
			continue
		# Most enemies have no effect. Project only actors with a live status.
		var active: bool = enemy.has("manor_role") and mob.get("haste") > 0
		if not active:
			for key in THREATS:
				if enemy.get(key,0.0) > 0:
					active = true
					break
		if not active:
			continue
		var states := effects_on(enemy)
		if states.is_empty():
			continue
		var space := 25 if enemy.has("event_role") or enemy.has("timed_elite_period") else 0
		var head := Vector2.INF
		if enemy.has("manor_role"):
			head = _hud.actor_head(mob.art,MANOR.HAND_HEIGHT)
		elif _field.world_events and is_instance_valid(_field.world_events.view):
			# Use the same painted silhouette as the event diamond. The mark
			# itself reserves ten pixels between its centre and the head.
			head = _field.world_events.view.head_anchor(enemy)+Vector2(0,10)
		elif is_instance_valid(mob.get("art")):
			head = _hud.actor_head(mob.art)
		_overhead(states,head,space)


func _overhead(items: Array[Dictionary], head: Vector2, clearance: int) -> void:
	if not head.is_finite() or not get_viewport_rect().has_point(head):
		return
	head.y -= 16+clearance
	if head.y < 18:
		return
	_strip(items,head,true)


func _strip(items: Array[Dictionary], at: Vector2, small: bool) -> void:
	var stride := 28 if small else 44
	var start := roundf(at.x-stride*(items.size()-1)*.5)
	for i in items.size():
		BADGE.draw(self,Vector2(start+i*stride,roundf(at.y)),items[i],small)


func _update_mechanic(boss) -> void:
	var room = boss.manor
	var title := ""
	var primary := ""
	var extra := ""
	var ink := MINT
	_ears = false
	_meter = -1
	_duel_color = -1
	if boss.preparation > 0:
		title = "准备　%d" % ceili(boss.preparation)
	elif room and room.duel:
		var data := DUEL.hud_state(room.duel)
		title = data.action
		primary = "　　" + data.ear if data.color_id >= 0 else data.ear
		ink = data.ink
		extra = data.warning
		_meter = data.ratio
		_duel_color = data.color_id
		_meter_color = data.tint
	elif room and room.shield > 0:
		title = "护盾　%d" % ceili(room.shield)
		primary = "%.1f 秒后消散" % room._ward_left
		ink = GOLD
		_meter = clampf(room.shield/(room.reference_hp()*room.WARD_SHARE*room.SLOT_ROLES.size()),0,1)
		_meter_color = GOLD
	elif room and not room.members.is_empty() and boss.mist_hunt:
		_ears = true
		title = "收租倒计时  %.1f 秒" % room.rent_seconds()
		primary = "　　 绿穗  %d    反噬" % room.stained
		extra = "　　 黄穗  %d    护盾" % (room.members.size()-room.stained)
	else:
		var cue: String = boss.attack_hint()
		var split := cue.replace(" · ","\n").replace("，","\n").split("\n",false,1)
		if not split.is_empty():
			title = split[0]
			if split.size()>1:
				primary = split[1]
	var origin := Vector2(32,_hud.traveler_rect().end.y+16.0)
	mechanism.content_origin = origin
	var row: Label = mechanism.get_node("TaskDetail")
	if row.get_theme_color("font_color") != ink:
		row.add_theme_color_override("font_color",ink)
	row.queue_redraw()
	mechanism.present(title,"","boss",true,primary,extra)


func _draw_mechanic(row: Label, first: bool) -> void:
	var center := roundf(row.size.y*.5)
	if _ears:
		var color := MINT if first else GOLD
		for k in 3:
			var x := 5+k*11
			row.draw_rect(Rect2(x,center-7,2,16),color)
			for j in 3:
				row.draw_rect(Rect2(x-3,center-8+5*j,3,4),color)
				row.draw_rect(Rect2(x+2,center-6+5*j,3,4),color)
	if first and _duel_color >= 0:
		DUEL.ear_badge(row,Vector2(12,center),_duel_color,6)
	if first and _meter >= 0:
		row.draw_rect(Rect2(2,row.size.y+1,118,4),Color("#271513"))
		row.draw_rect(Rect2(2,row.size.y+1,118*_meter,4),_meter_color)
