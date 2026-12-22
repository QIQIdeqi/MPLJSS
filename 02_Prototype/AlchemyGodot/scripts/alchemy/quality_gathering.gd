extends Node

const BINDINGS := preload("res://scripts/settings/controls.gd")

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
var field
var sites: Array = []
var labels: Array[Label] = []
var material_ids: Array = []
var target := ""
var eligible_kills := 0
var paid := 0
var origin := Vector2.ZERO
var first_chunk := Vector2i.ZERO
var landmarks: SITES
var layer := Control.new()
var status := Label.new()
var errand := false
var revisit := false
var road := false
var patrol := false
var witness
var tracking := false
var first_trip := false
var route := Label.new()
const WATCH_RADIUS := 540.0
const WATCH_GOAL := 8
var ward := 0
var trace := 0
var hunt_seconds := 0.0
const HUNT_LIMIT := 150.0
const CLUES := ["查验苔叶","追踪冷雾","辨认露珠"]

func _streamed() -> bool:
	return field.is_infinite_field() or field.has_method("is_campaign_stream")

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
	target = String(state.get("target", field.profile_store.tracked_quality_material()))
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
			if sites.size()!=3: sites = [{},{},{}]
		# Later trips retain the regular optional gathering sites.
		hunt_seconds=clampf(state.get("hunt_seconds",0.0),0.0,HUNT_LIMIT)
		trace=clampi(int(state.get("trace",0)),0,2)
		ward = clampi(int(state.get("ward",0)),0,WATCH_GOAL)
	tracking = id in ["manor_03","pilgrimage_04","capital_05"] and field.save.has_section_key("trial","starter")
	if errand or revisit or road or tracking or patrol:
		route.show()
		route.position = Vector2(24,218)
		route.mouse_filter = Control.MOUSE_FILTER_IGNORE
		route.add_theme_font_size_override("font_size",16)
		route.add_theme_color_override("font_color",Color("ffdf98"))
		var plate := StyleBoxFlat.new()
		plate.bg_color = Color("311e14ed")
		plate.border_color = Color("edbf78")
		plate.border_width_left = 3
		plate.set_content_margin_all(9)
		plate.set_corner_radius_all(5)
		route.add_theme_stylebox_override("normal",plate)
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
		witness.setup(field,layer)
	status.position = Vector2(32,111)
	_style(status, target)
	status.add_theme_font_size_override("font_size",15)
	for i in material_ids.size():
		var marker := Label.new()
		_style(marker, material_ids[i])
		layer.add_child(marker)
		labels.append(marker)
		marker.hide()
	if SITES.ART.enabled():
		landmarks = SITES.new()
		landmarks.setup(self)
	if has_spring():
		var marker:Label=labels[0]
		marker.add_theme_color_override("font_color",Color("97fff4"))
		if landmarks and not preload("res://scripts/settings/graphics.gd").workshop_low_flash(field.get_node_or_null("/root/GameSettings")):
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
	sites[0].harvested=true
	labels[0].hide()
	if landmarks: landmarks.remove_site(0)
	field.run_manager.collect_material(material_ids[0],1)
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
		clue="雾泉在%s方 %d 步"%[_bearing(offset),ceili(offset.length()/32)] if offset.length()>REACH else "按 %s 查验雾泉"%BINDINGS.label("interact")
	var prefix:="可选取样 · " if field.save.has_section_key("trial","spring") else "查水情 · "
	# An event or an open gate can dismiss the normal route. Never reuse its stale text.
	route.text=(route.text+"\n" if route.visible else "")+prefix+clue
	route.show()
	route.reset_size()

func _physics_process(_delta: float) -> void:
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
	if patrol:
		_patrol_route(here)
	elif tracking:
		route.visible=not field.portal_ready and field.boss_gate_progress!=null
		if route.visible:
			route.text="追踪首领 · 已解决 %d 处 · %s 地图\n%s"%[field.boss_gate_progress.completed.size(),BINDINGS.label("world_map"),_trail(here,field.world_events,"线索") if field.world_events else "寻找下一个区域"]
	elif road:
		_road_route(here)
	elif revisit:
		_revisit_route()
	elif errand:
		if first_trip: _update_route(here)
		else:
			if not field.portal_ready and not get_tree().paused and not field.ended:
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
				for dist in [520,360,220,108]:
					for turn in 16:
						var point:Vector2=here+Vector2.RIGHT.rotated(direction+turn*TAU/16)*dist
						if field._gate_walk_clear(here,point):
							site.position=point
							break
					if site.has("position"): break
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
		var near := here.distance_to(at) <= REACH
		marker.visible = here.distance_to(at) < 400.0
		if marker.visible:
			var material: String = material_ids[i]
			marker.text = ("" if landmarks else "◇ ") + String(LANDMARKS[material])
			if near:
				marker.text = "[%s] 采集 %s · %s（%s）" % [BINDINGS.label("interact"), LANDMARKS[material], MATERIALS.name_of(material), MATERIALS.QUALITY_NAMES[MATERIALS.quality_of(material)]]
			if i==0 and has_spring():
				marker.text="[%s] 查验雾泉"%BINDINGS.label("interact") if near else "雾泉  ·  黑斑从矿皮下渗出"
			if first_trip and i==1 and not _clear_vein():
				marker.text="白霜矿皮  ·  驱散附近魔物 %d/%d"%[ward,WATCH_GOAL]
			if first_trip and i==2:
				marker.text=("[%s] "%BINDINGS.label("interact") if near else "")+CLUES[trace]
			if landmarks:
				continue # Place after the camera has moved for this frame.
			var screen: Vector2 = field.hd_view.screen_at(at) if is_instance_valid(field.hd_view) else field.actors.get_global_transform_with_canvas() * at
			marker.position = screen - Vector2(marker.size.x * 0.5,25)

	_spring_hint(here)
	if road or revisit or errand or tracking or patrol:
		_event_route(here,_delta)
		# The live event tracker adds both a deadline and a mastery timer.
		var ev=field.world_events
		route.position.y=264 if ev and ev.state in [ev.State.ACTIVE,ev.State.RESULT] else 218
		route.reset_size()

var stalled_at:=Vector2.INF
var blocked_seconds:=0.0
func _patrol_route(here:Vector2) -> void:
	route.show()
	var done:int=field.boss_gate_progress.completed.size()
	if done>=2:
		route.text="队长已脱险 · 即将为伤员包扎"
		return
	var events=field.world_events
	var title:="巡逻小路  1/2 · 找哨兵，查验路标" if done==0 else "巡逻小路  2/2 · 清除围堵的魔物"
	var action:="沿任意方向前行，寻找巡逻标记"
	if events: action=_trail(here,events,"哨点" if done==0 else "呼救处")
	route.text=title+"\n"+action+("\n%s 调和 · %s 手记"%[BINDINGS.label("alchemy"),BINDINGS.label("journal")] if mix_available() else "")

func _trail(here:Vector2,events,label:String) -> String:
	if not events.has_navigation_marker() or (events.has_method("quiet_offer") and events.quiet_offer()):
		var remaining:float=events.distance_due-events.walked
		return "继续探路 · 约 %d 步"%ceili(remaining/32) if remaining>0 else "向前探索，寻找下一处线索"
	var offset:Vector2=events.navigation_target()-here
	if events.offer_caption()!="":
		if events.offer_caption().begins_with("滴试"):
			if offset.length()<=events.USE_RADIUS: return "按 %s 取样，可滴试或直接行动"%BINDINGS.label("interact")
			return "%s · %s方 %d 步"%[events.offer_caption(),_bearing(offset),ceili(offset.length()/32)]
		if offset.length()<=events.USE_RADIUS: return "按 %s 调查%s"%[BINDINGS.label("interact"),label]
		return "%s在%s方 %d 步"%[label,_bearing(offset),ceili(offset.length()/32)]
	var goal:String=events.objective()
	if offset.length()>480: return "返回事件中心 · %s方 %d 步"%[_bearing(offset),ceili(offset.length()/32)]
	return goal

func _event_route(here:Vector2,delta:float) -> void:
	var events=field.world_events
	if first_trip or not events or not events.has_navigation_marker() or (events.has_method("quiet_offer") and events.quiet_offer()):
		blocked_seconds=0
		return
	var step:Dictionary=events.field_step(here,BINDINGS.label("interact"))
	if not step.is_empty():
		var line:String=step.text
		if step.has("offset"):
			var offset:Vector2=step.offset
			line+=" · %s方 %d 步"%[_bearing(offset),ceili(offset.length()/32)]
		if errand and not first_trip and not field.portal_ready:
			line="调查黑雾  %d/3 · "%events.done.count(true)+line if events.kind==events.C.Kind.INTERACT else line
			if has_spring(): line+="\n查完还需验泉，或升到 3 级"
		if patrol: line=route.text.get_slice("\n",0)+"\n"+line
		if road and _road_sampled() and not field.portal_ready:
			line="石样感应 %d / %d · "%[field.boss_gate_progress.completed.size(),field.road_goal()]+line
			line+="\n%s 撤离 · %s 手记"%[BINDINGS.label("herb_return"),BINDINGS.label("journal")]
		elif road and route.visible and not field.portal_ready: line+="\n"+route.text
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
	if (errand or revisit or road or patrol) and event is InputEventKey and event.pressed and not event.echo and field.stage_active and not field.ended and not field.world_controls_blocked() and not get_tree().paused:
		if (not first_trip or sites[1].get("harvested",false)) and BINDINGS.pressed(event,"alchemy") and not field.player.locked:
			get_viewport().set_input_as_handled()
			var page=preload("res://scripts/novice_page.gd").new()
			field.get_node("Interface").add_child(page)
			page.mix(self)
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
		if site.has("position") and not site.get("harvested",false) and field.player.position.distance_to(site.position) <= REACH:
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
					site.erase("position")
					labels[i].hide()
					if landmarks: landmarks.remove_site(i)
					field.show_pickup_notice("发现叶脉上的冷雾，沿雾找水。" if trace==1 else "发现结露的苔丛。记住，真露珠会泛蓝光。")
					field._queue_quality_checkpoint()
				return
			site.harvested = true
			if first_trip:
				field.run_manager.collect_material(material_ids[i],1)
				field.record_greyford("herb",{"step":i+1,"material":material_ids[i]})

				field._queue_quality_checkpoint()
				route.modulate = Color("75ffca")
				route.create_tween().tween_property(route,"modulate",Color.WHITE,0.55)
			else:
				_spawn(site.position, material_ids[i],"site_%d" % i)
				if road and i==0 and not field.portal_ready and not field.locate_road_gate(field.player.position):
					field.show_pickup_notice("石样微热 · 查完 %d 处事件定位首领门，进门生命至少 65%%。"%field.road_goal())
				if revisit or road: field._queue_quality_checkpoint()
			labels[i].hide()
			if landmarks:
				landmarks.remove_site(i)
			get_viewport().set_input_as_handled()
			return

func finish_dew():
	if not first_trip or trace!=2 or sites[2].get("harvested",false): return
	sites[2].harvested=true
	labels[2].hide()
	if landmarks: landmarks.remove_site(2)
	field.run_manager.collect_material("dew",1)
	field.record_greyford("herb",{"step":3,"material":"dew"})
	field.save.set_value("trial","foraged",true)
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

func _update_route(here: Vector2) -> void:
	var i:=0
	while i<sites.size() and sites[i].get("harvested",false): i+=1
	if i==3: return
	var site: Dictionary=sites[i]
	var title:String=["找湿地雾苔","取白霜矿皮里的硝霜",CLUES[trace]+"  %d/3"%(trace+1)][i]
	if not site.has("position"):
		# Pick one reachable bearing from the expedition seed. Never move it to follow the player.
		var heading:=float((str(field.terrain_seed)+"/herb/"+str(i)+"/"+str(trace)).hash()%360)*PI/180.0
		for radius in ([360,260,160,60] if i==0 else [1540,1260,950,700,480,300,180,80]):
			for turn in 16:
				var at:Vector2=here+Vector2.RIGHT.rotated(heading+turn*TAU/16)*radius
				if field._gate_walk_clear(here,at):
					site.position=at
					break
			if site.has("position"): break
		if not site.has("position"):
			route.text=title+"\n走到开阔处寻找"
			return
		field._queue_quality_checkpoint()
	var offset: Vector2 = site.position-here
	var direction:=_bearing(offset)
	var action := "按 %s 采集，直接入袋" % BINDINGS.label("interact") if offset.length()<=REACH else "往%s走  ·  距离 %d 步" % [direction,ceili(offset.length()/32)]
	if i==1 and not _clear_vein():
		if offset.length()<=WATCH_RADIUS:
			action="在矿皮旁击退魔物  %d/%d"%[ward,WATCH_GOAL]
		var alternative:=_event_hint()
		title="白霜矿皮  ·  "+("或完成区域事件" if alternative.is_empty() else "或"+alternative)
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

func _road_route(here:Vector2) -> void:
	var lines:=PackedStringArray()
	if not _road_sampled():
		var site:Dictionary=sites[0]
		if site.has("position"):
			var delta:Vector2=site.position-here
			lines.append("按 %s 取断层石样"%BINDINGS.label("interact") if delta.length()<=REACH else "断层石堆 · %s方 %d 步"%[_bearing(delta),ceili(delta.length()/32)])
	if mix_available():
		lines.append("按 %s 调和 · 仅本次探险"%BINDINGS.label("alchemy"))
	elif field.quality_battle.field_mix.size()==1 and field.quality_battle.active.size()<4:
		lines.append("采样或完成事件，可再调一招")
	if not field.portal_ready and field.boss_gate_progress:
		var count:int=field.boss_gate_progress.completed.size()
		if _road_sampled() and field.world_events:
			lines.insert(0,"石样感应 %d / %d · "%[count,field.road_goal()]+_trail(here,field.world_events,"事件"))
		else:
			lines.append("已完成 %d 处 · 取样可缩至 %d 处  [%s] 地图"%[count,field.road_goal(),BINDINGS.label("world_map")])
	if not _road_sampled() and sites.size()>1 and sites[1].get("harvested",false): lines.append("%s 撤离"%BINDINGS.label("herb_return"))
	if _road_sampled():
		lines.append("%s 带石样回村给广场村民看"%BINDINGS.label("herb_return") if not field.save.get_value("trial","road_report",false) else "%s 撤离"%BINDINGS.label("herb_return"))
	route.visible=not lines.is_empty()
	route.text="\n".join(lines)

func _revisit_route() -> void:
	var events=field.world_events
	route.visible=field.boss_gate_progress!=null and not (events and events.has_navigation_marker() and events.offer_caption().is_empty())
	if not route.visible: return
	var count:int=field.boss_gate_progress.completed.size()
	var goal:="首领门已开" if field.portal_ready else "调查不同区域  %d/2"%count
	var action:=_event_hint()
	if mix_available():
		action="按 %s 调和  ·  仅本次探险"%BINDINGS.label("alchemy")
	elif field.quality_battle.field_mix.size()==1 and field.quality_battle.active.size()<4:
		action="采一份样本或完成事件，再调一招"
	elif action.is_empty():
		action=_trail(field.player.position,events,"线索") if events else "往新区域走，寻找事件"
	route.visible=not field.portal_ready or mix_available()
	route.text=goal+"\n"+action

func mix_available() -> bool:
	var battle=field.quality_battle
	if battle.active.size()>=4: return false
	if revisit or road or patrol:
		return battle.field_mix.is_empty() or (battle.field_mix.size()==1 and (sites.any(func(site): return site.get("harvested",false)) or (field.boss_gate_progress and not field.boss_gate_progress.completed.is_empty())))
	return battle.field_mix.is_empty() or (battle.field_mix.size()==1 and not first_trip and (field.save.get_value("trial","retry",false) or field.level>=3 or (field.boss_gate_progress!=null and not field.boss_gate_progress.completed.is_empty())))

func mix_options() -> Array:
	var options:=[]
	if mix_available():
		var formulas:Array=field.quality_battle.FIELD_FORMULAS.duplicate()
		if (revisit or road or patrol) and "sk_thunder_salt" in field.quality_battle.active:
			formulas.erase("sk_mist_flask")
			formulas.push_front("sk_mist_flask")
		for id in formulas:
			if id not in field.quality_battle.active:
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
	route.modulate=Color("91ffbf")
	route.create_tween().tween_property(route,"modulate",Color.WHITE,0.65)
	return true

func _bearing(offset: Vector2) -> String:
	return ["右","右下","下","左下","左","左上","上","右上"][posmod(roundi(offset.angle()*4/PI),8)]

func _event_hint() -> String:
	var events=field.world_events
	if events and events.has_method("quiet_offer") and events.quiet_offer():
		return ""
	if not events or not events.has_navigation_marker() or events.offer_caption().is_empty(): return ""
	var delta:Vector2=events.navigation_target()-field.player.position
	if delta.length()<=events.USE_RADIUS: return "按 %s 开启事件"%BINDINGS.label("interact")
	return "事件在%s方 %d 步"%[_bearing(delta),ceili(delta.length()/32)]

func hunt_tip() -> String:
	if field.portal_ready: return "首领门已开。靠近后再决定是否挑战。"
	if field.save.get_value("trial","retry",false): return "上次的雾痕还在。整备药剂，首领门会自行显形。"
	if not field.boss_gate_progress.completed.is_empty():
		return "查验雾泉或升到 3 级，让雾痕显形。" if has_spring() else "雾痕已汇合，首领门即将显形。"
	if has_spring(): return "可先验泉，或自由探索，找到标记后调查渗漏点。"
	return "任意方向探索，出现标记后靠近按 %s 调查。"%BINDINGS.label("interact")

func _gate_reason() -> String:
	if field._rune_reward_due(): return ""
	if field.save.get_value("trial","retry",false):
		return "retry" if hunt_seconds>=8.0 else ""
	# Don't pull the player out of an active investigation, even on the long route.
	if field.world_events and field.world_events.state==field.world_events.State.ACTIVE: return ""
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
			route.modulate=Color("69e8ff")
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
	return "经验球 · %s方 %d 步 · 经验 %d/%d"%[_bearing(nearest),ceili(nearest.length()/32),field.xp,field.xp_needed()]

func _hunt_route():
	var mixes:int=field.quality_battle.field_mix.size()
	var action:String="%s 野外调和  %d/%d"%[BINDINGS.label("alchemy"),mixes,mini(2,4-field.quality_battle.active.size()+mixes)] if mix_available() else "%s 查看搭配"%BINDINGS.label("alchemy")
	var title:=hunt_tip()
	if field.portal_ready:
		var offset:Vector2=field.portal_position-field.player.position
		var direction:="往%s走 %d 步"%[_bearing(offset),ceili(offset.length()/32)] if offset.length()>=60 else "按 %s 查看挑战"%BINDINGS.label("interact")
		title="首领门  ·  "+direction+("  ·  可先拾经验球选符文" if field.level<3 else "  ·  庄园主")
		if field.level<3 and not mix_available():
			var nearby:=_orb_hint()
			action=nearby if not nearby.is_empty() else "击倒小怪，拾取经验球升级"
		if field.hp<field.max_health()*0.75:
			title="首领门  ·  "+direction+"  ·  升级可回满血"
	elif field.save.get_value("trial","retry",false):
		title="再战 · 已记下首领门的位置"
	elif not field.boss_gate_progress.completed.is_empty():
		title=hunt_tip()
	elif field.world_events:
		var ev=field.world_events
		if ev.has_navigation_marker():
			title="调查异变 · "+_trail(field.player.position,ev,"渗漏点")
		else:
			title=search_hint(ev.distance_due-ev.walked)
		if not mix_available(): action="%s 手记"%BINDINGS.label("journal")
	route.text=title+"\n"+action+("  ·  %s 回村交药" if field.save.get_value("trial","bundle",false) and not field.save.get_value("trial","seal",false) else "  ·  %s 撤离")%BINDINGS.label("herb_return")

# Before placement this is accumulated travel, never a bearing to a hidden site.
static func search_hint(remaining:float) -> String:
	if remaining>0:
		return "任意方向步行 · 再走约 %d 步发现线索"%ceili(remaining/32.0)
	return "继续步行 · 正在寻找线索"
