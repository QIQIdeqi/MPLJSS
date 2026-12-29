extends SceneTree
## Single-cast regression checks. Compare the live geometry and the damage
## ledger while moving both caster and targets independently.

const TABLE := preload("res://scripts/skills/quality_skill_catalog.gd")
const MANAGER := preload("res://scripts/skills/skill_manager.gd")
var manager := MANAGER.new()
var enemies := []
var state := {}
var hits := 0
var landing_flashes: Array[Vector2] = []
var pops: Array[Dictionary] = []
var failures := []
var checks := 0
var step := 1.0/60.0


func _init() -> void:
	_run.call_deferred()


func play_skill_fx(info: Dictionary) -> void:
	if info.event == "distill": state = info.state
	if info.event == "distill_hit" and info.state.get("bubble_pop",false): pops.append(info.state)
	if info.event == "distill_hit" and info.state.get("number")==16: landing_flashes.append(info.target)


func _damage(enemy: Dictionary, amount: float, _time: float, _slow: float, _color: Color) -> float:
	enemy.hp -= amount
	enemy._hit_counter += 1
	hits += 1
	return amount


func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok: failures.append(reason)


func _cast(number: int, points: Array, previous := 0) -> void:
	manager.clear()
	pops.clear()
	landing_flashes.clear()
	for foe in enemies: foe.body.free()
	enemies.clear()
	for point: Vector2 in points:
		var body := Node2D.new()
		root.add_child(body)
		body.position = point
		enemies.append({"body":body, "hp":10000.0, "_hit_counter":0})
	state = {}
	hits = 0
	manager.set_quality_skills([TABLE.from_number(number)])
	manager.runtime_for(TABLE.from_number(number)).config.cast_index = previous
	_tick()
	manager.runtime_for(TABLE.from_number(number)).cooldown_left = 30.0


func _tick(origin := Vector2.ZERO) -> void:
	manager.cast_equipped(step,origin,enemies,_damage,{"facing":Vector2.RIGHT})


func _until(seconds: float, origin := Vector2.ZERO) -> void:
	for frame in 200:
		if state.finished or state.age >= seconds: return
		_tick(origin)
	_check(false,"cast did not advance")


func _single_rain() -> void:
	var group := [Vector2(90,0),Vector2(98,0),Vector2(92,4)]
	_cast(60,group)
	_until(.2)
	_check(state.finished and state.height==0.0,"骤雨落地后残留下一滴水")
	_check(hits==1 and enemies[0]._hit_counter==1,"骤雨普通轮命中超过一人")
	_cast(60,group,2)
	_until(.75)
	_check(hits==3 and enemies[0]._hit_counter==3,"骤雨第三轮未全部打在同一人身上")
	_cast(60,group,2)
	_until(.2)
	enemies[0].body.position = Vector2(200,0)
	_until(.75)
	_check(hits==1 and state.pos==group[0],"骤雨目标离开后追踪或改打其他敌人")
	_cast(60,group,2)
	_until(.2)
	enemies[0].hp = 0
	_until(.75)
	_check(hits==1,"骤雨首滴致死后误伤其他敌人")


func _flask_contacts() -> void:
	_cast(16,[Vector2(95,0)])
	_until(step)
	_check(landing_flashes.size()==1 and landing_flashes[0]==state.goal and hits==0 and state.pos==state.goal,"冲砂未在回火前原地炸瓶")
	_until(.75)
	_check(hits==1 and landing_flashes.size()==1 and state.pos.is_zero_approx(),"冲砂落地和回程重复伤害")
	_cast(20,[Vector2(96,0),Vector2(96,-8),Vector2(230,0)])
	_check(hits==2 and enemies[0].get("family_burn_left",0)>0 and enemies[1].get("family_burn_left",0)>0,"掌爆伤害未保证点燃")
	_check(not enemies[2].has("family_burn_left"),"掌爆越界点燃")
	_until(.39)
	enemies[2].body.position = state.pos
	_tick()
	_check(hits==2 and enemies[2].get("family_burn_left",0)>0,"踏入药液未点燃或重复爆炸")
	enemies[2].family_burn_left = .8
	_until(.7)
	_check(is_equal_approx(enemies[2].family_burn_left,.8),"同一滩药液逐帧刷新燃烧")
	_cast(20,[Vector2(96,0),Vector2(230,0)])
	_until(1.0)
	enemies[1].body.position = state.pos
	_tick()
	_check(not enemies[1].has("family_burn_left"),"地面药液过期仍会点燃")


func _run() -> void:
	seed(162)
	manager.setup(&"",self)
	var goal := Vector2(160,0)
	for fps in [30,60,120]:
		step = 1.0/fps
		_single_rain()
		_flask_contacts()
		_cast(52,[goal])
		_until(.13)
		_check(hits == 0 and state.height > 0.0,"waterfall hit in midair")
		_until(.9)
		_check(hits == 4 and state.finished,"waterfall pulses at %d fps" % fps)
	step = 1.0/60.0
	_cast(53,[goal,goal+Vector2(0,55),goal-Vector2(0,55)])
	_until(.32)
	_check(hits == 0 and state.points.size() == 3,"three delayed drops")
	_check(state.points[0].distance_to(state.points[1]) > 50,"curtain spacing")
	_until(.38)
	_check(hits == 3 and state.has("splash"),"three separate splash points")
	_until(.65)
	_check(hits == 3 and state.finished,"splash must not double hit")

	_cast(54,[goal,goal+Vector2(0,100)])
	enemies[1].body.position = state.goal
	_until(.39)
	_check(hits == 0 and state.points.size() == 12,"rain before landing")
	_until(.44)
	_check(hits == 1 and enemies[0]._hit_counter == 1,"rain on rim only")

	_cast(55,[goal])
	_until(.18)
	_check(hits == 0 and state.pos.distance_to(Vector2.ZERO) <= 20,"spring drops near caster")
	_until(.25)
	enemies[0].body.position = Vector2(160,86)
	_until(.35)
	_check(hits == 0 and state.pos.y > 0 and not state.points.is_empty(),"spring tracks after landing")
	_until(.78)
	_check(hits == 1 and state.pos.is_equal_approx(enemies[0].body.position),"spring erupts at target")

	_cast(57,[goal])
	_until(.1)
	_check(hits == 0 and state.points.size() == 2 and state.points[0].x < goal.x and state.points[1].x > goal.x,"two starting vortices")
	var gap: float = state.points[0].distance_to(state.points[1])
	_until(.36)
	_check(hits == 0 and state.points[0].distance_to(state.points[1]) < gap,"vortices converge")
	_until(.56)
	_check(hits == 1 and state.finished,"collision damage")

	_cast(59,[goal,goal+Vector2(0,61)])
	_until(.16)
	_check(hits == 0 and state.height > 0,"ripple before contact")
	_until(.19)
	_check(hits == 1 and state.form == "ring" and state.radius > state.extent,"ripple expands on contact")
	_until(.7)
	_check(hits == 3 and enemies[1]._hit_counter == 1,"outer ripple reaches farther")

	_cast(74,[goal])
	_until(.5,Vector2(135,0))
	_check(hits == 0 and state.pos == Vector2.ZERO,"neither caster nor target drags the bubble")
	enemies[0].body.position = Vector2(0,50)
	_tick(Vector2(135,0))
	_check(hits == 0,"bubble respects narrow axis")
	enemies[0].body.position = Vector2(50,0)
	_tick(Vector2(135,0))
	_check(hits == 1 and state.finished and state.pos == Vector2.ZERO,"bubble bursts at original feet")

	_check(pops.size()==1 and pops[0].contact==Vector2(50,0),"地泡破裂偏离踩入点")
	_cast(72,[Vector2(152,0),Vector2(152,20)])
	_until(.3)
	enemies[0].body.position = state.pos
	enemies[1].body.position = state.pos+Vector2(0,34)
	_tick()
	_check(hits==1 and pops.size()==1 and state.finished,"整片水膜只伤第一个触碰者")
	state.points.clear()
	_check(pops.size()==1 and pops[0].points.size()==2,"水膜破裂动作依赖已回收的原弹")
	_cast(73,[Vector2(60,0),Vector2(60,56),Vector2(60,-56)])
	_until(.6)
	_check(hits==3 and pops.size()==3 and state.finished,"串珠应独立破裂且不残留")
	_cast(75,[Vector2(225,0)])
	_until(.12)
	var angle := float(state.roll)
	var first_radius := float(state.radius)
	_until(.34)
	_check(state.radius>first_radius and state.roll>angle and hits==0,"滚泡没有按路程增大和旋转")
	_until(.9)
	_check(pops.size()==1 and pops[0].roll==state.roll,"滚泡破裂跳回起始角度")
	_cast(78,[Vector2(196,0)])
	_until(2.88)
	enemies[0].body.position = state.pos
	_tick()
	_until(3.3)
	_check(hits==1 and pops.size()==1 and state.finished,"迟破临近消失时黏附也应完整爆开")
	_cast(80,[Vector2(96,0),Vector2(136,0)])
	_until(.2)
	var point: Vector2 = enemies[0].body.position
	enemies[0].hp = 0
	enemies[0].body.position = Vector2(300,0)
	manager.notify_bolt(enemies[0],point)
	_tick()
	_check(hits==1 and pops.size()==1 and pops[0].pos==point,"应声泡未在致死命中位置破裂并波及邻居")
	_cast(79,[Vector2(72,0)])
	_until(.24)
	var where: Vector2 = state.pos
	_check(hits==1 and pops.size()==1 and state.phase==1,"复沫首次破裂")
	_until(.50,Vector2(96,24))
	_check(hits==1 and state.reform>0 and state.reform<1 and state.pos==where,"复沫在回流途中提前爆炸或移动")
	_until(1.40)
	_check(hits==2 and pops.size()==2 and pops[1].phase==1 and state.finished,"复沫二段未命中或额外再生")
	_cast(79,[Vector2(72,0)])
	_until(.24)
	enemies[0].body.position = Vector2(320,0)
	_until(.92)
	_check(hits==1 and state.reform==1.0 and state.pos==where,"复沫追踪离开的原目标")
	enemies[0].body.position = where
	_tick()
	_check(hits==2 and state.finished,"复沫未等待下一次碰撞")

	manager.clear()
	for foe in enemies: foe.body.free()
	print("DISTILLERY_WATER checks=",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
