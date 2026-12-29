extends SceneTree
## One unmodified cast per case. Additional targets enter after release so
## aiming cannot move the test geometry.
const TABLE := preload("res://scripts/skills/quality_skill_catalog.gd")
const PAINT := preload("res://scripts/fx/distillery_paint.gd")
const GOAL := Vector2(240,0)
var manager := SkillManager.new()
var state: Dictionary
var foes := []
var step := 1.0/60
var context := {}
var checks := 0
var failures := []

func _init() -> void:
	_run.call_deferred()

func play_skill_fx(info: Dictionary) -> void:
	if info.event=="distill": state = info.state

func _damage(foe: Dictionary, amount: float, _time: float, _slow: float, _color: Color) -> float:
	foe.hp -= amount
	foe._hit_counter += 1
	return amount

func _add(at: Vector2) -> Dictionary:
	var body := Node2D.new()
	root.add_child(body)
	body.position = at
	var foe := {"body":body,"hp":10000.0,"_hit_counter":0}
	foes.append(foe)
	return foe

func _cast(n: int, target := GOAL) -> void:
	manager.clear()
	for foe in foes: foe.body.free()
	foes.clear()
	_add(target)
	var id := TABLE.from_number(n)
	manager.set_quality_skills([id])
	context = {"facing":Vector2.RIGHT}
	manager.cast_equipped(step,Vector2.ZERO,foes,_damage,context)
	manager.runtime_for(id).cooldown_left = 40.0

func _until(seconds: float) -> void:
	for i in 420:
		if state.finished or state.age>=seconds: return
		manager.cast_equipped(step,Vector2.ZERO,foes,_damage,context)
	_check(false,"未按时结束")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append("%d @ %d fps %s" % [state.number,roundi(1/step),label])

func _check_cross(n: int) -> void:
	_cast(n)
	var front := _add(Vector2(90,0))
	var edge := _add(GOAL+(Vector2(46,46) if n==124 else Vector2(0,86)))
	var gap := _add(GOAL+(Vector2(0,66) if n==124 else Vector2(47,47)))
	_until(.21)
	_check(state.count==0 and (n!=124 or state.points.size()==2),"飞行途中不伤敌，叠锋有两片")
	_until(.42)
	_check(edge._hit_counter==0,"第二刀或外缘提前命中")
	_until(.57)
	_check(state.points.size()==4 and edge._hit_counter==1,"十字的第二条刀路")
	_until(.92)
	_check(state.finished and state.count==2 and gap._hit_counter==0 and front._hit_counter==0,"刀路间隙无伤，交点只伤一次")
	_cast(n)
	foes[0].body.position = GOAL+Vector2(0,160)
	_until(.82)
	_check(state.goal==GOAL and state.count==0,"追踪已离开落点的敌人")

func _check_pass() -> void:
	_cast(125)
	var a := _add(Vector2(84,-80))
	var b := _add(Vector2(255,80))
	_until(.20)
	_check(a._hit_counter==1 and b._hit_counter==0 and state.pos.y<0,"牵刃首摆")
	_until(.51)
	_check(b._hit_counter==1 and state.pos.y>0,"牵刃回摆")
	_until(.96)
	_check(state.count==3 and state.finished,"牵刃重复命中或漏过中线")
	_cast(126)
	var early := _add(Vector2(126,0))
	var flank := _add(Vector2(225,58))
	_until(.23)
	_check(state.count==0 and not state.flat,"偏光刃侧立误伤")
	_until(.52)
	_check(state.flat and state.unfold==1.0 and flank._hit_counter==1,"偏光刃展平未打到并排敌人")
	_until(.9)
	_check(state.finished and state.count==2 and early._hit_counter==0,"偏光刃回扫已经穿过的敌人")

func _check_mark() -> void:
	_cast(129)
	_until(.4)
	foes[0].body.position += Vector2(12,15)
	_until(.45)
	_check(state.count==1 and state.pos==foes[0].body.position,"晶印未跟随已命中的敌人")
	for hd in [false,true]:
		var paint := PAINT.new()
		paint.world = hd
		paint.host = Node3D.new() if hd else Node2D.new()
		root.add_child(paint.host)
		paint.begin({"state":state,"event":"distill","surface_y":func(point: Vector2): return point.x*.15})
		var glyph = paint.sprites[0]
		var first: float = glyph.transform.basis.x.length() if hd else glyph.transform.x.length()
		if hd:
			_check(glyph.position.y>0.30 and glyph.transform.basis.x.y>0,"法阵未采样坡面")
		else:
			_check(glyph.position.is_equal_approx(state.pos),"二维法阵偏离脚点")
		_until(state.age+.18)
		paint.sample(step)
		var second: float = glyph.transform.basis.x.length() if hd else glyph.transform.x.length()
		_check(absf(first-second)>.02,"法阵大小未变化")
		paint.host.free()
	foes[0]._hit_counter += 1
	_until(.88)
	foes[0]._hit_counter += 1
	_until(1.3)
	_check(state.count==2 and state.finished,"留痕只追加一刀")
	_cast(129)
	_until(3.2)
	_check(state.count==1 and state.finished,"无人触发时应自然消散")

func _check_charge() -> void:
	_cast(130)
	_until(.34-step)
	var before: Vector2 = state.pos
	_check(not state.has("release") and state.count==0,"蓄旋提前出手")
	manager.cast_equipped(step,Vector2.ZERO,foes,_damage,context)
	_check(state.has("release") and state.pos.distance_to(before)<step*1400.0,"切线甩出时跳回施法原点")
	_until(.48)
	_check(state.pos.x>=130.0 and absf(state.pos.y)<1.0,"蓄旋没有加速或偏离轴线")
	_until(.86)
	_check(state.finished and state.count==1,"蓄旋未命中")

func _check_rune_casts() -> void:
	const RUNES := preload("res://scripts/skills/quality_runes.gd")
	var canvas := Node2D.new()
	var world := Node3D.new()
	root.add_child(canvas)
	root.add_child(world)
	for n in range(121,131):
		var id := TABLE.from_number(n)
		var runes := RUNES.new()
		runes.set_hosts([id])
		runes.relocate(runes._create_item("shot_speed",1),id,0)
		manager.quality_runes = runes
		_cast(n)
		_check(state.speed>620 and state.power==1,"投射物速度不应更改技能威力")
		if n!=128: _add(GOAL+Vector2(0,12))
		var info := {"state":state,"event":"distill","skill_id":id}
		PAINT.start_canvas(canvas,info)
		PAINT.start_world(world,info)
		var flat = canvas.get_child(0)
		var hd = world.get_child(0)
		_check(flat.paint.cursor>0 and flat.paint.cursor==hd.paint.cursor,"双端弹体缺失")
		for frame in 200:
			if n==128 and frame==28: foes[0].body.position = state.goal
			manager.cast_equipped(step,Vector2.ZERO,foes,_damage,context)
			flat.paint.sample(step)
			hd.paint.sample(step)
			if state.finished: break
		_check(state.finished and state.count>=1,"加速后仍应按原形态命中")
		_check(not flat.visible and not hd.visible and canvas.get_child_count()==1 and world.get_child_count()==1,"特效未复用和回收")
	manager.quality_runes = null
	canvas.free()
	world.free()

func _run() -> void:
	manager.setup(&"",self)
	for fps in [30,60,120]:
		step = 1.0/fps
		_check_cross(124)
		_check_cross(127)
		_check_pass()
		_check_charge()
	step = 1.0/60
	_check_mark()
	for n in [124,127]:
		_cast(n)
		context.bounds = Rect2(-64,-64,344,128)
		_add(Vector2(288,-46 if n==124 else 0))
		_until(.65)
		_check(state.count==1 and state.points[1].x<=280,"十字斩刀尖越过近墙")
	for n in [121,122,123]:
		_cast(n)
		_add(GOAL+Vector2(0,35))
		_add(GOAL+Vector2(94,0))
		_until(1.0)
		_check(state.finished and state.count==(1 if n==123 else 2),"前排切口与飞棱单体")
	_check_rune_casts()
	manager.clear()
	for foe in foes: foe.body.free()
	print("DISTILLERY_QUARTZ checks=",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
