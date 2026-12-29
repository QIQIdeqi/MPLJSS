extends SceneTree
## 真场景与原版受击接口，模拟步由测试场本身执行。资源与档案隔离。
const P := preload("res://scripts/ai_alchemy/protocol.gd")
const C := preload("res://scripts/ai_alchemy/compiler.gd")
const MOCK := preload("res://scripts/ai_alchemy/practice.gd")
const TRIAL := "res://scenes/ai_alchemy/trial.tscn"
const WILDS := "res://scenes/ai_alchemy/wilds.tscn"
const T := preload("res://scripts/ai_alchemy/combat/targets.gd")
const CAT := preload("res://scripts/skills/quality_skill_catalog.gd")
var stage
var checks := 0
var failures := 0

func _initialize() -> void:
	if "--migration-test" not in OS.get_cmdline_user_args():
		quit(2)
		return
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",what)

func _new_spell(shape: String, status := "none", last := "none", i := 3) -> Dictionary:
	var s := MOCK.draft("击中周围敌人",{"family":P.FAMILIES.keys()[i%4],"shape":shape,"cost":2},i)
	s.status = status
	s.finish = last
	s.heal = 12 if shape=="ward" else 0
	s.ticks = 3
	s.targets = 5
	s.duration = 1.5
	s.cooldown = 6
	s.power = 24
	s.aim = "nearest"
	return s

func trial(specs: Array, count := 3) -> void:
	stage = load(TRIAL).instantiate()
	check(stage.prepare_ink(specs,{}),"prepared")
	root.add_child(stage)
	current_scene = stage
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage.crit_chance=0
	stage.arrange(count)
	check(stage.startup_complete and not stage.test_basic_attack and stage.quality_battle.active.is_empty(),"trial isolated")

func step(count: int) -> void:
	for i in count:
		stage.advance_combat_skills(1.0/60.0,false)

func release() -> void:
	stage.clear_combat_effects()
	check(stage.ink.active.is_empty() and stage.ink.fx.active_count()==0,"effects cleaned")
	stage.queue_free()
	await process_frame
	await process_frame

func run() -> void:
	var frozen := JSON.stringify(CAT.SKILLS)
	for shape: String in P.SHAPES:
		trial([_new_spell(shape)])
		step(270)
		var stats: Dictionary = stage.ink.stats
		var slot: Dictionary = stage.ink.slots[0]
		print("INK_FORM ",shape," ",stats)
		check(stats.casts==1 and stats.peak==1 and stats.sound>=1,shape+" cast")
		if shape == "ward":
			check(is_equal_approx(stats.healing,12) and stats.hits==0,shape+" heal")
		else:
			check(stats.hits>0 and stats.damage>0 and stats.damage <= slot.program.max_damage+0.001,shape+" damage")
			check(is_equal_approx(stage.build_damage,stats.damage),shape+" receipt")
		check(stage.ink.active.is_empty(),shape+" lifetime")
		await release()
	for count in [1,3,5]:
		trial([_new_spell("field")],count)
		step(150)
		check(is_equal_approx(stage.ink.stats.damage,24.0*count/mini(3,count)),"area division %d"%count)
		await release()
	for effect in ["freeze","slow","push","pull","root","burn"]:
		trial([_new_spell("beam",effect)],5)
		var enemy: Dictionary = stage.enemies[0]
		var at: Vector2 = enemy.body.position
		step(90)
		var stats: Dictionary = stage.ink.stats
		if effect=="burn":
			check(stats.burn==10 and is_equal_approx(stats.damage,40.0),"per target shared burn")
		else:
			check(stats.control>0 and stats.control<=C.control_limit(stage.ink.slots[0].spec),effect+" bounded")
			if effect in ["push","pull"]:
				check(at.distance_to(enemy.body.position)>5.0,effect+" displacement")
			stage.arrange(3)
			for target in stage.enemies:
				target.control_immune=true
			var before: int = stats.control
			check(before == 0,"trial reset counters")
			step(25)
			check(stats.control==before,effect+" immunity")
		await release()
	for tail in ["burst","echo","return"]:
		trial([_new_spell("bolt","none",tail)])
		step(175)
		check(stage.ink.stats.tail>=1 and stage.ink.stats.damage<=24.001,tail+" hit")
		await release()
	trial([_new_spell("bolt")],1)
	var old: Dictionary = T.token(stage.enemies[0])
	step(11)
	stage.set_test_dummy_count(1)
	step(120)
	check(not T.current(stage,old) and stage.ink.stats.hits==0,"stale target")
	await release()
	for event in ["dodge","moving","hurt","danger","crowd","still"]:
		var spec := _new_spell("bolt")
		spec.trigger=event
		trial([spec],1)
		stage.ink.clear()
		stage.hp = stage.max_health()
		stage.player.walked_this_frame = event=="still"
		step(12)
		check(stage.ink.stats.casts==0,event+" waits")
		match event:
			"dodge": stage.player.dodge_finished.emit(stage.player.position,Vector2.RIGHT)
			"moving": stage.player.walked_this_frame=true
			"hurt": stage.last_hp_loss_frame=Engine.get_physics_frames()
			"danger": stage.hp *= 0.5
			"crowd": stage.set_test_dummy_count(3)
			"still": stage.player.walked_this_frame=false
		step(15)
		check(stage.ink.stats.casts==1,event+" fires")
		await release()
	await _edge_cases()
	await _arena()
	check(frozen==JSON.stringify(CAT.SKILLS) and CAT.ids().size()==200,"original 200")
	print("AI_COMBAT checks=%d failures=%d" % [checks,failures])
	quit(1 if failures else 0)

func _arena() -> void:
	var loadout: Array = []
	for shape: String in ["chain","beam","field","bolt","sigil"]:
		loadout.append(_new_spell(shape,"burn","echo",loadout.size()))
	stage=load(WILDS).instantiate()
	check(stage.prepare_ink(loadout,{}),"wilds prepared")
	stage.field_seed=26
	stage._seed_prepared=true
	root.add_child(stage)
	current_scene=stage
	check(stage.startup_complete and stage.quality_battle.active.is_empty() and stage.profile_path().is_empty(),"wilds isolated")
	for frame in 450:
		if stage.ended:
			break
		stage.hp = stage.max_health()
		if stage.skill_alchemy_open():
			stage.quality_rune_panel.close()
		await physics_frame
		if frame == 90:
			var before: float = stage.ink.clock
			paused=true
			for i in 4: await process_frame
			paused=false
			check(stage.ink.clock==before,"pause freezes AI")
	var stats: Dictionary = stage.ink.stats
	print("INK_WILDS ",stats," enemies=",stage.enemies.size()," kills=",stage.kills)
	check(stats.casts>=5 and stats.hits>0 and stats.damage>0 and stats.peak<=C.MAX_ACTIVE,"wilds actual hits")
	check(stage.ink.fx.active_count()<=40,"effect cap")
	var left: float = stage.ink.slots[0].left
	stage.clear_combat_effects()
	check(stage.ink.slots[0].left==left,"no free cooldown")
	await release()

func _edge_cases() -> void:
	var spell := _new_spell("beam")
	spell.targets = 1
	spell.aim = "elite"
	trial([spell],5)
	stage.enemies[4].elite=true
	step(30)
	check(stage.enemies[4].hp<500 and stage.enemies[0].hp==500,"priority preserved when piercing past a nearer foe")
	stage.player._phase_endpoint=Vector2(100,100)
	stage.player.dodge=0.18
	stage.player.velocity=Vector2(0,200)
	stage.player.knockback_time=0.11
	stage.arrange(1)
	check(stage.player._phase_endpoint==Vector2.INF and stage.player.velocity==Vector2.ZERO and stage.player.dodge==0 and stage.player.knockback_time==0 and stage.build_damage==0,"reset motion, damage and dodge state")
	await release()

	for shape in ["bolt","beam","fan","ring","field","chain","orbit","trail","sigil"]:
		trial([_new_spell(shape)],1)
		var wall := StaticBody2D.new()
		wall.collision_layer = 1
		var zone := CollisionShape2D.new()
		var bounds := RectangleShape2D.new()
		bounds.size = Vector2(5.0,480.0)
		zone.shape=bounds
		wall.add_child(zone)
		wall.position=stage.player.position.lerp(stage.enemies[0].body.position,0.5)
		stage.actors.add_child(wall)
		await physics_frame
		await physics_frame
		check(not T.clear_path(stage,stage.player.position,stage.enemies[0].body.position),shape+" wall test fixture")
		step(190)
		check(stage.ink.stats.casts==0 and stage.ink.stats.hits==0,shape+" blocked by real layer one wall")
		await release()

	trial([_new_spell("chain","freeze","burst")],3)
	for e in stage.enemies: e.hp=2
	step(150)
	check(stage.ink.stats.hits>=2 and stage.ink.stats.damage<=6.001,"chain retargets after kills")
	await release()

	trial([_new_spell("orbit")],1)
	step(10)
	var pilot: Vector2=stage.player.position
	var radius: float=stage.ink.slots[0].program.radius_px
	var first: Dictionary=stage.enemies[0]
	first.body.position=pilot+Vector2(0,3)
	stage.set_physics_process(false)
	stage.enemies.append(stage.enemies[0].duplicate())
	var fresh: Dictionary=stage.enemies[1]
	fresh.body=first.body.duplicate()
	stage.actors.add_child(fresh.body)
	fresh.body.position=pilot+Vector2.DOWN*radius
	step(119)
	check(stage.ink.stats.hits==1 and first.hp==500 and fresh.hp<500,"orbit admits a newly arrived actor")
	await release()

	trial([_new_spell("trail")],1)
	step(42)
	var initial: int=stage.ink.stats.hits
	stage.player.position += Vector2(178,0)
	step(102)
	check(initial==1 and stage.ink.stats.hits==2 and is_equal_approx(stage.ink.stats.damage,16.0),"last footprint pulses once more without doubling")
	await release()

	trial([_new_spell("ward")],1)
	step(15)
	stage.player.position+=Vector2(200,0)
	step(120)
	check(stage.ink.stats.healing==0,"leaving the ward blocks healing")
	await release()

	var a:=_new_spell("beam","freeze")
	var b:=_new_spell("beam","root")
	trial([a,b],1)
	step(15)
	check(stage.ink.stats.casts==2 and stage.ink.stats.control==1,"shared hard-control immunity window")
	stage.arrange(1)
	stage.enemies[0].elite=true
	step(30)
	check(stage.ink.stats.control==0,"elite hard-control immunity")
	stage.arrange(1)
	stage.enemies[0].boss=true
	step(30)
	check(stage.ink.stats.control==0,"boss hard-control immunity")
	await release()

	trial([_new_spell("bolt","none","return")],1)
	stage.ink.clear()
	stage.hp = 0
	step(120)
	check(stage.ink.stats.casts==0 and stage.ink.active.is_empty(),"dead player cannot fire")
	await release()
