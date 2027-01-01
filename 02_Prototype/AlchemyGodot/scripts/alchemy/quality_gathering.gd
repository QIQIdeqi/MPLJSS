extends Node

const BINDINGS := preload("res://scripts/settings/controls.gd")
const FOLIO := preload("res://scripts/hd2d/folio.gd")

const SITES := preload("res://scripts/hd2d/regions/gathering.gd")
const REACH := 60.0
const MATERIALS := preload("res://data/materials/material_data.gd")
const ROUTES := {
	"patrol_c02":["mist_moss","nitrate_frost"],
	"greyford_01":["nitrate_frost","mist_moss"], "trade_road_02":["shale_flake","copper_filings"],
	"manor_03":["glow_mycelium","gel_bead"], "pilgrimage_04":["shell_lime","shell_lime"],
	"capital_05":["mica_flake","mica_flake"]
}
const LANDMARKS := {"nitrate_frost":"白霜矿皮","mist_moss":"湿地苔丛","shale_flake":"断层石堆",
	"copper_filings":"废车金属件","glow_mycelium":"发光菌床","gel_bead":"凝胶沉积","shell_lime":"石灰沉积","mica_flake":"碎岩堆"}
const THRESHOLDS := [12,30]
const EXTRA_PER_SITE := 2
var field
var sites: Array = []
var labels: Array[Label] = []
var material_ids: Array = []
var companion_materials: Array[String] = []
var target := ""
var eligible_kills := 0
var paid := 0
var origin := Vector2.ZERO
var first_chunk := Vector2i.ZERO
var landmarks: SITES
# Presentation only. Each route pass selects a site, never a material type.
# Rebuild on load from the actual errand, including the current dew clue.
var _story_site := -1
var layer := Control.new()
var status := Label.new()
var errand := false
var revisit := false
var road := false
var patrol := false
var witness
var tracking := false
var first_trip := false
const ROUTE := preload("res://ui/story_ui/quest_route.gd")
var route := ROUTE.new()
const WATCH_RADIUS := 540.0
const WATCH_GOAL := 8
var ward := 0
var trace := 0
var hunt_seconds := 0.0
const HUNT_LIMIT := 150.0
const CLUES := ["查验苔叶","追踪冷雾","辨认露珠"]

func _streamed() -> bool:
	return field.is_infinite_field() or field.has_method("is_campaign_stream")

func guided_departure() -> bool:
	return field.has_method("is_guided_departure") and field.is_guided_departure()

# Two fixed deposits per expedition. Keep their optional finds independent of
# combat RNG, discovery order, chunk streaming and checkpoint reloads.
static func greyford_companions(run_id: String) -> Array[String]:
	var pool := MATERIALS.ids()
	var local_rng := RandomNumberGenerator.new()
	local_rng.seed = (run_id + "/greyford/gathering").hash()
	var draws: Array[String] = []
	for i in ROUTES.greyford_01.size() * EXTRA_PER_SITE:
		draws.append(pool.pop_at(local_rng.randi_range(0, pool.size() - 1)))
	return draws

func setup(p_field, state: Dictionary = {}) -> void:
	field = p_field
	var id := String(field.level_id)
	layer.add_child(status)
	layer.add_child(route)
	route.hide()
	if id != "greyford_wilds" and not ROUTES.has(id):
		# The HUD still reads status on stages without a gathering route.
		# Keep both controls hidden and owned for the lifetime of this stage.
		add_child(layer)
		layer.hide()
		status.hide()
		set_physics_process(false)
		return
	if id == "greyford_wilds":
		var pool := LANDMARKS.keys()
		var local_rng := RandomNumberGenerator.new()
		local_rng.seed = str(field.run_manager.run_id).hash()
		material_ids.append(pool.pop_at(local_rng.randi_range(0,pool.size()-1)))
		material_ids.append(pool[local_rng.randi_range(0,pool.size()-1)])
	else:
		material_ids = ROUTES[id].duplicate()
	if id == "greyford_01" and field.run_manager:
		companion_materials = greyford_companions(field.run_manager.run_id)
	target = String(state.get("target", field.profile_store.tracked_quality_material()))
	if not target.is_empty() and (target == "ember_core" or not MATERIALS.ids().has(target)):
		target = ""
	eligible_kills = int(state.get("kills",0))
	paid = int(state.get("paid",0))
	origin = state.get("origin",field.player.position)
	first_chunk = field.chunk_at(origin) if _streamed() else Vector2i.ZERO
	sites = state.get("sites", [{},{}]).duplicate(true)
	patrol = id=="patrol_c02"
	road = id == "trade_road_02" and field.save.has_section_key("trial","starter")
	errand = id == "greyford_01" and field.profile_store.save.has_section_key("trial","starter") and not field.town_done(&"c01_cleared")
	revisit = id == "greyford_01" and field.profile_store.save.has_section_key("trial","starter") and field.town_done(&"c01_cleared")
	if errand:
		first_trip = not field.profile_store.save.get_value("trial","foraged",false)
		if first_trip or sites.size()==3:
			material_ids = ["mist_moss","nitrate_frost","mist_moss"]
			if sites.size()!=3:
				sites = [{},{},{}]
				for index in preload("res://scripts/trial_battle.gd").herb_count(field.save):
					sites[index].harvested=true
		# Later trips retain the regular optional gathering sites.
		hunt_seconds=clampf(state.get("hunt_seconds",0.0),0.0,HUNT_LIMIT)
		trace=clampi(int(state.get("trace",0)),0,2)
		ward = clampi(int(state.get("ward",0)),0,WATCH_GOAL)
	tracking = id in ["manor_03","pilgrimage_04","capital_05"] and field.save.has_section_key("trial","starter")
	if errand or revisit or road or tracking or patrol:
		route.show()
		route.position = Vector2(24,218)
	for drop in state.get("uncollected",[]):
		if drop is Dictionary and MATERIALS.ids().has(drop.get("material","")) and drop.get("at") is Vector2:
			_spawn(drop.at,drop.material,drop.source)
	# Screen-space names belong under the combat controls and all their modals.
	# The skill range has an Interface layer but no campaign HUD.
	var hud: Node = field.get_node("Interface")
	layer.name = "GatheringHints"
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(layer)
	hud.move_child(layer,0)
	tree_exiting.connect(layer.queue_free,CONNECT_ONE_SHOT)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if patrol:
		witness=preload("res://scripts/world_events/patrol_witness.gd").new()
		add_child(witness)
		witness.setup(field)
	status.position = Vector2(32,111)
	_style(status, target)
	status.add_theme_font_size_override("font_size",15)
	for i in material_ids.size():
		var marker := Label.new()
		_style(marker, material_ids[i])
		layer.add_child(marker)
		labels.append(marker)
		marker.hide()
	landmarks = SITES.new()
	landmarks.setup(self)
	if has_spring():
		var marker:Label=labels[0]
		marker.add_theme_color_override("font_color", FOLIO.MINT)
		if not preload("res://scripts/settings/graphics.gd").workshop_low_flash(field.get_node_or_null("/root/GameSettings")):
			var drop:=marker.get_child(0) as TextureRect
			drop.texture=SITES.ART.ingredient("dew")
			drop.pivot_offset=Vector2(10,10)
			var pulse:=drop.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
			pulse.tween_property(drop,"scale",Vector2.ONE*1.18,0.7)
			pulse.tween_property(drop,"scale",Vector2.ONE,0.7)

func _style(label: Label, id: String) -> void:
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", MATERIALS.QUALITY_COLORS.get(MATERIALS.quality_of(id), Color("d8e8b5")))
	label.add_theme_color_override("font_outline_color", Color("222c22"))
	label.add_theme_constant_override("outline_size",4)

func snapshot() -> Dictionary:
	var loose := []
	for drop in field.material_drops:
		if drop.has("quality_source") and is_instance_valid(drop.get("sprite")):
			loose.append({"source":drop.quality_source,"material":drop.material_id,"at":drop.sprite.position})
	return {"hunt_seconds":hunt_seconds,"trace":trace,"ward":ward,"target":target,"kills":eligible_kills,"paid":paid,"sites":sites.duplicate(true),"origin":origin,"uncollected":loose}

func _spawn(at: Vector2, id: String, source: String) -> void:
	for existing in field.material_drops:
		if existing.get("quality_source","") == source and is_instance_valid(existing.get("sprite")):
			return
	var drop: Dictionary = field.spawn_material_drop(at,id,1,false)
	drop.quality_source = source

# Called only by the real enemy death path, before the enemy is removed.
func defeated(entry: Dictionary, at: Vector2) -> void:
	if first_trip and sites[1].has("position") and not sites[1].get("harvested",false) and ward < WATCH_GOAL and not entry.get("summoned",false) and not entry.get("test_dummy",false) and at.distance_to(sites[1].position)<=WATCH_RADIUS:
		ward+=1
		if ward==WATCH_GOAL:
			field.show_pickup_notice("白霜下露出了硝霜，去矿皮旁采样。")
			field._queue_quality_checkpoint()
	if target.is_empty() or paid >= THRESHOLDS.size() or entry.get("boss",false) or entry.get("summoned",false) or entry.get("test_dummy",false):
		return
	eligible_kills += 1
	if eligible_kills >= THRESHOLDS[paid]:
		_spawn(at, target, "kill_%d" % THRESHOLDS[paid])
		paid += 1

func has_spring() -> bool:
	return (revisit or errand) and not first_trip and sites.size()==2 and not sites[0].get("harvested",false) and field.quality_battle.spring.is_empty()

# The quest's final dew identification is a separate, single reward.
func _harvest(index: int, direct: bool) -> void:
	var site: Dictionary = sites[index]
	if site.get("harvested", false):
		return
	site.harvested = true
	labels[index].hide()
	if landmarks:
		landmarks.remove_site(index)
	var material: String = material_ids[index]
	if direct:
		field.run_manager.collect_material(material, 1)
	else:
		_spawn(site.position, material, "site_%d" % index)
	if companion_materials.size() < (index + 1) * EXTRA_PER_SITE:
		return
	var names := PackedStringArray()
	for n in EXTRA_PER_SITE:
		var extra := companion_materials[index * EXTRA_PER_SITE + n]
		field.run_manager.collect_material(extra, 1)
		names.append(MATERIALS.name_of(extra))
	field.show_pickup_notice("%s · 另采得%s" % [MATERIALS.name_of(material), "、".join(names)])

func treat_water(method:String) -> bool:
	if not has_spring() or not sites[0].has("position") or field.player.position.distance_to(sites[0].position)>REACH: return false
	var battle=field.quality_battle
	match method:
		"clear":
			battle.seal+=16.0
		"pure":
			field.run_manager.collect_material("dew",1)
			field.run_manager.collect_material("mist_moss",1)
		"spark":
			if not preload("res://scripts/trial_battle.gd").can_react(battle.active): return false
		_: return false
	battle.spring=method
	_harvest(0, true)
	if not field.save.has_section_key("trial","spring"):
		field.save.set_value("trial","spring",method)
	field._queue_quality_checkpoint()
	print("SPRING ",method," ",battle.active," shield ",battle.seal)
	return true

func _spring_hint(here:Vector2) -> void:
	if not has_spring():
		if revisit and not field.quality_battle.spring.is_empty() and field._water_due():
			route.text=(route.text+"\n" if route.visible else "")+"水样已收好 · %s 撤离，回广场告诉村民"%BINDINGS.label("herb_return")
			route.show()
		return
	if field.portal_ready and field.save.get_value("trial","reported",false): return
	var clue:="走到开阔处寻找雾泉"
	if sites[0].has("position"):
		var offset:Vector2=sites[0].position-here
		clue="雾泉 · "+route.bearing(offset) if offset.length()>REACH else "按 %s 查验雾泉"%BINDINGS.label("interact")
	var prefix:="可选取样 · " if field.save.has_section_key("trial","spring") else "查水情 · "
	if errand and not field.portal_ready and not field.save.get_value("trial","retry",false):
		# Keep a single bearing. The spring is still usable when walking up to it.
		if field.world_events and field.world_events.state==field.world_events.State.ACTIVE: return
		var close:bool=sites[0].has("position") and here.distance_to(sites[0].position)<=REACH
		if field.boss_gate_progress.completed.is_empty() and not close:
			if field.level<3 and hunt_seconds<HUNT_LIMIT-60:
				route.text+="\n白根和雾泉都查过，不用等到 3 级"
			return
		if not close and field.level>=3: return
	# At the spring, tell the player whether another investigation is still needed.
	if errand and not field.portal_ready and not field.save.has_section_key("trial","spring") and not field.save.get_value("trial","retry",false):
		var next:=ready_partner_hint()
		var goal:="验完再查白根" if field.boss_gate_progress.completed.is_empty() else "白根已查 · 验泉或升到 3 级"
		_story_site = 0
		route.text=prefix+clue+"\n"+goal+" · "+(next if next!="" else BINDINGS.label("alchemy")+" 调和")
		route.show()
		return
	# A nearby sample remains usable, but avoid two competing compass goals on return.
	if revisit and route.visible and sites[0].has("position") and here.distance_to(sites[0].position)>REACH:
		if "取样架" in route.text or "本区已计" in route.text: return
	# An event or an open gate can dismiss the normal route. Never reuse its stale text.
	if not field.save.has_section_key("trial","spring") and not field.save.get_value("trial","reported",false):
		_story_site = 0
	route.text=(route.text+"\n" if route.visible else "")+prefix+clue
	route.show()

func story_site_index() -> int:
	if _story_site < 0 or _story_site >= sites.size() or not route.is_visible_in_tree():
		return -1
	if field.ended or field.portal_ready:
		return -1
	var site: Dictionary = sites[_story_site]
	return _story_site if site.has("position") and not site.get("harvested", false) else -1

func _physics_process(_delta: float) -> void:
	_story_site = -1
	if not is_instance_valid(field) or sites.size() != material_ids.size():
		return
	var active: bool = field.stage_active and field.combat and not field.world_controls_blocked() and (not field.player.locked or (patrol and field.patrol_safe()))
	layer.visible = active
	if not active:
		return
	status.visible = not target.is_empty()
	if status.visible:
		status.text = "寻材 · %s（%s）　%d/%d" % [MATERIALS.name_of(target), MATERIALS.QUALITY_NAMES.get(MATERIALS.quality_of(target),"未知"), mini(eligible_kills,30),THRESHOLDS[mini(paid,1)]]
	var here: Vector2 = field.player.position
	route.begin()
	if patrol:
		_patrol_route(here)
	elif tracking:
		route.visible=not field.portal_ready and field.boss_gate_progress!=null
		if route.visible:
			var regions:int=field.boss_gate_progress.completed.size()
			var path:=_road_clue(here,field.world_events) if field.world_events else "寻找下一个区域"
			route.text="首领线索 · %d 区 · %s 地图\n%s"%[regions,BINDINGS.label("world_map"),path]
	elif road:
		_road_route(here)
	elif revisit:
		_revisit_route()
	elif errand:
		if first_trip: _update_route(here)
		else:
			if not guided_departure() and not field.portal_ready and not get_tree().paused and not field.ended:
				hunt_seconds += _delta
				var reason := _gate_reason()
				if not reason.is_empty(): _reveal_gate(reason)
			_hunt_route()
	for i in sites.size():
		var site: Dictionary = sites[i]
		var marker: Label = labels[i]
		if site.get("harvested", false):
			marker.hide()
			continue
		if not site.has("position"):
			if i==0 and (has_spring() or road):
				var direction:=float(field.terrain_seed%360)*PI/180.0
				var rack:=Vector2.INF
				var fallback:=Vector2.INF
				if not road and field.world_events and field.world_events.has_method("return_sample"):
					rack=field.world_events.return_sample()
				for dist in [520,360,220,108]:
					for turn in 16:
						var point:Vector2=here+Vector2.RIGHT.rotated(direction+turn*TAU/16)*dist
						if field._gate_walk_clear(here,point):
							if not fallback.is_finite(): fallback=point
							if rack.is_finite() and point.distance_to(rack)<240.0: continue
							if road and field.has_method("is_campaign_stream"):
								var space = field._chunk_space.get(field.chunk_at(point))
								if not space or not space.clear_at(point, REACH): continue
							site.position=point
							break
					if site.has("position"): break
				if not site.has("position") and fallback.is_finite(): site.position=fallback
				if site.has("position"): field._queue_quality_checkpoint()
				continue
			if first_trip or (errand and here.distance_to(origin)<640.0):
				continue
			if i == 1 and ((_streamed() and field.chunk_at(here) == first_chunk) or (not _streamed() and here.distance_to(origin) < 330.0)):
				continue
			for offset in [Vector2(72,22),Vector2(-72,22),Vector2(0,-68),Vector2.ZERO]:
				var at: Vector2 = here + offset
				if field._gate_walk_clear(here,at):
					site.position = at
					break
			if not site.has("position"):
				continue
		var at: Vector2 = site.position
		var near := _can_gather(i,here,at)
		marker.visible = here.distance_to(at) < 400.0
		if marker.visible:
			var material: String = material_ids[i]
			marker.text = String(LANDMARKS[material])
			if near:
				marker.text = "[%s] 采集 %s · %s（%s）" % [BINDINGS.label("interact"), LANDMARKS[material], MATERIALS.name_of(material), MATERIALS.QUALITY_NAMES[MATERIALS.quality_of(material)]]
			if i==0 and has_spring():
				marker.text="[%s] 查验雾泉"%BINDINGS.label("interact") if near else "雾泉  ·  黑斑从矿皮下渗出"
			if first_trip and i==1 and not _clear_vein():
				marker.text="白霜矿皮  ·  驱散附近魔物 %d/%d"%[ward,WATCH_GOAL]
			elif first_trip and i==2:
				marker.text=("[%s] "%BINDINGS.label("interact") if near else "")+CLUES[trace]
			elif near and not companion_materials.is_empty():
				marker.text += " · 另得两份素材"

	_spring_hint(here)
	if road or revisit or errand or tracking or patrol:
		_event_route(here,_delta)
		if tracking and route.visible and mix_available() and field.quality_battle.active.size()<2:
			route.text+="\n%s 野外调和 · 可再调一招"%BINDINGS.label("alchemy")
		# The live event tracker adds both a deadline and a mastery timer.
		var ev=field.world_events
		route.position.y=264 if ev and ev.state in [ev.State.ACTIVE,ev.State.RESULT] else 218
		route.finish(field)

var stalled_at:=Vector2.INF
var blocked_seconds:=0.0
func _patrol_route(here:Vector2) -> void:
	route.show()
	var done:int=field.boss_gate_progress.completed.size()
	if done>=2:
		route.text="巡防结束 · 跟队长回村" if field.town_done(&"c02_cleared") else "队长已脱险 · 即将为伤员包扎"
		return
	var events=field.world_events
	var title:="巡逻小路  1/2 · 找哨兵，查验路标" if done==0 else "巡逻小路  2/2 · 清除围堵的魔物"
	if field.town_done(&"c02_cleared"):
		title="巡防  1/2 · 找哨兵，复查路标" if done==0 else "巡防  2/2 · 扫清林间伏兵"
	var action:="沿任意方向前行，寻找巡逻标记"
	if events: action=_trail(here,events,"哨点" if done==0 else "呼救处")
	route.text=title+"\n"+action+("\n%s 调和 · %s 滴试图鉴"%[BINDINGS.label("alchemy"),BINDINGS.label("journal")] if mix_available() else "")

# Secondary clues stay quiet until the interact key can actually work.
func _distant_offer(here:Vector2,events) -> bool:
	return events.has_method("quiet_offer") and events.quiet_offer() and here.distance_to(events.center)>events.USE_RADIUS

func _trail(here:Vector2,events,label:String) -> String:
	if not events.has_navigation_marker() or _distant_offer(here,events):
		var remaining:float=events.distance_due-events.walked
		return "继续探路 · 约 "+_remaining_distance(remaining) if remaining>0 else "向前探索，寻找下一处线索"
	var offset:Vector2=events.navigation_target()-here
	if events.offer_caption()!="":
		if events.offer_caption().begins_with("滴试"):
			if offset.length()<=events.USE_RADIUS: return "按 %s 取样，可滴试或直接行动"%BINDINGS.label("interact")
			return events.offer_caption()+" · "+route.bearing(offset)
		if offset.length()<=events.USE_RADIUS: return "按 %s 调查%s"%[BINDINGS.label("interact"),label]
		return label+" · "+route.bearing(offset)
	var goal:String=events.objective()
	if offset.length()>480: return "返回事件中心 · "+route.bearing(offset)
	return goal

func _event_route(here:Vector2,delta:float) -> void:
	var events=field.world_events
	if not events or not events.has_navigation_marker() or (first_trip and events.state!=events.State.ACTIVE) or _distant_offer(here,events):
		blocked_seconds=0
		return
	var step:Dictionary=events.field_step(here,BINDINGS.label("interact"))
	if events.state==events.State.OFFERED and here.distance_to(events.center)<=events.USE_RADIUS and not first_trip and not field.portal_ready and (tracking or revisit or (road and _road_sampled())):
		step={"text":_trail(here,events,"事件")}
	if not step.is_empty():
		var line:String=step.text
		if step.has("offset"):
			var offset:Vector2=step.offset
			if not offset.is_zero_approx(): line+=" · "+route.bearing(offset)
		if first_trip and sites[0].get("harvested",false) and not _clear_vein():
			line+="\n完成事件即可取硝霜"
		if patrol: line=route.text.get_slice("\n",0)+"\n"+line
		if (tracking or revisit) and not field.portal_ready and field.boss_gate_progress.completed.has(events.coord):
			if events.state==events.State.OFFERED:
				if here.distance_to(events.center)>events.USE_RADIUS: return
				line+="\n本区已计 · 继续可取奖励，换区才推进"
			else:
				line+="\n本区已计 · 本次仅取奖励"
		elif road and _road_sampled() and not field.portal_ready:
			var counted:bool=field.boss_gate_progress.completed.has(events.coord)
			var progress:="本区已计 · 可继续取样" if counted else "石样感应 %d/%d 区"%[field.boss_gate_progress.completed.size(),field.road_goal()]
			line=progress+" · "+line
			line+="\n%s 撤离 · %s 滴试图鉴"%[BINDINGS.label("herb_return"),BINDINGS.label("journal")]
		elif road and route.visible and not field.portal_ready: line+="\n"+route.text
		# World events own their own marker when they take over navigation.
		_story_site = -1
		route.text=line
		route.show()
	var input:=Input.get_vector("move_left","move_right","move_up","move_down")
	if input.length_squared()<0.12 or here.distance_squared_to(stalled_at)>100.0:
		stalled_at=here
		blocked_seconds=0.0
		return
	blocked_seconds+=delta
	if blocked_seconds>=1.5:
		var side:=input.orthogonal().normalized()
		if not field._gate_walk_clear(here,here+side*56):side=-side
		route.text="前方受阻 · 试着往%s方绕行"%_bearing(side) if field._gate_walk_clear(here,here+side*56) else "先退几步，绕开障碍再靠近标记"
		route.show()

func _input(event: InputEvent) -> void:
	if not errand and event is InputEventKey and BINDINGS.pressed(event,"herb_boss") and is_instance_valid(field) and field.stage_active and field.level_id==&"greyford_01" and _streamed() and not field.portal_ready and not field.world_controls_blocked() and not get_tree().paused and field.town_done(&"c01_cleared"):
		get_viewport().set_input_as_handled()
		field.show_pickup_notice("委托已完成。按 %s 看地图，完成不同区域的事件开启首领门。"%BINDINGS.label("world_map"))
		return
	if (errand or revisit or road or patrol or tracking) and event is InputEventKey and event.pressed and not event.echo and field.stage_active and not field.ended and not field.world_controls_blocked() and not get_tree().paused:
		if (not first_trip or sites[1].get("harvested",false)) and BINDINGS.pressed(event,"alchemy") and not field.player.locked:
			get_viewport().set_input_as_handled()
			open_mix()
			return
		if (errand or (revisit and not field.quality_battle.spring.is_empty()) or (road and sites.any(func(site): return site.get("harvested",false)))) and not first_trip and BINDINGS.pressed(event,"herb_return"):
			get_viewport().set_input_as_handled()
			_offer_home(errand and field._bundle_due())
			return
		if errand and not first_trip and BINDINGS.pressed(event,"herb_boss") and not field.portal_ready:
			get_viewport().set_input_as_handled()
			field.show_pickup_notice(hunt_tip())
			return
	if not event.is_action_pressed("interact") or not is_instance_valid(field) or not field.stage_active or not field.combat or field.world_controls_blocked() or field.player.locked:
		return
	for i in sites.size():
		var site: Dictionary = sites[i]
		if site.has("position") and not site.get("harvested",false) and _can_gather(i,field.player.position,site.position):
			if i==0 and has_spring():
				get_viewport().set_input_as_handled()
				var page=preload("res://scripts/novice_page.gd").new()
				field.get_node("Interface").add_child(page)
				page.spring(self)
				return
			if first_trip and i==1 and not _clear_vein():
				get_viewport().set_input_as_handled()
				return
			if first_trip and i==2:
				get_viewport().set_input_as_handled()
				if trace==2:
					var inspection=preload("res://scripts/novice_page.gd").new()
					field.get_node("Interface").add_child(inspection)
					inspection.inspect_leaf(self)
				else:
					trace+=1
					if not site.has("visited_dew"): site.visited_dew=[]
					site.visited_dew.append(site.position)
					site.erase("position")
					labels[i].hide()
					if landmarks: landmarks.remove_site(i)
					field.show_pickup_notice("发现叶脉上的冷雾，沿雾找水。" if trace==1 else "发现结露的苔丛。记住，真露珠会泛蓝光。")
					field._queue_quality_checkpoint()
				return
			_harvest(i, first_trip)
			if first_trip:
				field.record_greyford("herb",{"step":i+1,"material":material_ids[i]})

				field._queue_quality_checkpoint()
				route.modulate = FOLIO.MINT
				route.create_tween().tween_property(route,"modulate",Color.WHITE,0.55)
			else:
				if road and i==0 and not field.portal_ready and not field.locate_road_gate(field.player.position):
					field.show_pickup_notice("石样微热 · 在 %d 个区域各完成一次事件，进门生命至少 65%%。"%field.road_goal())
				if revisit or road or not companion_materials.is_empty(): field._queue_quality_checkpoint()
			get_viewport().set_input_as_handled()
			return

func keep_herb_progress() -> void:
	if not first_trip or sites.size()!=3 or not sites[0].get("harvested",false): return
	var count:=2 if sites[1].get("harvested",false) else 1
	field.save.set_value("trial","herb_count",maxi(count,preload("res://scripts/trial_battle.gd").herb_count(field.save)))

func finish_dew():
	if not first_trip or trace!=2 or sites[2].get("harvested",false): return
	sites[2].harvested=true
	labels[2].hide()
	if landmarks: landmarks.remove_site(2)
	field.run_manager.collect_material("dew",1)
	field.record_greyford("herb",{"step":3,"material":"dew"})
	field.save.set_value("trial","foraged",true)
	if field.save.has_section_key("trial","herb_count"): field.save.erase_section_key("trial","herb_count")
	# The dried bundle is a story item, separate from the player's crafting stock.
	field.save.set_value("trial","bundle",true)
	first_trip=false
	if field.has_method("is_campaign_stream") and field.world_events:
		field.world_events.enter_investigation_phase()
	field.show_pickup_notice("药包已收好 · %s 回村交给广场村民，也可继续探索"%BINDINGS.label("herb_return"))
	if field.trial_battle: field.trial_battle.hide()
	_hunt_route()
	field._queue_quality_checkpoint()

func _clear_vein() -> bool:
	return ward>=WATCH_GOAL or (field.boss_gate_progress!=null and not field.boss_gate_progress.completed.is_empty())

func _needs_mix() -> bool:
	return field.quality_battle.field_mix.is_empty() and mix_available()

# Reject a U-turn or an old clearing only if a safe alternative exists.
static func fresh_dew_path(here:Vector2, at:Vector2, visited:Array) -> bool:
	if visited.is_empty(): return true
	for point:Vector2 in visited:
		if point.distance_squared_to(at)<420.0*420.0: return false
	var previous:Vector2=visited.back()
	return previous.direction_to(here).dot(here.direction_to(at)) > -0.74

func _update_route(here: Vector2) -> void:
	var i:=0
	while i<sites.size() and sites[i].get("harvested",false): i+=1
	if i==3: return
	var site: Dictionary=sites[i]
	var title:String=["找湿地雾苔","取白霜矿皮里的硝霜",CLUES[trace]+"  %d/3"%(trace+1)][i]
	if not site.has("position"):
		# Pick one reachable bearing from the expedition seed. Never move it to follow the player.
		var heading:=float((str(field.terrain_seed)+"/herb/"+str(i)+"/"+str(trace)).hash()%360)*PI/180.0
		var streamed:bool=field.has_method("terrain_level_for")
		# Keep a novice's objective in reachable terrain. If the player roams
		# farther, never lead them into an even stronger region.
		var ceiling:=maxi(int(field.level)+1,field.terrain_level_for(field.chunk_at(here))) if streamed else 0
		var visited:Array=site.get("visited_dew",[]).duplicate()
		if i==2 and sites[1].has("position"): visited.push_front(sites[1].position)
		var fallback:=Vector2.INF
		for radius in ([360,260,160,60] if i==0 else [1540,1260,950,700,480,300,180,80]):
			for turn in 16:
				var at:Vector2=here+Vector2.RIGHT.rotated(heading+turn*TAU/16)*radius
				if streamed and field.terrain_level_for(field.chunk_at(at))>ceiling: continue
				if field._gate_walk_clear(here,at):
					if not fallback.is_finite(): fallback=at
					if i==2 and not fresh_dew_path(here,at,visited): continue
					site.position=at
					break
			if site.has("position"): break
		if not site.has("position") and fallback.is_finite(): site.position=fallback
		if not site.has("position"):
			route.text=title+"\n走到开阔处寻找"
			return
		field._queue_quality_checkpoint()
	_story_site = i
	var offset: Vector2 = site.position-here
	var action := "按 %s 采集，直接入袋" % BINDINGS.label("interact") if offset.length()<=REACH else route.bearing(offset)
	if i==1 and not _clear_vein():
		title="白霜矿皮 · 取硝霜"
		if offset.length()<=WATCH_RADIUS:
			action="在矿皮旁击退魔物  %d/%d\n也可完成一次区域事件解围"%[ward,WATCH_GOAL]
		else:
			action+="\n到矿旁击退 %d 只魔物，或完成一次事件"%WATCH_GOAL
	if i==2:
		if _needs_mix(): title+="   ·   %s 可选调和"%BINDINGS.label("alchemy")
		if offset.length()<=REACH: action="按 %s "%BINDINGS.label("interact")+CLUES[trace]
		elif trace>0: action+=("  ·  叶脉冒冷雾" if trace==1 else "  ·  真露泛蓝光")
	route.text=("循雾寻露  ·  " if i==2 else "药屋委托 %d/3  ·  "%[i+1])+title+"\n"+action


func _offer_home(first:=false):
	if not field.stage_active or field.ended or field.world_controls_blocked() or get_tree().paused: return
	var page = preload("res://scripts/novice_page.gd").new()
	field.get_node("Interface").add_child(page)
	page.harvest(self,first)

static func stone_collected(records:Array) -> bool:
	# Only the shale landmark counts. The wreck yields copper, not a stone sample.
	return not records.is_empty() and records[0].get("harvested",false)

func _road_sampled() -> bool:
	return stone_collected(sites)

# Region credit and event loot are different. Point only to discovered sites.
# With no relevant site in view, a bearing to a new region is not an event pin.
func region_counted(at:Vector2) -> bool:
	return field.boss_gate_progress!=null and field.boss_gate_progress.completed.has(field.chunk_at(at))

func road_exit(here:Vector2) -> Vector2:
	if not field.has_method("_chunk_bounds") or not region_counted(here): return Vector2.INF
	var key:Vector2i=field.chunk_at(here)
	var chunk:Dictionary=field.chunks.get(key,{})
	var tip:=Vector2.INF
	var best:=INF
	for side:Vector2i in chunk.get("seams",{}):
		var adjacent:=key+side
		if field.boss_gate_progress.completed.has(adjacent): continue
		var opening:Vector2=chunk.seams[side].position
		# Prefer the nearest passage that does not lead into a much tougher area.
		var cost:=here.distance_to(opening)+maxi(0,field.terrain_level_for(adjacent)-field.level-1)*480.0
		if cost>=best: continue
		best=cost
		tip=opening+Vector2(side)*28.0
	return tip

func _road_clue(here:Vector2,events) -> String:
	if events.state==events.State.ACTIVE: return _trail(here,events,"事件")
	if region_counted(here):
		var passage:=road_exit(here)
		if not passage.is_finite(): return "本区已计 · 按 %s 找未计区域"%BINDINGS.label("world_map")
		var to:=passage-here
		var risk:=""
		if field.has_method("terrain_level_for"):
			var danger:int=field.terrain_level_for(field.chunk_at(passage))
			if danger>field.level+1: risk=" · Lv.%d 危险"%danger
		return "本区已计 · 路口 "+route.bearing(to)+risk
	if events.has_navigation_marker() and not field.boss_gate_progress.completed.has(events.coord):
		return _trail(here,events,"事件")
	return "在本区找事件 · 每区只计一次"

# The stone can be approached from a different side after a fight. Reuse the
# loaded, wide clearance grid, but verify each suggested leg with Lilita's feet.
# These are HUD hints only: do not change a saved deposit or spend enemy routes.
var _stone_from := Vector2.INF
var _stone_goal := Vector2.INF
var _stone_step := Vector2.INF

func _stone_cell(grid: AStarGrid2D, space, point: Vector2) -> Vector2i:
	var cell: Vector2i = space.point_cell(point)
	var best := Vector2i(-1,-1)
	var nearest := REACH * REACH
	for offset in [Vector2i.ZERO, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN,
			Vector2i(-1,-1), Vector2i(-1,1), Vector2i(1,-1), Vector2i(1,1)]:
		var candidate: Vector2i = cell + offset
		if not grid.is_in_boundsv(candidate) or grid.is_point_solid(candidate):
			continue
		var center := grid.get_point_position(candidate)
		var d := point.distance_squared_to(center)
		if d < nearest and field._gate_walk_clear(point,center):
			best = candidate
			if candidate == cell: break
			nearest = d
	return best

func _stone_waypoint(here: Vector2, goal: Vector2) -> Vector2:
	if not field.has_method("is_campaign_stream") or here.distance_squared_to(goal) > 800.0 ** 2:
		return goal
	var key: Vector2i = field.chunk_at(here)
	if key != field.chunk_at(goal):
		return goal if field._gate_walk_clear(here,goal) else Vector2.INF
	if _stone_goal == goal and _stone_from.distance_squared_to(here) < 16.0 ** 2 \
			and (_stone_from == here or (here.distance_to(goal) > REACH and here.distance_to(_stone_step) > 12.0)):
		return _stone_step
	_stone_from = here
	_stone_goal = goal
	_stone_step = goal
	if field._gate_walk_clear(here,goal):
		return goal
	_stone_step = Vector2.INF
	var grid: AStarGrid2D = field._chunk_nav.get(key,{}).get(27.0)
	if not grid:
		_stone_from = Vector2.INF # The stream may still be building its routes.
		return _stone_step
	var space = field._chunk_space[key]
	var a := _stone_cell(grid,space,here)
	var b := _stone_cell(grid,space,goal)
	if a.x < 0 or b.x < 0: return _stone_step
	var path := grid.get_point_path(a,b)
	for i in range(mini(path.size()-1,10),-1,-1):
		if here.distance_squared_to(path[i]) > 4.0 and field._gate_walk_clear(here,path[i]):
			_stone_step = path[i]
			break
	return _stone_step

func _can_gather(i: int, here: Vector2, at: Vector2) -> bool:
	return here.distance_to(at) <= REACH and (not road or i != 0 or _stone_waypoint(here,at) == at)

func _road_route(here:Vector2) -> void:
	var lines:=PackedStringArray()
	if not _road_sampled():
		var site:Dictionary=sites[0]
		if site.has("position"):
			if not field.save.get_value("trial","road_report",false):
				_story_site = 0
			var step := _stone_waypoint(here,site.position)
			if not step.is_finite():
				lines.append("断层石堆 · 绕开岩壁再靠近")
			elif step != site.position:
				lines.append("断层石堆 · 绕行 "+route.bearing(step-here))
			elif _can_gather(0,here,site.position):
				lines.append("按 %s 取断层石样"%BINDINGS.label("interact"))
			else:
				lines.append("断层石堆 · "+route.bearing(step-here))
	if mix_available():
		lines.append("按 %s 调和 · 仅本次探险"%BINDINGS.label("alchemy"))
	elif field.quality_battle.field_mix.size()==1 and field.quality_battle.active.size()<4:
		lines.append("采样或完成事件，可再调一招")
	if field.portal_ready:
		var to:Vector2=field.portal_position-here
		lines.insert(0,"首领门 · "+("按 %s 查看挑战"%BINDINGS.label("interact") if to.length()<60 else route.bearing(to)))
	elif field.boss_gate_progress:
		var count:int=field.boss_gate_progress.completed.size()
		if _road_sampled() and field.world_events:
			lines.insert(0,"石样感应 %d/%d 区 · "%[count,field.road_goal()]+_road_clue(here,field.world_events))
			if count>0: lines.append("%s 地图 · 同区可取样，不重复计数"%BINDINGS.label("world_map"))
		else:
			lines.append("已调查 %d 区 · 取样只需 %d 区  [%s] 地图"%[count,field.road_goal(),BINDINGS.label("world_map")])
	if not _road_sampled() and sites.size()>1 and sites[1].get("harvested",false): lines.append("%s 撤离"%BINDINGS.label("herb_return"))
	if _road_sampled():
		lines.append("%s 带石样回村给广场村民看"%BINDINGS.label("herb_return") if not field.save.get_value("trial","road_report",false) else "%s 撤离"%BINDINGS.label("herb_return"))
	route.visible=not lines.is_empty()
	route.text="\n".join(lines)

func _white_root_clue() -> String:
	var ev=field.world_events
	if not ev or not ev.has_method("return_sample") or ev.state==ev.State.ACTIVE: return ""
	var at:Vector2=ev.return_sample()
	if not at.is_finite(): return ""
	var offset:Vector2=at-field.player.position
	if offset.length()<=ev.USE_RADIUS:
		if not ev.white_root_site() or ev.center!=at: return ""
		return "可选 · %s 在取样架滴试白根"%BINDINGS.label("interact")
	return "可选 · 白根取样架 · "+route.bearing(offset)

func _revisit_route() -> void:
	var events=field.world_events
	route.visible=field.boss_gate_progress!=null and not (events and events.has_navigation_marker() and events.offer_caption().is_empty())
	if not route.visible: return
	var count:int=field.boss_gate_progress.completed.size()
	var goal:="首领门已开" if field.portal_ready else "调查不同区域  %d/2"%count
	var action:=_event_hint()
	if not field.portal_ready and events and region_counted(field.player.position):
		action=_road_clue(field.player.position,events)
	elif mix_available():
		action="按 %s 调和  ·  仅本次探险"%BINDINGS.label("alchemy")
	elif field.quality_battle.field_mix.size()==1 and field.quality_battle.active.size()<4:
		action="采一份样本或完成事件，再调一招"
	elif action.is_empty():
		action=_trail(field.player.position,events,"线索") if events else "往新区域走，寻找事件"
	route.visible=not field.portal_ready or mix_available()
	var rack:=_white_root_clue() if count==0 and not field.portal_ready else ""
	if not rack.is_empty():
		if (action.begins_with("事件 · ") and events.center==events.return_sample()) or action=="向前探索，寻找下一处线索":
			action="也可去其他区域 · "+BINDINGS.label("world_map")+" 地图"
		elif "滴试" in action:
			rack=""
	route.text=goal+"\n"+action+("\n"+rack if not rack.is_empty() else "")

func open_mix() -> void:
	var page=preload("res://scripts/novice_page.gd").new()
	field.get_node("Interface").add_child(page)
	page.mix(self)

func mix_available() -> bool:
	var battle=field.quality_battle
	if battle.active.size()>=4: return false
	return battle.field_mix.is_empty() or (battle.field_mix.size()==1 and second_mix_ready())

func second_mix_ready() -> bool:
	var investigated:bool=field.boss_gate_progress!=null and not field.boss_gate_progress.completed.is_empty()
	if revisit or road or patrol or tracking:
		return investigated or sites.any(func(site): return site.get("harvested",false))
	return not first_trip and (investigated or field.level>=3 or field.save.get_value("trial","retry",false))

# A single field dose is the easy-to-miss path after skipping the workshop.
func ready_partner_hint() -> String:
	var kit=field.quality_battle
	if not errand or first_trip or kit.active.size()!=1 or kit.field_mix.size()!=1 or not mix_available(): return ""
	var action:=BINDINGS.label("alchemy")
	if kit.active[0]=="sk_soul_needle":
		if kit.root_tone=="haste": return "%s 加火墙 · 引燃，热滴可再烧一批"%action
		return "%s 加迷雾瓶 · 凝露回血"%action
	if kit.active[0]=="sk_firewall": return "%s 加迷雾瓶 · 蒸爆增伤"%action
	return ""

func mix_options() -> Array:
	var options:=[]
	if mix_available():
		var formulas:Array=field.quality_battle.FIELD_FORMULAS.duplicate()
		var active:=preload("res://scripts/skills/quality_skill_catalog.gd").rule_ids(field.quality_battle.active)
		if (revisit or road or patrol or tracking) and "sk_fireball" in active:
			formulas.erase("sk_mist_flask")
			formulas.push_front("sk_mist_flask")
		for id in formulas:
			if id not in active:
				options.append(id)
				if options.size()==2: break
	return options

func add_sample(id:String) -> bool:
	if not id in mix_options() or not field.quality_battle.prepare_field_sample(id): return false
	if field.trial_battle:
		field.trial_battle.hide()
		field.trial_battle.sample_until = field.trial_battle.elapsed + 4.0
		field.trial_battle.next = field.trial_battle.sample_until
	field.alchemy_system.skills.set_quality_skills(field.quality_battle.active)
	field._queue_quality_checkpoint()
	route.modulate=FOLIO.MINT
	route.create_tween().tween_property(route,"modulate",Color.WHITE,0.65)
	return true

func _bearing(offset: Vector2) -> String:
	return ["右","右下","下","左下","左","左上","上","右上"][posmod(roundi(offset.angle()*4/PI),8)]

func _event_hint() -> String:
	var events=field.world_events
	if events and _distant_offer(field.player.position,events):
		return ""
	if not events or not events.has_navigation_marker() or events.offer_caption().is_empty(): return ""
	var delta:Vector2=events.navigation_target()-field.player.position
	if delta.length()<=events.USE_RADIUS: return "按 %s 开启事件"%BINDINGS.label("interact")
	return "事件 · "+route.bearing(delta)

func hunt_tip() -> String:
	if guided_departure():
		return "先采齐三味药材，带回村里。" if first_trip else "这趟可以继续探索，下次出门再追查庄园主。"
	if field.portal_ready: return "首领门已开。靠近后再决定是否挑战。"
	if field.save.get_value("trial","retry",false): return "上次的雾痕还在。整备药剂，首领门会自行显形。"
	if not field.boss_gate_progress.completed.is_empty():
		return "查验雾泉或升到 3 级，让雾痕显形。" if has_spring() and field.level<3 else "雾痕已汇合，首领门即将显形。"
	if field.world_events and field.world_events.state==field.world_events.State.ACTIVE: return "按标记完成当前调查。"
	if has_spring() and field.level<3: return "查白根和雾泉，顺序不限。到 3 级后，查白根或探索满 150 秒也能开门。"
	return "查白根能提前开门。也可自由探索满 150 秒。"

func _gate_reason() -> String:
	if guided_departure() or field._rune_reward_due(): return ""
	# A voluntary investigation keeps priority even on a quick retry.
	if field.world_events and field.world_events.state==field.world_events.State.ACTIVE: return ""
	if field.save.get_value("trial","retry",false):
		return "retry" if hunt_seconds>=8.0 else ""
	var count:int=field.boss_gate_progress.completed.size()
	if count>0 and (not has_spring() or count>=2 or field.level>=3): return "investigation"
	if hunt_seconds>=HUNT_LIMIT and (not has_spring() or field.level>=3): return "trail"
	return ""

func _reveal_gate(reason: String) -> void:
	var here: Vector2 = field.player.position
	var angle := float(field.terrain_seed % 360) * PI / 180.0
	for radius in [290,215,140,96]:
		for turn in 16:
			var point: Vector2 = here + Vector2.RIGHT.rotated(angle+turn*TAU/16)*radius
			if not field._gate_walk_clear(here,point): continue
			if sites.any(func(site): return site.has("position") and not site.get("harvested",false) and point.distance_to(site.position)<145): continue
			if field.world_events and field.world_events.has_navigation_marker() and point.distance_to(field.world_events.navigation_target())<145: continue
			if field.trial_battle:
				field.trial_battle.hide()
				field.trial_battle.next=field.trial_battle.elapsed+1.0
			field.boss_gate_progress.gate_position=point
			field.boss_gate_progress.herb_gate=true
			field._open_event_gate(point)
			field.record_greyford("mist_trace",{"reason":reason,"elapsed":hunt_seconds})
			field._queue_quality_checkpoint()
			route.modulate=FOLIO.MINT
			route.create_tween().tween_property(route,"modulate",Color.WHITE,1.4)
			return

func _orb_hint() -> String:
	var nearest:=Vector2.ZERO
	var best:=640.0*640.0
	for drop in field.pickups:
		if drop.kind!=1 or not is_instance_valid(drop.sprite): continue
		var offset:Vector2=drop.sprite.position-field.player.position
		if offset.length_squared()<best:
			nearest=offset
			best=offset.length_squared()
	if nearest.is_zero_approx(): return ""
	return "经验球 · %s · 经验 %d/%d"%[route.bearing(nearest),field.xp,field.xp_needed()]

func _hunt_route():
	var mixes:int=field.quality_battle.field_mix.size()
	var action:String="%s 野外调和  %d/%d"%[BINDINGS.label("alchemy"),mixes,mini(2,4-field.quality_battle.active.size()+mixes)] if mix_available() else "%s 查看搭配"%BINDINGS.label("alchemy")
	if guided_departure():
		route.text="药包已收好 · 回村交给广场上的村民\n%s 回村交药  ·  %s"%[BINDINGS.label("herb_return"),action]
		route.show()
		return
	var title:=hunt_tip()
	if field.portal_ready:
		var offset:Vector2=field.portal_position-field.player.position
		var direction:=route.bearing(offset) if offset.length()>=60 else "按 %s 查看挑战"%BINDINGS.label("interact")
		title="首领门  ·  "+direction+("  ·  可先拾经验球选符文" if field.level<3 else "  ·  庄园主")
		if field.level<3 and not mix_available():
			var nearby:=_orb_hint()
			action=nearby if not nearby.is_empty() else "击倒小怪，拾取经验球升级"
		if field.hp<field.max_health()*0.75:
			title="首领门  ·  "+direction+"  ·  升级可回满血"
	elif field.save.get_value("trial","retry",false):
		if field.world_events and field.world_events.state==field.world_events.State.ACTIVE:
			title="正在调查 · 结束后首领门才会显形"
		else:
			title="再战 · 首领门约 %d 秒后显形"%ceili(8.0-hunt_seconds) if hunt_seconds<8.0 else "再战 · 首领门即将显形"
	elif not field.boss_gate_progress.completed.is_empty():
		title=hunt_tip()
	elif field.world_events:
		var ev=field.world_events
		if ev.has_navigation_marker():
			title="调查异变 · "+_trail(field.player.position,ev,"白根取样架")
		else:
			title=search_hint(ev.distance_due-ev.walked)
		if not mix_available(): action="%s 滴试图鉴"%BINDINGS.label("journal")
	var retry:bool=field.save.get_value("trial","retry",false)
	if retry and field.quality_battle.active.is_empty(): action="%s 可一键调两招"%BINDINGS.label("alchemy")
	var next:=ready_partner_hint()
	if next!="": action=next
	if field.portal_ready and field.level<3 and field.quality_battle.active.size()<2 and mix_available():
		action="单药挑战风险高 · %s 调和不扣库存"%BINDINGS.label("alchemy") if not field.quality_battle.active.is_empty() else "%s 先调两招 · 不扣库存"%BINDINGS.label("alchemy")
	route.text=title+"\n"+action+("  ·  %s 回村交药" if field.save.get_value("trial","bundle",false) and not field.save.get_value("trial","seal",false) else "  ·  %s 撤离")%BINDINGS.label("herb_return")
	# Let a player deliberately skipping the rack know exploration is counting.
	if not retry and not field.portal_ready and hunt_seconds>=HUNT_LIMIT-60.0 and field.boss_gate_progress.completed.is_empty():
		if not field.world_events or field.world_events.state!=field.world_events.State.ACTIVE:
			if has_spring() and field.level<3:
				route.text+="\n不查白根 · 需升到 3 级并探索满 150 秒"
			elif hunt_seconds<HUNT_LIMIT:
				route.text+="\n不查白根也可开门 · 再探索 %d 秒"%ceili(HUNT_LIMIT-hunt_seconds)
			else:
				route.text+="\n探索完成 · 选完符文后往开阔处走"
	if retry:
		var rack:=_white_root_clue()
		if not rack.is_empty(): route.text+="\n"+rack

static func _remaining_distance(pixels: float) -> String:
	return ROUTE.COMPASS.format_distance(pixels / ROUTE.PIXELS_PER_METER)

# Before placement this is accumulated travel, never a bearing to a hidden site.
static func search_hint(remaining:float) -> String:
	if remaining>0:
		return "任意方向步行 · 再走约 %s 发现线索"%_remaining_distance(remaining)
	return "继续步行 · 正在寻找线索"
