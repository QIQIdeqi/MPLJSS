extends SceneTree
## Exercise healing, secondary control, conditional doses and dormant wind
## with the same skill manager, player and hurt gate as the field.
const TABLE := preload("res://scripts/skills/quality_skill_catalog.gd")
const PAINT := preload("res://scripts/fx/distillery_paint.gd")
const ART := preload("res://scripts/fx/distillery_support.gd")
const LOG := preload("res://tests/base_rune_matrix.gd").RuntimeErrors
var stage
var hero: Vector2
var host: String
var manager: SkillManager
var checks := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("SUPPORT_FAIL ",host," ",label)


func _setup(number: int, at_hp := 15.0, runes := []) -> void:
	host = TABLE.from_number(number)
	var bindings := []
	for i in runes.size():
		bindings.append({"host":host,"rune":runes[i],"slot":i,"level":1})
	_check(stage.configure_quality_test([host],bindings),"装备")
	manager = stage.test_skills()
	hero = stage.player.position
	stage.hp = minf(at_hp,stage.max_health())
	stage.player.walked_this_frame = false
	stage.player.direction = Vector2.RIGHT
	stage.trace.clear()
	for i in 3:
		var e: Dictionary = stage.enemies[i]
		e.body.position = hero + Vector2(39 if i==0 else (-52 if i==1 else 130),0)
		e.hp = 500.0
		e.max_hp = e.hp
		e.elite = i==1
		e.anchored = false
		e.boss = false
		e.root_left = 0.0
		e.slow_left = 0.0
		e.slow_factor = 1.0


func _tick(frames: int, direction := Vector2.ZERO, step := 1.0/60.0) -> void:
	for i in frames:
		stage.player.walk_from = stage.player.position
		stage.player.position += direction*step*128
		stage.player.walked_this_frame = not direction.is_zero_approx()
		if not direction.is_zero_approx(): stage.player.direction = direction
		stage.advance_combat_skills(step,false)


func _art(s: Dictionary) -> void:
	for world in [false,true]:
		var node = PAINT.World.new() if world else PAINT.Flat.new()
		var paint := PAINT.new()
		paint.host = node
		paint.world = world
		paint.state = s
		paint.position = s.pos
		paint.number = s.number
		paint.direction = s.dir
		paint.age = s.age
		paint.radius = s.extent
		paint.right = Vector3.RIGHT
		paint.down = Vector3.DOWN
		paint.alpha = 1.0
		paint.phase = .23
		ART.compose(paint)
		_check(paint.cursor>0 and paint.cursor<=16,"图块预算")
		if world:
			for i in paint.cursor:
				var part = paint.sprites[i]
				var mat := part.material_override as ShaderMaterial
				_check(mat!=null and mat.shader==PAINT.HD_ATLAS.INK and mat.get_shader_parameter("cells")==Vector2i(part.hframes,part.vframes),"图集")
		node.free()


func _healing() -> void:
	for n in range(181,191):
		_setup(n,500)
		_tick(2)
		_check(manager.active.is_empty() and manager.runtime_for(host).ready() and stage.build_hits==0,"满血不空放")
		_setup(n)
		_tick(1)
		if not manager.active.is_empty(): _art(manager.active[0])
		_tick(44)
		_check(stage.hp>15,"初次服药")
		if n!=186: _check(stage.build_hits==0,"非泉池不伤敌")
	_setup(181,15,["heal_up","split"])
	_tick(1)
	_check(stage.hp>27 and not stage.quality_battle.runes.support._split.is_empty(),"回复符文与分裂")
	_setup(183)
	_tick(22)
	_check(stage.enemies[0].body.position.x>hero.x+80 and stage.enemies[1].body.position.x==hero.x-52,"第二股推开近处小怪")
	_setup(184)
	_tick(15)
	_check(stage.enemies[0].slow_left>.1 and stage.enemies[0].slow_factor<1.0 and stage.enemies[2].slow_left==0,"随身药雾")
	_setup(185)
	_tick(10,Vector2.RIGHT)
	_check(manager.walk_bonus>.2 and stage.hp==21,"返程提速")
	_tick(48,Vector2.RIGHT)
	_check(manager.walk_bonus==0 and stage.hp>27,"追上补药并结束加速")
	_setup(186)
	_tick(1)
	var first: float = stage.hp
	stage.player.position = hero+Vector2(0,140)
	_tick(93)
	_check(stage.hp==first and stage.build_hits==6 and stage.enemies[2].hp==500,"出池后续三次伤敌，停止回血")
	stage.player.position = hero
	_tick(40)
	_check(stage.hp>first and manager.active.is_empty(),"回池继续回血")
	_setup(187,stage.max_health()-4)
	_tick(3)
	_check(stage.hp==stage.max_health() and manager.active.size()==1,"余药保留")
	stage.hp-=9
	_tick(2)
	_check(stage.hp==stage.max_health()-1 and manager.active.is_empty(),"余药不重复")
	_setup(188)
	_tick(2)
	stage.hurt(5.0,Vector2.ZERO,stage.enemies[0].body)
	_tick(1)
	_check(stage.hp==22 and stage.hurt_cooldown>=.99,"实际失血后补药，保护长于默认无敌")
	stage.hurt_cooldown-=.75
	stage.hurt(7.0,Vector2.ZERO,stage.enemies[0].body)
	_check(stage.hp==22,"保护期间再受击不掉血")
	_setup(188)
	_tick(306)
	manager.notify_injury()
	_tick(1)
	_check(stage.hp==21 and stage.hurt_cooldown==0 and manager.active.is_empty(),"过期不保护")
	_setup(189)
	_tick(1)
	_check(stage.hp==19,"初次回甘")
	for i in 3:
		manager.notify_bolt(stage.enemies[0])
		_tick(2)
		_check(stage.hp==minf(27,23+i*4),"回甘次数")
	_setup(190)
	_tick(24,Vector2.RIGHT)
	_check(stage.hp==21 and stage.enemies[0].root_left==0,"移动不触发静养")
	_tick(24)
	_check(stage.hp==27 and stage.enemies[0].root_left>.55 and stage.enemies[1].root_left==0,"站定缠住小怪")


func _mobility() -> void:
	for n in range(191,201):
		_setup(n)
		_tick(1)
		_art(manager.active[0])
		if n==195 or n==198:
			_tick(24)
			_check(manager.walk_bonus==0 and manager.active[0].age==0,"停留不耗风")
		if n==200:
			_check(manager.walk_bonus==0,"未受击不加速")
			manager.notify_injury()
		_tick(5,Vector2.RIGHT)
		_check(manager.walk_bonus>0 and stage.player.walk_speed_scale>1.0,"实效提速")
		_art(manager.active[0])
		if n==197:
			stage.player.position = hero+Vector2(170,0)
			_tick(1)
			_check(manager.walk_bonus==0 and manager.active[0].pos==hero,"固定风场")
		if n==199 or n==196:
			var speed := manager.walk_bonus
			_tick(1,Vector2.LEFT)
			_check(manager.walk_bonus>speed if n==199 else manager.walk_bonus<speed,"转向")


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
	stage.player.hurt_sound.stream = null
	stage.test_dummy_count = 3
	_healing()
	_mobility()
	stage.free()
	await process_frame
	OS.remove_logger(logger)
	print("DISTILLERY_SUPPORT checks=%d failures=%d engine_errors=%d" % [checks,failed,logger.errors])
	quit(1 if failed+logger.errors>0 else 0)
