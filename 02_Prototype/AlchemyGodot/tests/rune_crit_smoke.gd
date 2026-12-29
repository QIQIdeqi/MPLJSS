extends SceneTree

const RUNES := preload("res://scripts/skills/quality_runes.gd")
const LOG := preload("res://tests/base_rune_matrix.gd").RuntimeErrors
const FLASK := "sk_blast_flask"
const BOLT := "magic_bolt"
const MIST := "sk_mist_flask"
var logger := LOG.new()
var stage
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("CRIT_FAIL ",label)

func _equip(host: String, keys: Array, tier: int, force := false):
	var bindings := []
	for key in keys:
		bindings.append({"host":host,"rune":key,"level":tier,"slot":bindings.size()})
	check(stage.configure_rune_trial(host,bindings,false,"group",false,false,force),"equip "+host)
	var m: SkillManager = stage.test_skills()
	m.quality_context = stage.skill_action_context()
	m.quality_origin = stage.player.position
	m.quality_enemies = stage.enemies
	for i in stage.enemies.size():
		var target: Dictionary = stage.enemies[i]
		target.body.position = stage.player.position + Vector2(60+i*27,0)
		target.max_hp = 500.0
		target.hp = 500.0
	return stage.quality_battle.runes

func _hit() -> float:
	var m: SkillManager = stage.test_skills()
	var rt := m.runtime_for(FLASK)
	m._begin_cast(rt)
	return m._hit(rt,stage.enemies[0],stage.damage_brew_enemy,1.0,0.0,0.0,true,10.0)

func _probabilities() -> void:
	for i in 3:
		var q = _equip(FLASK,["crit_chance","crit_damage"],i+1)
		stage.critical_hits.start(932)
		var serial: int = q.cast_started(FLASK)
		var count := 0
		var wrong := 0
		var expected: float = [2.10,2.55,3.0][i]
		for sample in 10000:
			var factor: float = stage._critical_factor(10.0,FLASK,serial)
			if factor>0:
				count += 1
				if not is_equal_approx(factor,expected):
					wrong += 1
		print("TIER ",i+1," successes=",count," of 10000 at x",expected)
		check(absf(count/10000.0-[.30,.45,.60][i]) < .02 and wrong==0,"rate and multiplier")
		check(is_equal_approx(stage.critical_chance(),.10) and is_equal_approx(stage.critical_multiplier(),1.50),"no stat leak")
		q.casts[serial]._split = true
		check(stage._critical_factor(10.0,FLASK,serial)==0.0,"no secondary roll")
		q.casts[serial].erase("_split")
		check(stage._critical_factor(0.0,FLASK,serial)==0.0,"no zero hit")
		check(not q.guaranteed_critical(FLASK,serial),"rolling alone does not build streak")

func _combat() -> void:
	var q = _equip(FLASK,["crit_chance","crit_damage"],1)
	var e: Dictionary = stage.enemies[0]
	var serial: int = q.cast_started(FLASK)
	q.after_hit(FLASK,e,500.0,10.0,0.0,serial,10.0,false)
	for i in 3:
		check(not q.guaranteed_critical(FLASK,serial),"three real misses required")
		q.after_hit(FLASK,e,500.0,10.0,10.0,serial,10.0,false)
	check(q.guaranteed_critical(FLASK,serial),"fourth guaranteed")
	var saved: Dictionary = q.snapshot()
	q.restore(saved)
	serial = q.cast_started(FLASK)
	check(q.guaranteed_critical(FLASK,serial),"counter survives save and new cast")
	check(not q.guaranteed_critical(BOLT,q.cast_started(BOLT)),"per skill counter")
	check(is_equal_approx(_hit(),21.0),"real guaranteed hit")
	check(not q.guaranteed_critical(FLASK,q.cast_started(FLASK)),"reset on crit")
	q.restore(saved)
	var uid: String = q._uid(FLASK,"crit_damage")
	check(q.relocate(uid,"",-1) and q.relocate(uid,FLASK,1),"move out and back")
	check(not q.guaranteed_critical(FLASK,q.cast_started(FLASK)),"detaching clears counter")
	_equip(FLASK,["crit_damage"],3,true)
	check(is_equal_approx(_hit(),30.0),"forced critical with damage rune alone")
	q = _equip(BOLT,["crit_damage"],3,true)
	stage._apply_bolt_hit(stage.enemies[0],10.0,{"serial":q.cast_started(BOLT)},false)
	check(is_equal_approx(stage.enemies[0].hp,470.0),"bolt crit damage")
	_equip(FLASK,["crit_chance","burst"],1,true)
	check(is_equal_approx(_hit(),15.0),"crit plus burst")
	check(is_equal_approx(500.0-stage.enemies[1].hp,4.5*1.35),"burst does not double dip")
	check(not RUNES.supports(MIST,"crit_damage") and not RUNES.supports(MIST,"crit_chance"),"no inert support sockets")

func _migration() -> void:
	var q := RUNES.new()
	q.set_hosts([FLASK,MIST])
	var old := {"version":3,"slots":{FLASK:["","1"],MIST:["2"]},
		"items":{"1":{"rune":"trail","level":3},"2":{"rune":"trail","level":2},"3":{"rune":"trail","level":1}},
		"receipts":{"r":{"uid":"2","host":MIST,"rune":"trail"}},
		"queue":[{"id":"next","offers":["split","trail","quick"]}],"sealed":"trail",
		"fixed":"trail","forge_cache":{"1/3":["split","trail","quick"]}}
	var original := old.duplicate(true)
	q.restore(old)
	check(original==old,"input save immutable")
	check(q.rank(FLASK,"crit_chance")==3 and q.slots[FLASK][1]=="1","offensive slot and rank")
	check(q.rank(MIST,"stride")==2 and q.receipts.r.rune=="stride","compatible fallback on support")
	check("3" in q.reserve_ids() and q.instances["3"].level==1,"reserve preserved")
	check(q.current_offers().size()==3 and q.sealed_type.is_empty(),"choices preserved")
	var next := q.snapshot()
	check(not str(next).contains("trail"),"no obsolete references")
	q.restore(next)
	check(q.snapshot()==next,"save round trip")

func _run() -> void:
	OS.add_logger(logger)
	stage = load("res://scenes/skill_test_stage.tscn").instantiate()
	root.add_child(stage)
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	_probabilities()
	_combat()
	_migration()
	stage.free()
	await process_frame
	OS.remove_logger(logger)
	print("RUNE_CRIT failures=",failures," engine_errors=",logger.errors)
	quit(1 if failures+logger.errors>0 else 0)
