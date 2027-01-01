extends SceneTree
## Exercise each damage carrier in the real motion loop. A fully paid
## sequence can heal its owner once, never once per enemy or pulse.
const C := preload("res://scripts/skills/quality_skill_catalog.gd")
const P := preload("res://scripts/ai/prayer/plan.gd")
const M := preload("res://scripts/skills/skill_manager.gd")
const Q := preload("res://scripts/skills/quality_runes.gd")
const SETUPS := preload("res://scripts/skills/distillery_motion.gd").SETUPS
const D := {"name":"还露","tone":"dawn","charge":"instant","focus":"native","aim":"native","when":"ready","contact":"heal"}
var profile_store := RefCounted.new()
var bodies := []
var manager := M.new()
var hp := 40.0
var hits := 0
var healed := []
var touched := {}
var status := ""
var checks := 0
var faults := []
var groups := 0
var bursts := 0
var starts := 0
var cast := {}

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok and faults.size()<10:
		faults.append(label)

func max_health() -> float:
	return 100.0

func heal_player(points: float) -> float:
	var amount := minf(points,max_health()-hp)
	healed.append([points,amount,hits])
	hp += amount
	return amount

func play_skill_fx(info: Dictionary) -> void:
	if info.event=="distill":
		starts += 1
		cast = info.state.family_cast

func _hit(e: Dictionary, amount: float, _sec: float, _speed: float, _color: Color) -> float:
	var paid := 0.0 if status=="immune" else minf(amount,e.hp)
	e._hit_counter += 1
	e.hp -= paid
	if paid>0:
		hits += 1
		touched[e.body.get_instance_id()] = true
		if status=="cancel":
			manager.clear_active()
	return paid

func _run_case(n: int, key: String, scenario: String, hz: int) -> void:
	seed(1000*n+hz)
	manager.clear()
	var source := C.from_number(n)
	var base := C.definition(source)
	var d := D.duplicate()
	d.contact = key
	var row := P.compile_row(source,P.validate(source,d),base)
	var label := "%d %s %s %d " % [n,key,scenario,hz]
	check(not row.is_empty() and row.base_damage<base.base_damage,label+"paid")
	if row.is_empty(): return
	var id := "pr1_"+P.digest([source,d]).left(32)
	row.id = id
	C.bind_rows(profile_store,{id:row})
	manager.set_quality_skills([id])
	var rt := manager.runtime_for(id)
	check(rt!=null and rt.base.contact_heal==row.contact_heal,label+"equip")
	if rt==null: return
	var enemies := []
	var offset := 188 if n in SETUPS else 0
	for x in [54,92,138,202,278]:
		for y in [0,-42,42,-76,76]:
			var body: Node2D = bodies[enemies.size()]
			body.position = Vector2(x+offset,y)
			enemies.append({"body":body,"hp":1.0 if scenario=="kill" else 10000.0,"max_hp":10000.0,
				"_hit_counter":0,"slow_left":0.0,"root_left":0.0})
	var initial := 100.0 if scenario=="full" else (99.95 if scenario=="cap" else 40.0)
	hp = initial
	status = scenario
	healed.clear()
	touched.clear()
	cast = {}
	hits = 0
	starts = 0
	for frame in 9*hz:
		var t := frame/float(hz)
		var at := Vector2(minf(t*54.0,72.0),0)
		var context := {"heal":heal_player,"missing_health":max_health()-hp,"moving":t<4.0/3.0,
			"facing":Vector2.RIGHT if t<0.6 else Vector2.DOWN}
		if frame==roundi(hz*0.75) or frame==roundi(hz*1.4):
			manager.notify_bolt(enemies[0])
			manager.notify_injury()
		if frame%14==9:
			for e in enemies: e._hit_counter += 1
		if offset>0 and t>=0.2:
			enemies[0].body.position.x = maxf(24.0,242.0-(t-0.2)*225.0)
		manager.cast_equipped(1.0/hz,at,enemies,_hit,context)
		if frame==0:
			check(rt.cooldown_left>0,label+"one natural start")
			rt.cooldown_left = 50.0
		if manager.active.is_empty(): break
	check(starts==1 and manager.active.is_empty(),label+"lifetime")
	if scenario in ["immune","cancel"]:
		check(healed.is_empty() and hp==initial,label+"no credit")
		check((hits==0)==(scenario=="immune"),label+"hit boundary")
		return
	check(hits>0 and healed.size()==1,label+"one heal")
	if healed.size()==1:
		check(healed[0][2]==1 and is_equal_approx(healed[0][0],row.contact_heal),label+"first receipt")
		check(is_equal_approx(hp,minf(initial+row.contact_heal,max_health())),label+"actual health")
	if scenario=="kill":
		check(enemies[0].hp==0.0 and enemies[0].body.position==Vector2(54,0),label+"no corpse shift")
	if touched.size()>1: groups += 1
	if hits>touched.size(): bursts += 1
	if n==1 and hz==60 and scenario=="normal":
		print("RECOVERY ",key," damage=",row.base_damage," hp=",row.contact_heal," shift=",row.move_px," slow_s=",row.slow_seconds)
	if n==1 and scenario=="normal":
		var generation := manager._battle_generation
		var before := hp
		var victim: Dictionary = enemies[0]
		for flag in ["_split","_chasing"]:
			var copy := {"fx_origin":Vector2.ZERO}
			copy[flag] = true
			P.RECIPE.contact(manager,rt,copy,victim,generation)
		P.RECIPE.contact(manager,rt,cast,victim,generation)
		manager.clear_active()
		P.RECIPE.contact(manager,rt,{"fx_origin":Vector2.ZERO},victim,generation)
		check(hp==before and healed.size()==1,label+"copies, replay, stale")

func _rune_boundary() -> void:
	# Use the same non-renewal support owner as crystal armor. A full or
	# dead hero must not be able to recover again from a delayed pulse.
	var rt: SkillRuntime = manager.runtimes[0]
	var id := String(rt.skill_id)
	var runes := Q.new()
	runes.setup(self)
	runes.set_hosts([id])
	manager.quality_runes = runes
	for health in [40.0,100.0,0.0]:
		hp = health
		var serial := runes.start_serial(id)
		var ticket := {"serial":serial}
		var actual := manager.quality_heal(rt,rt.base.contact_heal,heal_player,ticket)
		check(is_equal_approx(actual,rt.base.contact_heal if health==40.0 else 0.0),"live rune receipt")
		if health>0:
			hp = 50.0
			check(manager.quality_heal(rt,rt.base.contact_heal,heal_player,ticket)==0.0 and hp==50.0,"one serial")
	manager.quality_runes = null

func _run() -> void:
	manager.setup(&"",self)
	for i in 25:
		var b := Node2D.new()
		root.add_child(b)
		bodies.append(b)
	var count := 0
	for n in range(1,201):
		if C.definition(C.from_number(n)).primary!="damage": continue
		for key in ["heal","push_heal","pull_heal","slow_heal"]:
			_run_case(n,key,"normal",30)
			count += 1
	check(count==640 and groups>0 and bursts>0,"all carriers plus multi-target, multi-hit")
	for hz in [30,60,120]:
		for kind in ["kill","immune","cancel","normal"]:
			_run_case(1,"push_heal",kind,hz)
		for kind in ["full","cap"]:
			_run_case(21,"slow_heal",kind,hz)
	_rune_boundary()
	manager.clear()
	C.bind_rows(profile_store,{})
	for b in bodies: b.free()
	print("RECOVERY checks=",checks," combinations=",count," multi_target=",groups," multi_hit=",bursts," errors=",faults)
	quit(0 if faults.is_empty() else 1)
