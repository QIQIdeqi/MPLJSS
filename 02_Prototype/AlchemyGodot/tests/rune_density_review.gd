extends SceneTree

# GPU review: --fixed-fps 60 --script res://tests/rune_density_review.gd -- --capture-dir=<absolute path>
# Same arena, hosts and three sockets. Keep burst in every set, then compare
# split/bounce, rapid/fan and damage/cooldown without changing the item count.
const LOG := preload("res://tests/base_rune_matrix.gd").RuntimeErrors
const ENEMY := preload("res://scripts/field_enemy.gd")
const CATALOG := preload("res://scripts/skills/quality_rune_catalog.gd")
const HOSTS := ["sk_soul_needle","sk_condensing_tube","sk_spirit_gel","sk_dual_chamber_needle","sk_cinder_moths"]
const CASES := ["three","three_paths","three_stats"]
const HOST_SOCKETS := 3
const FPS := 60
const STEP := 1.0/FPS
const FRAMES := 18*FPS
const FIRST := 90 # 1.5s, before even the fastest natural recast with quick I.
const GAP := 6
const COMMON := 27
const OFFSETS := [
	Vector2(100,0),Vector2(111,-54),Vector2(114,53),Vector2(162,-19),Vector2(177,31),
	Vector2(183,-89),Vector2(174,93),Vector2(228,-47),Vector2(250,13),Vector2(233,67),
	Vector2(63,-135),Vector2(-81,-98),Vector2(-152,-17),Vector2(-116,88),Vector2(24,131),
]

var failures := 0
var logger := LOG.new()
var folder := ""
var csv: FileAccess
var stage

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("DENSITY_FAIL ",message)

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			folder = arg.trim_prefix("--capture-dir=")
	if not folder.is_empty():
		if DisplayServer.get_name()=="headless" or not folder.is_absolute_path() or DirAccess.make_dir_recursive_absolute(folder)!=OK:
			printerr("Capture needs a graphical renderer and a writable absolute directory")
			quit(2)
			return
		csv = FileAccess.open(folder.path_join("rune-density-frames.csv"),FileAccess.WRITE)
		if not csv:
			quit(2)
			return
		csv.store_line("case,frame,seconds,live_rune_fx,rune_flight_fx,hd_rune_nodes,hd_skill_nodes,hits,damage")
	OS.add_logger(logger)
	for mode in CASES:
		await _run_case(mode)
	if csv:
		csv.close()
	OS.remove_logger(logger)
	print("RUNE_DENSITY failures=%d engine_errors=%d" % [failures,logger.errors])
	quit(0 if failures+logger.errors==0 else 1)

func _setup(mode: String) -> void:
	seed(102453)
	stage = load("res://scenes/skill_test_stage.tscn").instantiate()
	root.add_child(stage)
	stage._build_panel.hide()
	stage._panel.hide()
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage.test_basic_attack = false
	stage.crit_chance = 0.0
	var bindings := []
	for host in HOSTS:
		var keys := ["split","bounce","burst"]
		if mode=="three_paths":
			keys = ["rapid","orbit" if host=="sk_cinder_moths" else "volley","burst"]
		elif mode=="three_stats":
			keys = ["damage_up","quick","burst"]
		_check(keys.size()==HOST_SOCKETS and CATALOG.socket_count(host,false)==HOST_SOCKETS,mode+" three sockets "+host)
		for i in keys.size():
			_check(CATALOG.supports(host,keys[i]),host+"/"+keys[i])
			bindings.append({"host":host,"rune":keys[i],"slot":i,"level":1})
	_check(stage.configure_quality_test(HOSTS,bindings,1,false,false),mode+" equip")
	var battle = stage.quality_battle
	battle.recipe = {}
	_check(not stage._tool_active() and battle.active==HOSTS and stage.critical_chance()==0.0,mode+" core setup")
	_check(battle.runes.instances.size()==HOSTS.size()*HOST_SOCKETS and battle.runes.talent_ranks.is_empty(),mode+" slots and talents")
	for binding in bindings:
		var slots: Array = battle.runes.slots[binding.host]
		_check(slots.size()==HOST_SOCKETS and battle.runes.instances.get(slots[binding.slot],{}).get("rune")==binding.rune,
				mode+" active socket "+str(binding))
	# Same live slime actors as the arena pursuit. Freeze only their approach,
	# and use a large health pool to avoid depleting the field faster in one case.
	for e in stage.enemies:
		e.body.free()
	stage.enemies.clear()
	stage._temporary_layout = true
	for offset in OFFSETS:
		var body := ENEMY.new()
		body.setup(ENEMY.Kind.SLIME,stage.player.movement_bounds,stage.PURSUER_ART)
		body.position = stage.player.position+offset
		stage.actors.add_child(body)
		body.set_physics_process(false)
		stage.enemies.append({"body":body,"hp":100000.0,"max_hp":100000.0,"boss":false,"elite":false,"anchored":false})
	await process_frame

func _run_case(mode: String) -> void:
	await _setup(mode)
	var battle = stage.quality_battle
	var q = battle.runes
	var active: Array[int] = []
	var flights: Array[int] = []
	var rendered: Array[int] = []
	var skill_fx: Array[int] = []
	var opening_peak := -1
	var peak_frame := -1
	var history := {}
	var shots := {}
	var before_hits := 0
	var before_damage := 0.0
	var distinct := {}
	var capture := not folder.is_empty()
	for index in FRAMES:
		stage._physics_process(STEP)
		# Exclude completed, expired and not-yet-started effects. Render-cap
		# ghosts don't enter live_visuals, even though they can still hit.
		var count := 0
		var flying := 0
		for item in q.live_visuals:
			if item.state.finished or item.start>q.clock or item.end<=q.clock:
				continue
			count += 1
			if item.event in ["path_flight","path_orbit"]:
				flying += 1
			distinct[item.event] = true
		active.append(count)
		flights.append(flying)
		if capture:
			await RenderingServer.frame_post_draw
			var nodes := 0
			var original := 0
			for child in stage.hd_view.world_view.attack_effects.get_children():
				if child.is_queued_for_deletion() or not child is Node3D or not child.is_visible_in_tree():
					continue
				var id := str(child.get_meta("skill_id",""))
				if id=="quality_rune_fx" and not child.art.state.get("finished",false):
					nodes += 1
				elif id in HOSTS or id=="quality_contact_fx":
					original += 1
			rendered.append(nodes)
			skill_fx.append(original)
			csv.store_line("%s,%d,%.5f,%d,%d,%d,%d,%d,%.3f" % [mode,index+1,(index+1)*STEP,count,flying,nodes,original,stage.build_hits-before_hits,stage.build_damage-before_damage])
			before_hits = stage.build_hits
			before_damage = stage.build_damage
		var observed := rendered[index] if capture else count
		if index<FIRST and observed>opening_peak:
			opening_peak = observed
			peak_frame = index
		if capture and index<FIRST+GAP:
			var frame := root.get_texture().get_image()
			history[index] = frame
			history.erase(index-GAP-1)
			if index==COMMON:
				shots.common = frame
			if index==peak_frame:
				shots.before = history[maxi(0,index-GAP)]
				shots.peak = frame
			if index==peak_frame+GAP:
				shots.after = frame
		if not capture and index%12==11:
			await process_frame
	_check(opening_peak>0 and active.size()==FRAMES and stage.build_hits>0,mode+" cast or FX absent")
	_check(distinct.has("path_burst"),mode+" common burst missing")
	if mode=="three_paths":
		_check(distinct.has("path_flight") and distinct.has("path_orbit"),mode+" fan/orbit effects missing")
	_check(battle.beat==0 and battle.window_left==0 and not stage.test_basic_attack,mode+" resonance/basic attack")
	_check(stage.enemies.size()==OFFSETS.size() and stage.enemies.all(func(e): return e.hp>0),mode+" target count")
	for host in HOSTS:
		_check(stage.build_casts.get(host,0)>=2,mode+" multiple casts "+host)
	_check(absf(q.clock-FRAMES*STEP)<.001,mode+" clock "+str(q.clock))
	var summary := {"case":mode,"fps":FPS,"frames":FRAMES,"enemies":stage.enemies.size(),
		"runes_per_host":HOST_SOCKETS,"equipped":q.instances.size(),
		"casts":stage.build_casts,"hits":stage.build_hits,"damage":stage.build_damage,
		"rune_fx":_stats(active),"flight_fx":_stats(flights),"events":distinct.keys(),
		"opening_peak":opening_peak,"opening_frame":peak_frame+1,"common_frame":COMMON+1}
	if capture:
		summary.hd_rune_nodes = _stats(rendered)
		summary.hd_skill_nodes = _stats(skill_fx)
		_check(shots.size()==4,mode+" four captures")
		for key in shots:
			var path := folder.path_join("density-%s-%s.png" % [mode,key])
			_check(shots[key].save_png(path)==OK,path)
	print("RUNE_DENSITY_CASE ",JSON.stringify(summary))
	stage.free()
	await process_frame

func _stats(samples: Array[int]) -> Dictionary:
	var ordered := samples.duplicate()
	ordered.sort()
	var total := 0
	var occupied := 0
	for value in samples:
		total += value
		if value>0:
			occupied += 1
	return {"mean":snappedf(float(total)/samples.size(),.001),"p95":ordered[ceili(.95*ordered.size())-1],
		"peak":ordered.back(),"active_frames":occupied,"frame_sum":total}
