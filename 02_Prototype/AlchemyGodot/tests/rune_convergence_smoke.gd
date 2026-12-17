extends SceneTree

const LOG := preload("res://tests/base_rune_matrix.gd").RuntimeErrors
const CATALOG := preload("res://scripts/skills/quality_rune_catalog.gd")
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

func _equip(host: String, keys: Array, tier := 1) -> void:
	var bind := []
	for id in keys:
		bind.append({"host":host,"rune":id,"level":tier if id!="focus" else 1,"slot":bind.size()})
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
	_check(stage.rune_fx.any(func(f):return f.event=="focus") and _loss(0)>0,"then strike")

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
	_gravity()
	_decoration()
	stage.free()
	await process_frame
	OS.remove_logger(logger)
	print("RUNE_CONVERGENCE checks=",checks," failures=",failures," engine_errors=",logger.errors)
	quit(1 if failures+logger.errors>0 else 0)
