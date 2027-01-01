extends SceneTree
## Verify the contract at both the compiler and the real cast/hit boundary.
const F := preload("res://tests/ai_prayer/fixture.gd")
const RULE := preload("res://scripts/skills/ability_recipe.gd")
const MANAGER := preload("res://scripts/skills/skill_manager.gd")
const C := F.CATALOG
const PLAN := F.PLAN
var profile_store: ProfileStore
var manager: SkillManager
var victim := {}
var checks := 0
var failures := []
var starts := 0
var winds := 0
var hits := 0
var last_amount := 0.0
var movement := []
var wall := false
var cap := INF
var taken := 1.0
var rt: SkillRuntime
var ctx := {}
var cue := {}

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures.append(reason)

func play_skill_fx(info: Dictionary) -> void:
	if info.event=="windup":
		winds += 1
		cue = info.state
	if info.event=="distill":
		starts += 1

func hit(e: Dictionary, amount: float, _slow: float, _scale: float, _color: Color) -> float:
	var actual := minf(e.hp,amount*taken)
	e.hp -= actual
	last_amount = actual
	hits += 1
	return actual

func _line(a: Vector2,b: Vector2) -> Vector2:
	return a if wall else b

func _walk(a: Vector2,b: Vector2) -> Vector2:
	movement.append(victim.get("slow_left",0.0)>0)
	return a.move_toward(b,cap)

func _compiled(which: String, hold: int, condition: String) -> Dictionary:
	var d := F.DESIGN.duplicate()
	d.aim = "far"
	d.focus = "reach"
	d.contact = which
	d.charge = RULE.HOLD_MS.find_key(hold)
	d.when = condition
	return PLAN.compile_row(F.BASE,d,C.definition(F.BASE))

func _equip(which: String,hold := 0,condition := "ready") -> void:
	if manager!=null:
		manager.clear()
	manager = MANAGER.new()
	manager.setup(&"",self)
	var row := _compiled(which,hold,condition)
	var id := "pr1_"+PLAN.digest([which,hold,condition]).left(32)
	row.id = id
	C.bind_rows(profile_store,{id:row})
	manager.set_quality_skills([id])
	rt = manager.runtime_for(id)
	if not victim.is_empty():
		victim.body.free()
	var body := Node2D.new()
	root.add_child(body)
	body.position = Vector2(180,0)
	victim = {"body":body,"hp":500.0}
	ctx = {"moving":false, "clip_walk":_walk, "clip_segment":_line,"facing":Vector2.RIGHT}
	wall = false
	cap = INF
	taken = 1.0
	movement.clear()
	starts = 0
	winds = 0
	hits = 0
	last_amount = 0

func _frames(n: int,dt:=1.0/60) -> void:
	for i in n:
		manager.cast_equipped(dt,Vector2.ZERO,[victim],hit,ctx)

func _schema() -> void:
	for action: String in C.ids():
		var snapshot := C.definition(action)
		var d := F.DESIGN.duplicate()
		var opts := PLAN._choices(action)
		for key in RULE.CONTACTS:
			d.contact = key
			var result := PLAN.validate(action,d)
			check(result.is_empty()==(key not in opts.contact),"conditional operation "+action+" "+key)
			if result.is_empty():
				continue
			for charge: String in RULE.HOLD_MS:
				d.charge = charge
				var compiled := PLAN.compile_row(action,d,snapshot)
				var plain := d.duplicate()
				plain.contact = "native"
				var full := PLAN.compile_row(action,plain,snapshot)
				if snapshot.primary=="damage":
					check((compiled.base_damage<full.base_damage)==(key!="native"),"cost "+action+" "+key)
				check(compiled.number==snapshot.number and compiled.behavior==snapshot.behavior,"origin "+action)
				check(compiled.cooldowns>0 and is_finite(compiled.cooldowns),"clock "+action)
		check(C.definition(action)==snapshot,"immutable "+action)
	var dummy := F.DESIGN.duplicate()
	for bad in [INF,NAN,600.1,-0.01,9999999999,"360",true,null,{"seconds":0.36}]:
		dummy.charge = bad
		check(PLAN.validate(F.BASE,dummy).is_empty(),"invalid hold")
	for bad in [true,2,"yes",null]:
		var raw := {"possible":bad,"gap":"effect","b0":null}
		check(PLAN.normalize(raw,[F.BASE]).is_empty(),"forged reason")
	var no := {"possible":false,"gap":"timing","b0":null}
	check(PLAN.normalize(no,[F.BASE])==no and PLAN.accept([F.BASE],no).is_empty(),"gap is not a skill")
	check(PLAN.review_candidate("forbidden",[F.BASE]).is_empty(),"no privilege proposal")
	no.b0 = {"url":"disallowed"}
	check(PLAN.normalize(no,[F.BASE]).is_empty(),"discard unsafe fallback")
	for code in RULE.WHEN:
		var valid := {"moving":code=="moving","missing_health":1.0,"low_health":true,"dodge_ready":true}
		check(RULE.permits(code,valid),"condition "+code)
		check(RULE.permits(code,{})==(code=="ready"),"missing facts "+code)

func _timing() -> void:
	_equip("push_slow",360,"still")
	ctx.moving = true
	_frames(9,0.1)
	check(starts==0 and winds==0 and rt.ready(),"moving")
	ctx.moving = false
	_frames(3,0.1)
	check(starts==0 and winds==1 and rt.ready() and is_equal_approx(rt.prepared_for,0.3),"windup before natural cooldown")
	check(cue.get("skill").get_ref()==rt and cue.get("caster").get_ref()==manager,"live cue ownership")
	var token: int = cue.token
	_frames(8,0.0)
	check(is_equal_approx(rt.prepared_for,0.3),"pause")
	wall = true
	_frames(1,0.2)
	check(rt.prepared_for==0.0 and rt.ready() and starts==0,"obstruction interrupts")
	wall = false
	_frames(3,0.1)
	check(winds==2 and cue.token!=token and starts==0,"fresh hold")
	victim.hp = 0
	_frames(1,0.1)
	check(rt.prepared_for==0.0 and starts==0,"dead target interrupts")
	victim.hp = 500
	_frames(3,0.1)
	ctx.moving = true
	_frames(1,0.1)
	check(rt.prepared_for==0.0 and starts==0,"movement interrupts")
	ctx.moving = false
	_frames(3,0.1)
	manager.clear_active()
	check(rt.prepared_for==0.0 and manager.active.is_empty(),"clear cancels timer")
	_frames(6,0.06)
	check(starts==1 and rt.prepared_for==0.0 and is_equal_approx(rt.cooldown_total,rt.base.cooldowns) and rt.base.cooldowns>2.15,"one cast and one cooldown")
	_frames(45)
	check(starts==1 and hits==1 and is_equal_approx(last_amount,rt.base.base_damage) and last_amount<18 and last_amount>0,"only one native strike")
	check(is_equal_approx(victim.body.position.x,180.0+rt.base.move_px) and movement==[false],"push precedes slow")
	check(is_equal_approx(victim.slow_factor,1.0-rt.base.slow_fraction) and is_equal_approx(victim.slow_left,rt.base.slow_seconds),"slow parameters")
	_equip("native",180)
	_frames(1,0.1)
	manager.set_quality_skills([F.BASE])
	check(rt.prepared_for==0.0 and manager.runtime_for(rt.skill_id)==null,"unequip cancels cue")
	_frames(1)
	check(starts==1 and winds==1,"ordinary cast unaffected")

func _effects() -> void:
	for key in RULE.CONTACTS:
		_equip(key)
		_frames(45)
		var ops: Array = RULE.CONTACTS[key]
		var expected := 180.0
		if "push" in ops: expected+=rt.base.move_px
		if "pull" in ops: expected-=rt.base.move_px
		check(starts==1 and hits==1 and is_equal_approx(victim.body.position.x,expected),"distance "+key)
		check(victim.has("slow_left")==("slow" in ops),"slow "+key)
		if ops.size()==2 and "heal" not in ops:
			check(movement==[ops[0]=="slow"],"causal order "+key)
	for field in ["boss","elite","control_immune","slow_immune","anchored","rewinding","displacement_immune","root_left","freeze_left"]:
		_equip("push_slow")
		victim[field] = 1.0 if field.ends_with("_left") else true
		_frames(45)
		check(hits==1 and is_equal_approx(victim.body.position.x,180.0+rt.base.move_px if field=="slow_immune" else 180.0),"move immunity "+field)
		check(victim.has("slow_left")== (field not in ["boss","control_immune","slow_immune"]),"slow immunity "+field)
	_equip("pull_slow")
	cap = 7
	_frames(45)
	check(is_equal_approx(victim.body.position.x,173.0),"clip walk")
	_equip("push_slow")
	taken = 0.0
	_frames(45)
	check(hits==1 and movement.is_empty() and not victim.has("slow_left"),"no proc on zero actual")
	_equip("push_slow")
	victim.hp = 1.0
	_frames(45)
	check(victim.hp==0 and movement.is_empty() and not victim.has("slow_left"),"no effect on corpse")
	_equip("pull_slow")
	_frames(1)
	var live: Dictionary = manager.active[0].family_cast
	var generation := manager._battle_generation
	for role in ["_split","_chasing"]:
		var copy := live.duplicate()
		copy[role] = true
		RULE.contact(manager,rt,copy,victim,generation)
	check(movement.is_empty() and not victim.has("slow_left"),"derived casts cannot copy sequence")
	RULE.contact(manager,rt,live,victim,generation)
	RULE.contact(manager,rt,live,victim,generation)
	_frames(45)
	check(movement==[false] and hits==1,"no duplicate on later contact")
	manager.clear_active()
	RULE.contact(manager,rt,{"fx_origin":Vector2.ZERO},victim,generation)
	check(movement.size()==1,"stale generation")

func _run() -> void:
	profile_store = F.stocked()
	_schema()
	_timing()
	_effects()
	manager.clear()
	victim.body.free()
	print("PRAYER COMPOSITION checks=",checks," failed=",failures.size()," ",failures.slice(0,8))
	quit(0 if failures.is_empty() else 1)
