extends SceneTree

const LOG := preload("res://tests/base_rune_matrix.gd").RuntimeErrors
const CATALOG := preload("res://scripts/skills/quality_rune_catalog.gd")
const ART := preload("res://scripts/skills/quality_rune_fx.gd")
const STEP := 1.0 / 60.0
const WHIP := "sk_wash_bottle"
const GEL := "sk_spirit_gel"
const GRAVITY := "sk_gravity_stone"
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

func _equip(host: String, keys: Array, tier := 1, focus := 1) -> void:
	var bind := []
	for id in keys:
		bind.append({"host":host,"rune":id,"level":tier if id!="focus" else focus,"slot":bind.size()})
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
	var tested := 0
	for host in CATALOG.WHITELIST.focus:
		if not CATALOG.supports(host,"area_up"):
			continue
		tested += 1
		_equip(host,["focus"])
		_step(24)
		var primary := _loss(0)
		_check(primary>0 and _loss(1)==0,host+" focused main only")
		for tier in [1,2,3]:
			_equip(host,["area_up","focus"],tier)
			var reach: float = 64.0 * (1.0+CATALOG.stat_bonus("area_up",tier))
			for i in range(1,5):
				stage.enemies[i].body.position = stage.enemies[0].body.position+Vector2(0,i * 15)
			_step(24)
			_check(is_equal_approx(_loss(0),primary),host+" main keeps full strike")
			for i in range(1,5):
				var expected := primary/1.35*.35 if i<=tier+1 else 0.0
				_check(absf(_loss(i)-expected)<.001,host+" cap "+str([tier,i,expected,_loss(i)]))
			_check(stage.rune_fx.any(func(f): return f.event=="focus" and is_equal_approx(f.state.get("gather_radius",0),reach)),host+" visual radius")
	_check(tested==7,"all seven compatible skills")
	for tier in [1,2,3]:
		_equip(WHIP,["focus","area_up"],tier)
		var reach: float = 64.0*(1.0+CATALOG.stat_bonus("area_up",tier))
		for i in range(1,5):
			stage.enemies[i].body.position = stage.enemies[0].body.position+Vector2(reach-0.25+(i-1),0)
		_step(24)
		_check(is_equal_approx(_loss(1),10.5) and _loss(2)==0,"real edge of tier "+str(tier))

func _control() -> void:
	_equip(GEL,["focus","control_time","spread"],1)
	_step(18)
	_check(stage.enemies[0].slow_left>2.0 and is_equal_approx(stage.enemies[0].slow_factor,.7),"gel slow and extended duration")
	_check(stage.enemies[1].slow_left>1.0,"gel propagates slow")
	_equip(GEL,["focus","spread","shatter"],1)
	_step(18)
	_check(stage.enemies[1].slow_left>0.0,"gel spreads while preparing shatter")
	_check(not stage.quality_battle.runes.support._marks.is_empty(),"gel still marks for shatter")
	for host in ["sk_thunder_salt","sk_soul_needle",GEL,"sk_cinder_moths","sk_roasting_sieve"]:
		_equip(host,["focus","shot_speed"],3)
		_step(10)
		_check(_loss(0)>0,host+" faster convergence")
	_equip("sk_quartz_reed",["orbit","focus","area_up"])
	_step(12)
	_check(stage.rune_fx.any(func(f):return f.event=="path_orbit") and not stage.rune_fx.any(func(f):return f.event=="focus"),"orbit first")
	_step(32)
	_check(not stage.rune_fx.any(func(f):return f.event in ["focus","path_release"])
			and stage.rune_fx.any(func(f):return f.event=="focus_hit") and _loss(0)>0,"one orbit into the strike")

func _muzzle() -> void:
	var hero: Vector2 = stage.player.position
	for offset in [Vector2(12,0),Vector2(104,0),Vector2(480,0),Vector2(-380,300)]:
		var mouth: Vector2 = ART.focus_muzzle(hero,hero+offset)
		_check(hero.distance_to(mouth)<=17.001 and (mouth-hero).dot(offset)>0.0,"muzzle stays at hand "+str(offset))
	_equip("sk_soul_needle",["focus","cast_range"],1,3)
	for i in stage.enemies.size():
		stage.enemies[i].body.position = hero+Vector2(480+i*8,0)
	_step(5)
	var launches: Array = stage.rune_fx.filter(func(f):return f.event=="focus")
	_check(launches.size()==1 and launches[0].from==hero and _loss(0)==0.0,"extended range launches at caster")
	stage.enemies[0].body.position.y += 40
	_step(3)
	_check(not launches.is_empty() and launches[0].state.focus_cast.pos==stage.enemies[0].body.position,"aim follows moving dummy")
	_step(12)
	_check(is_equal_approx(_loss(0),14.0) and stage.build_hits==1,"level III needle reaches beyond original range once")

func _orbits() -> void:
	for host in CATALOG.WHITELIST.orbit:
		var bolt: bool = host=="magic_bolt"
		for level in ([0,1,3] if CATALOG.supports(host,"focus") else [0]):
			var label := str([host,level])
			_equip(host,["orbit","focus"] if level else ["orbit"],1,level)
			stage.player.facing = stage.player.Facing.RIGHT
			var hero: Vector2 = stage.player.position
			for i in stage.enemies.size():
				stage.enemies[i].body.position = hero + Vector2((122 if bolt else 205) if i==0 else 1024+i*30,0)
			if bolt:
				stage._try_basic_bolt()
			_step(5)
			var arcs: Array = stage.rune_fx.filter(func(f):return f.event=="path_orbit")
			_check(arcs.size()==1 and arcs[0].state.focus_level==level,label+" one live trail")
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
			if not level:
				stage.enemies[2].body.position = hero+Vector2(76,-56)
				for i in 51:
					if bolt:
						stage.advance_basic_projectiles(STEP)
					_step(1)
				_check(trail.finished and s.finished and not s.has("orbit_from") and _loss(1)>0
						and is_zero_approx(_loss(0)) and is_zero_approx(_loss(2))
						and stage.build_hits==1,label+" solo first contact only "+str([stage.build_hits,_loss(0),_loss(1),_loss(2)]))
				if host=="sk_soul_needle":
					_check(is_equal_approx(_loss(1),7.0),"solo needle deals a main hit")
				if host==GEL:
					_check(float(stage.enemies[1].get("slow_left",0))>0,"solo gel still slows")
				continue
			for i in 25:
				if bolt:
					stage.advance_basic_projectiles(STEP)
				_step(1)
			_check(not s.get("circling",false) and s.has("orbit_from")
					and Vector2(s.orbit_from).distance_to(hero+Vector2(96,0))<.1,label+" exits on target side")
			_check(_loss(1)>0.0,label+" graze")
			if host=="sk_soul_needle":
				_check(is_equal_approx(_loss(1),2.1*[1,1.35,1.65,2][level]),label+" focused graze scales once")
			if level and not bolt:
				_check(s.has("orbit_trail") and is_same(trail,s.orbit_trail) and trail.flight>0.0
						and trail.flight<1.0 and trail.samples[-1]==trail.pos,label+" same head leaves rim")
			for i in 57:
				if bolt:
					stage.advance_basic_projectiles(STEP)
				_step(1)
			_check(not stage.rune_fx.any(func(f):return f.event in ["focus","path_release"]),label+" no second launch")
			_check(_loss(0)>0.0,label+" arrives")
			if level:
				var hits: Array = stage.trace.filter(func(e):return e[0]=="damage" and e[1]==0)
				_check(hits.size()==1,label+" exactly one main hit")
				if not bolt:
					_check(trail.flight==1.0 and trail.pos==stage.enemies[0].body.position,label+" trail ends at victim")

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
		for frame in 59:
			stage.advance_basic_projectiles(STEP)
			_step(1)
		var hits: Array = stage.rune_fx.filter(func(f):return f.event=="path_impact" and f.state.rune=="volley")
		_check(hits.size()>=(4 if repeat else 2),host+" both wings visibly hit each round "+str(hits.size()))
		if host=="sk_furnace_lens":
			var rays: Array = stage.rune_fx.filter(func(f):return f.event=="path_flight" and f.state.rune=="volley")
			var seal: Vector2 = stage.player.position+Vector2(42,0)
			_check(rays.size()==2 and rays.all(func(f):
				return f.state.has("fan_muzzle") and f.state.fan_muzzle.is_equal_approx(seal)
			),"both rays fire from the seal")

func _gravity() -> void:
	for tier in [0,1,2,3]:
		_equip(GRAVITY,[] if not tier else ["zone_time"],tier)
		var m: SkillManager = stage.test_skills()
		var rt := m.runtime_for(GRAVITY)
		m.quality_context = stage.skill_action_context()
		m._begin_cast(rt)
		var p: Vector2 = stage.player.position
		var victim: Dictionary = stage.enemies[0]
		victim.body.position = p+Vector2(130,0)
		var life := 1.0+m.zone_extension(rt,m._family_cast)
		m._add_active({"kind":"pull","runtime":rt,"pos":p,"radius":160.0,"left":life,"duration":life})
		for frame in ceili(life*60)+1:
			m._update_active(STEP,p,[victim],stage.damage_brew_enemy,m.quality_context)
			if frame==59:
				_check(absf(victim.body.position.x-p.x-66.0)<.03,"base second not diluted")
		var moved := 130.0-(Vector2(victim.body.position).x-p.x)
		_check(absf(moved-64.0*(1.0+(life-1.0)*.2))<.04,"extended pull "+str([tier,moved]))

func _decoration() -> void:
	_equip(WHIP,["burst"])
	var q = stage.quality_battle.runes
	var p := Vector2(90,0)
	var fx := {"host":WHIP,"radius":80.0,"rim":false}
	q._show_fx("path_burst","a",p,p,.45,fx)
	q._show_fx("path_burst","b",p,p,.45,{"host":"sk_condensing_tube","radius":100.0,"rim":false})
	q._show_fx("path_impact","c",p,p,.12,{"host":WHIP})
	_check(q.live_visuals.size()==1 and q.live_visuals[0].state.radius==100.0,"coincident like-colored flashes merge")
	q._show_fx("path_burst","d",p,p,.45,{"host":"sk_thunder_salt","radius":80.0,"rim":false})
	q._show_fx("path_burst","e",p,p+Vector2(48,0),.45,fx)
	q._show_fx("path_burst","f",p,p,.24,{"host":WHIP,"radius":100.0,"rim":true})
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
	_control()
	_muzzle()
	_orbits()
	_auto_lanes()
	_gravity()
	_decoration()
	stage.free()
	await process_frame
	OS.remove_logger(logger)
	print("RUNE_CONVERGENCE checks=",checks," failures=",failures," engine_errors=",logger.errors)
	quit(1 if failures+logger.errors>0 else 0)
