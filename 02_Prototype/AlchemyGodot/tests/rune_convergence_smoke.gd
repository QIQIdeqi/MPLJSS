extends SceneTree

const LOG := preload("res://tests/base_rune_matrix.gd").RuntimeErrors
const CATALOG := preload("res://scripts/skills/quality_rune_catalog.gd")
const STEP := 1.0 / 60.0
const FLASK := "sk_blast_flask"
var stage
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("CONVERGENCE_FAIL ",label)

func _equip(host: String, keys: Array, tier := 1) -> void:
	var bind := []
	for id in keys:
		bind.append({"host":host,"rune":id,"level":tier,"slot":bind.size()})
	_check(stage.configure_rune_trial(host,bind,false,"group",false,false),"equip "+host)
	stage.rune_fx.clear()
	stage.trace.clear()
	for i in stage.enemies.size():
		var e: Dictionary = stage.enemies[i]
		e.hp = 1000.0
		e.max_hp = e.hp
		e.body.position = stage.player.position + Vector2(112,24*i)

func _step(frames: int) -> void:
	for i in frames:
		stage.advance_combat_skills(STEP,false)

func _loss(i: int) -> float:
	return 1000.0-float(stage.enemies[i].hp)

func _edges() -> void:
	_equip(FLASK,["area_up"])
	_step(30)
	var rt = stage.test_skills().runtime_for(FLASK)
	_check(is_equal_approx(_loss(1),rt.damage()),"扩域不会额外追加伤害")

func _muzzle() -> void:
	var hero: Vector2 = stage.player.position
	_equip("sk_soul_needle",["cast_range"],3)
	var rt = stage.test_skills().runtime_for("sk_soul_needle")
	for i in stage.enemies.size():
		stage.enemies[i].body.position = hero+Vector2(rt.range_px()*1.12+i*8,0)
	_step(2)
	var states: Array = stage.test_skills().active
	_check(states.size()==1 and states[0].origin==hero and _loss(0)==0.0,"extended range launches at caster")
	_step(72)
	_check(_loss(0)>0 and stage.build_hits==1,"needle reaches beyond original range once")

func _orbits() -> void:
	for host in CATALOG.WHITELIST.orbit:
		var bolt: bool = host=="magic_bolt"
		for paired in [false,true]:
			var label := str([host,paired])
			_equip(host,["orbit","film"] if paired else ["orbit"])
			stage.player.facing = stage.player.Facing.RIGHT
			var hero: Vector2 = stage.player.position
			for i in stage.enemies.size():
				stage.enemies[i].body.position = hero + Vector2((122 if bolt else 205) if i==0 else 1024+i*30,0)
			if bolt:
				stage._try_basic_bolt()
			_step(5)
			var arcs: Array = stage.rune_fx.filter(func(f):return f.event=="path_orbit")
			_check(arcs.size()==1,label+" one live trail")
			if arcs.size()!=1:
				continue
			var trail: Dictionary = arcs[0].state
			var states: Array = stage.basic_projectiles if bolt else stage.test_skills().active
			var moving: Array = states.filter(func(s):return s.get("circling",false))
			_check(moving.size()==1,label+" cast bound to orbit")
			if moving.size()!=1:
				continue
			var s: Dictionary = moving[0]
			# Move a bystander into the arc only after target acquisition.
			stage.enemies[1].body.position = hero+Vector2(0,-96)
			if CATALOG.CHART.number(host)==7:
				_step(32)
				_check(trail.finished and s.finished and s.has("orbit_from") and s.phase==3
						and _loss(1)>0 and is_zero_approx(_loss(0)),label+" orbit feeds drill teeth")
				continue
			if not paired:
				stage.enemies[2].body.position = hero+Vector2(76,-56)
				for i in 51:
					if bolt:
						stage.advance_basic_projectiles(STEP)
					_step(1)
				_check(trail.finished and s.finished and not s.has("orbit_from") and _loss(1)>0
						and is_zero_approx(_loss(0)) and is_zero_approx(_loss(2))
						and stage.build_hits==1,label+" solo first contact only "+str([stage.build_hits,_loss(0),_loss(1),_loss(2)]))
				if host=="sk_soul_needle":
					_check(is_equal_approx(_loss(1),stage.test_skills().runtime_for(host).damage()),"solo needle deals a main hit")
				continue
			for i in 25:
				if bolt:
					stage.advance_basic_projectiles(STEP)
				_step(1)
			_check(not s.get("circling",false) and s.has("orbit_from")
					and Vector2(s.orbit_from).distance_to(hero+Vector2(96,0))<.1,label+" exits on target side")
			_check(_loss(1)>0.0,label+" graze")
			if host=="sk_soul_needle":
				_check(is_equal_approx(_loss(1),stage.test_skills().runtime_for(host).damage()*.3),label+" graze scales once")
			if not bolt:
				_check(is_same(trail.carrier,s),label+" same head leaves rim")
			for i in 57:
				if bolt:
					stage.advance_basic_projectiles(STEP)
				_step(1)
			_check(not stage.rune_fx.any(func(f):return f.event=="path_release"),label+" no second launch")
			if host in ["magic_bolt","sk_soul_needle","sk_fireball"]:
				_check(_loss(0)>0.0,label+" arrives")
				var hits: Array = stage.trace.filter(func(e):return e[0]=="damage" and e[1]==0)
				_check(hits.size()==1,label+" exactly one main hit")

func _auto_lanes() -> void:
	for host in CATALOG.WHITELIST.orbit:
		_equip(host,["orbit"],2)
		for i in stage.enemies.size():
			stage.enemies[i].body.position = stage.player.position + Vector2(60 if i==0 else 900+i*25,0)
		if host=="magic_bolt":
			stage._try_basic_bolt()
		for frame in 51:
			stage.advance_basic_projectiles(STEP)
			_step(1)
		_check(stage.build_hits==0 and stage.rune_fx.any(func(f):return f.event=="path_orbit" and f.state.finished)
				and stage.basic_projectiles.is_empty() and stage.test_skills().active.is_empty(),host+" full turn misses cleanly")
	for host in CATALOG.WHITELIST.volley:
		var repeat: bool = CATALOG.supports(host,"rapid")
		var bindings := [{"host":host,"rune":"volley","slot":0,"level":1}]
		if repeat:
			bindings.append({"host":host,"rune":"rapid","slot":1,"level":1})
		_check(stage.configure_rune_trial(host,bindings,false,"auto",false,false),host+" auto fan setup")
		stage.rune_fx.clear()
		stage.trace.clear()
		if host=="magic_bolt":
			stage._try_basic_bolt()
		var number := CATALOG.CHART.number(host)
		if number==44:
			# The gap between the two beams is safe. Keep both wing targets
			# and put a spare dummy on one rail for the native hit.
			var rail: float = stage.test_skills().runtime_for(host).radius_px()
			stage.enemies[3].body.position.y += rail
		# A wide native strike can hit a wing first. Its rapid fan then aims
		# at that wing, so validate both launches as well as the first two hits.
		for frame in 82:
			if number==128 and frame>=24:
				# Make the middle target walk under the armed crystal.
				var walker: Dictionary = stage.enemies[0]
				walker.body.position = Vector2(walker.body.position).move_toward(stage.player.position,120.0*STEP)
			stage.advance_basic_projectiles(STEP)
			_step(1)
			if frame==13 and number==80:
				for e in stage.enemies: e._hit_counter = int(e.get("_hit_counter",0))+1
		var hits: Array = stage.rune_fx.filter(func(f):return f.event=="path_impact" and f.state.rune=="volley")
		var lanes: Array = stage.rune_fx.filter(func(f):return f.event=="path_flight" and f.state.rune=="volley")
		_check(hits.size()>=2 and lanes.size()>=(4 if repeat else 2),host+" both wings launch each round "+str([hits.size(),lanes.size()]))

func _lasting_area() -> void:
	var base := 0.0
	for tier in [0,1,2,3]:
		_equip("sk_corrosive_flask",[] if not tier else ["zone_time"],tier)
		_step(2)
		var pools: Array = stage.test_skills().active.filter(func(s):return s.get("area",false))
		_check(pools.size()==1,"one live pool")
		if pools.is_empty(): continue
		if not tier: base=pools[0].duration
		_check(is_equal_approx(pools[0].duration,base+CATALOG.stat_bonus("zone_time",tier)),"extended pool "+str(tier))

func _decoration() -> void:
	_equip("sk_wave",["burst"])
	var q = stage.quality_battle.runes
	var p := Vector2(90,0)
	var fx := {"host":"sk_wave","radius":80.0,"rim":false}
	q._show_fx("path_burst","a",p,p,.45,fx)
	q._show_fx("path_burst","b",p,p,.45,{"host":"sk_condensing_tube","radius":100.0,"rim":false})
	q._show_fx("path_impact","c",p,p,.12,{"host":"sk_wave"})
	_check(q.live_visuals.size()==1 and q.live_visuals[0].state.radius==100.0,"coincident like-colored flashes merge")
	q._show_fx("path_burst","d",p,p,.45,{"host":"sk_blast_flask","radius":80.0,"rim":false})
	q._show_fx("path_burst","e",p,p+Vector2(48,0),.45,fx)
	q._show_fx("path_burst","f",p,p,.24,{"host":"sk_wave","radius":100.0,"rim":true})
	_check(q.live_visuals.size()==4,"different element, location and aftershock remain distinct")
	q.tick(.11,stage.player.position,stage.enemies)
	q._show_fx("path_burst","g",p,p,.45,fx)
	_check(q.live_visuals.size()==5,"later contact remains visible")

func _run() -> void:
	var logger := LOG.new()
	OS.add_logger(logger)
	var scene: Node = load("res://scenes/skill_test_stage.tscn").instantiate()
	var combat: bool = scene.get("combat")
	scene.set_script(load("res://tests/rune_matrix_stage_fixture.gd"))
	stage = scene
	stage.combat = combat
	root.add_child(stage)
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	_edges()
	_muzzle()
	_orbits()
	_auto_lanes()
	_lasting_area()
	_decoration()
	stage.free()
	await process_frame
	OS.remove_logger(logger)
	print("RUNE_CONVERGENCE checks=",checks," failures=",failures," engine_errors=",logger.errors)
	quit(1 if failures+logger.errors>0 else 0)
