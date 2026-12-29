extends SceneTree
## Exercise native emissions and their rune carriers together, including jobs
## still in flight when the original target dies or moves away.
const TABLE := preload("res://scripts/skills/quality_skill_catalog.gd")
const LOG := preload("res://tests/base_rune_matrix.gd").RuntimeErrors
const PAINTER := preload("res://scripts/eleven_skill_painter.gd")
const FX := preload("res://scripts/skills/quality_rune_fx.gd")
var stage
var q
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("DRILL_FAIL ",label)

func _setup(number: int, runes: Array, offsets: Array) -> void:
	var host := TABLE.from_number(number)
	var bindings := []
	for i in runes.size():
		bindings.append({"host":host,"rune":runes[i],"slot":i,"level":1})
	_check(stage.configure_quality_test([host],bindings),"装备 "+host+str(runes))
	q = stage.quality_battle.runes
	stage.trace.clear()
	stage.rune_fx.clear()
	for i in offsets.size():
		var e: Dictionary = stage.enemies[i]
		e.body.position = stage.player.position + offsets[i]
		e.hp = 200.0
		e.max_hp = e.hp
		e.elite = false
		e.boss = false
		e.anchored = false

func _tick(count: int) -> void:
	for i in count:
		stage.advance_combat_skills(1.0/60.0,false)

func _check_texture(state: Dictionary, texture: Texture2D, row: int) -> void:
	# Inspect the actual side-shot draw call, including its choice of atlas row.
	var painter := PAINTER.new()
	painter.canvas = Node2D.new()
	painter.state = state
	FX._path_body(painter,state.pos,state.dir,24.0,"星火",.3,1.0,Color.WHITE)
	var body: Sprite2D = painter.sprites[0] as Sprite2D if painter.cursor==1 else null
	_check(body!=null and body.texture==texture and body.region_rect.position.y==row*64,
			state.rune+" 继承原技能贴图")
	painter.canvas.free()

func _drill() -> void:
	var line := [Vector2(117,0),Vector2(190,0),Vector2(270,0)]
	_setup(7,[],line)
	_tick(51)
	_check(stage.build_hits==3 and stage.enemies[1].hp==200,"焰钻在同一目标上打满三段")
	_setup(7,[],line)
	_tick(3)
	stage.enemies[0].body.position += Vector2(0,120)
	_tick(51)
	_check(stage.enemies[0].hp==200 and stage.enemies[1].hp<200,"目标离开后焰钻维持原方向")
	_setup(7,["orbit"],[Vector2(96,0),Vector2(90,84),Vector2(-250,0)])
	stage.player.facing = stage.player.Facing.LEFT
	var first: Dictionary = stage.enemies[0]
	var second: Dictionary = stage.enemies[1]
	first.hp = .01
	_tick(45)
	_check(first.hp<=0 and second.hp<200 and stage.build_hits==3,"环绕首击击杀后沿切线打完余下两段")
	_setup(7,["volley","rapid"],[Vector2(90,0),Vector2(150,-78),Vector2(150,78)])
	var types := {}
	for i in 63:
		_tick(1)
		for f in q.flights:
			if f.has("teeth") and f.teeth>0 and not f.has("target") and not types.has(f.kind):
				types[f.kind] = true
				_check_texture(f.fx,FX.EMBER,1)
	_check(types.has("volley") and types.has("rapid"),"齐射及连射的焰钻都保留钻击次数和独立直线")

func _cross() -> void:
	_setup(4,["pierce"],[Vector2(86,0),Vector2(182,0),Vector2(-240,0)])
	var spun := false
	for i in 50:
		_tick(1)
		for f in q.flights:
			if not spun and f.kind=="pierce" and f.fx.has("cross_spin") and f.p.has("cross_head"):
				spun = true
				_check_texture(f.fx,FX.MOTIONS,28)
	_check(spun and stage.enemies[1].hp<200,"十字星穿透衔接原旋转中心并命中后续目标")

func _tracked() -> void:
	_setup(1,["tracking","volley","rapid"],[Vector2(90,0),Vector2(170,-90),Vector2(170,90)])
	q.fire_lock = stage.enemies[0]
	var rapid := false
	var wings := {}
	for i in 54:
		_tick(1)
		for f in q.flights:
			if not f.has("locked") or f.locked.is_empty(): continue
			if f.kind=="volley": wings[f.locked.body.get_instance_id()] = true
			if f.kind=="rapid" and f.locked.body==stage.enemies[0].body: rapid = true
	_check(rapid and wings.size()>=2,"火球连射优先指定目标，齐射各自锁定")

	_setup(1,["tracking","rapid"],[Vector2(70,0),Vector2(181,0),Vector2(190,95)])
	q.fire_lock = stage.enemies[1]
	_tick(65)
	_check(stage.build_hits>=2 and stage.enemies[0].hp==200 and stage.enemies[1].hp<200,
			"指定后排目标时连射火球也能越过前排")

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
	stage.test_dummy_count = 3
	_drill()
	_cross()
	_tracked()
	stage.free()
	await process_frame
	OS.remove_logger(logger)
	print("DRILL_FOLLOWUP checks=%d failures=%d engine_errors=%d" % [checks,failed,logger.errors])
	quit(1 if failed+logger.errors>0 else 0)
