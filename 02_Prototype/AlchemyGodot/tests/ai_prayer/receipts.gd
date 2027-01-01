extends SceneTree
## Authored conditional branches. Drive the actual phase clock with isolated
## enemies. Never write a profile, forge item or contact an external service.
const C := preload("res://scripts/skills/quality_skill_catalog.gd")
const P := preload("res://scripts/ai/prayer/plan.gd")
const M := preload("res://scripts/skills/skill_manager.gd")
const D := {"name":"影痕","tone":"dawn","charge":"instant","focus":"heavy","aim":"native","when":"ready","contact":"native"}
var profile_store := RefCounted.new()
var hits := []
var now := 0
var raw := 0.0
var checks := 0
var errors := []

func _initialize() -> void:
	call_deferred("_run")

func play_skill_fx(_info: Dictionary) -> void:
	pass

func paid(e: Dictionary, amount: float, _d: float, _s: float, _c: Color) -> float:
	var actual := minf(e.hp,amount)
	e.hp -= actual
	e._hit_counter += 1
	hits.append([now,roundi(amount/raw*100.0),e.index])
	return actual

func check(ok: bool, what: String) -> void:
	checks+=1
	if not ok: errors.append([what,hits.duplicate()])

func sample(hz: int, in_game: String, change: String, derived: bool) -> void:
	var label := "%d/%s/%s" % [hz,change,derived]
	var id := in_game
	if derived:
		var row := P.compile_row(in_game,P.validate(in_game,D),C.definition(in_game))
		id = "pr1_"+P.digest([in_game,D]).left(32)
		row.id = id
		C.bind_rows(profile_store,{id:row})
	var mgr := M.new()
	mgr.setup(&"",self)
	mgr.set_quality_skills([id])
	var rt := mgr.runtime_for(id)
	raw = rt.damage()
	var foes := []
	for i in 2:
		var b := Node2D.new()
		root.add_child(b)
		b.position = Vector2(96,40*i)
		foes.append({"hp":500.0,"max_hp":500.0,"body":b,"_hit_counter":0,"index":i})
	hits.clear()
	var changed := false
	var start_frame := -1
	for f in hz*4:
		now = f
		if start_frame>=0 and f>start_frame+2 and not changed:
			changed = true
			match change:
				"hit":
					foes[0]._hit_counter += 1
					foes[0].hp -= 1.0
					mgr.notify_bolt(foes[0])
				"removed": foes[0].hp = 0.0
				"clear":
					mgr.clear_active()
					rt.cooldown_left = 100.0
		mgr.cast_equipped(1.0/hz,Vector2.ZERO,foes,paid,{"facing":Vector2.RIGHT})
		if f==0: rt.cooldown_left = 100.0
		if not hits.is_empty() and start_frame<0: start_frame = f
		if mgr.active.is_empty(): break
	check(start_frame>=0 and hits[0].slice(1)==[22,0],label+" mark")
	check(mgr.active.is_empty(),label+" finish")
	if change in ["removed","clear"]:
		check(hits.size()==1,label+" no deferred receipt")
	else:
		var charge := 35 if change=="timeout" else 105
		check(hits.size()==3,label+" one burst per victim")
		if hits.size()==3:
			check(hits[1].slice(1)==[charge,0] and hits[2].slice(1)==[charge,1],label+" shares")
			var age := (int(hits[1][0])-start_frame)/float(hz)
			if change=="timeout":
				check(age>=1.15-0.00001 and age<=1.15+1.0001/hz,label+" timeout")
			else:
				check(age<1.15,label+" prompt")
	if hz==60:
		print("MARK ",label," paid=",hits)
	mgr.clear()
	for e in foes: e.body.free()
	C.bind_rows(profile_store,{})

func _run() -> void:
	for hz in [30,60,120]:
		for trigger in ["timeout","hit","removed","clear"]:
			for projected in [false,true]:
				sample(hz,C.from_number(9),trigger,projected)
	print("MARK checks=",checks," errors=",errors.slice(0,4))
	quit(0 if errors.is_empty() else 1)
