extends SceneTree

const HIT := preload("res://scripts/family_hit_traits.gd")

var failures := 0
var checks := 0

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	change_scene_to_file("res://scenes/skill_test_stage.tscn")
	await scene_changed
	var stage = current_scene
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	_check(stage.configure_quality_test(["sk_fireball"],[]),"fireball")
	var target: Dictionary = stage.enemies[0]
	HIT.resolve(stage,target,{"attribute":"星火"},20,true)
	HIT.advance(target,0.9,stage)
	_check(is_equal_approx(target.hp,100.0),"no early burn")
	HIT.resolve(stage,target,{"attribute":"星火"},20,true)
	HIT.advance(target,0.1,stage)
	_check(is_equal_approx(target.hp,92.0),"refresh does not postpone first tick")
	HIT.advance(target,3.1,stage)
	_check(is_equal_approx(target.hp,76.0) and not target.has("family_burn_left"),"3 ticks on a long frame")
	HIT.resolve(stage,target,{"attribute":"潮汐"},8,true)
	_check(is_equal_approx(HIT.walk_scale(target),.70),"30% slow")
	target.slow_factor = .4
	target.slow_left = 2.0
	_check(is_equal_approx(HIT.walk_scale(target),.40),"stronger slow wins")
	target.slow_left = 0
	HIT.advance(target,3,stage)
	_check(is_equal_approx(HIT.walk_scale(target),1.0),"slow expires")
	HIT.resolve(stage,target,{"attribute":"晶核"},8,true)
	HIT.resolve(stage,target,{"attribute":"晶核"},8,true)
	_check(is_equal_approx(target.get("fracture",0.0),.30),"fracture never stacks")
	HIT.advance(target,3,stage)
	_check(not target.has("fracture"),"fracture expires")
	stage.set_test_half_health(true)
	var hp := float(stage.hp)
	HIT.resolve(stage,target,{"attribute":"以太"},17,true)
	_check(is_equal_approx(stage.hp,hp+1.7),"10% of actual damage")
	# The base fireball explicitly excludes both duration and shatter.
	_check(not stage.configure_quality_test(["sk_fireball"],[{"host":"sk_fireball","rune":"control_time","level":1,"slot":0}]),"excluded fireball duration")
	for id in ["sk_blast_flask","sk_condensing_tube","sk_quartz_reed"]:
		var binds := []
		_check(not stage.configure_quality_test([id],[{"host":id,"rune":"control_time","level":1,"slot":0}]),"属性异常不解锁延控 "+id)
		for rune in ["spread","shatter"]:
			binds.append({"host":id,"rune":rune,"level":1,"slot":binds.size()})
		_check(stage.configure_quality_test([id],binds),id)
		var q = stage.quality_battle.runes
		q.tick(0,stage.player.position,stage.enemies)
		var serial := int(q.cast_started(id))
		var cast := {"skill_id":id,"serial":serial,"attribute":HIT.DATA.by_id(id).attribute}
		var key: String = {"星火":"family_burn_left","晶核":"fracture_left","潮汐":"family_tide_left"}[cast.attribute]
		target = stage.enemies[0]
		HIT.resolve(stage,target,cast,10,true)
		_check(is_equal_approx(float(target.get(key,0)),3.0), "duration "+id)
		q.tick(.01,stage.player.position,stage.enemies)
		var adjacent: Dictionary = stage.enemies[1]
		var copied := float(adjacent.get(key,adjacent.get("slow_left",0)))
		_check(copied>0.0 and copied<target[key],"spread "+id)
	_check(stage.configure_quality_test(["sk_fireball"],[]),"renew")
	target = stage.enemies[0]
	target.hp = 1
	HIT.burn(target,3,8)
	HIT.advance(target,1.2,stage)
	_check(not target.has("family_burn_left") and not stage.enemies.has(target),"ticks cannot survive death")
	stage.queue_free()
	await process_frame
	print("distillery_traits checks=%d failures=%d" % [checks,failures])
	quit(1 if failures else 0)
