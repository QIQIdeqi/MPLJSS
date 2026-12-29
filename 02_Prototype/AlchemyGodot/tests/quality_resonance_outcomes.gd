extends SceneTree

const STAGE := "res://scenes/skill_test_stage.tscn"
const FUSION := preload("res://scripts/run/quality_fusion.gd")
const DATA := preload("res://data/skills/skill_data.gd")
var field
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func verify(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("PURE_RESONANCE_FAIL ",label)

func prepare(family: String) -> void:
	field.set_test_dummy_count(5)
	verify(field.configure_quality_test(field.BUILD_PRESETS[family+"_5"],[]),"enter "+family)
	for i in 5:
		var enemy: Dictionary = field.enemies[i]
		enemy.hp = 500.0
		enemy.max_hp = 500.0
		enemy.anchored = false
		enemy.body.position = field.player.position + Vector2(-60+30*i,0)
	field.enemies[1].elite = true
	field.enemies[2].boss = true
	field.enemies[3].invulnerable = true
	field.enemies[4].body.position += Vector2(25000,0)

func run() -> void:
	field = load(STAGE).instantiate()
	root.add_child(field)
	current_scene = field
	await process_frame
	field.set_physics_process(false)
	field.crit_chance = 0.0
	for family in ["star","tide","crystal","aether"]:
		test_full_screen(family)
		test_arrival(family)
	test_burning_targets()
	test_heal_receipts()
	test_hold()
	print("PURE_RESONANCE_OUTCOMES checks=",checks," failures=",failures)
	field.queue_free()
	await process_frame
	quit(1 if failures else 0)

func test_full_screen(family: String) -> void:
	prepare(family)
	var battle = field.quality_battle
	var budget := float(battle.recipe.budget)*1.5
	var targets: Array = field.enemies.duplicate()
	field.enemies.append(targets[2])
	var survivors := FUSION.visible_enemies(field)
	verify(survivors.size()==3 and targets[3] not in survivors and targets[4] not in survivors,family+" uses viewport and immunity")
	field.hp = 1.0
	targets[1].slow_factor = 0.50
	targets[1].slow_left = 4.0
	targets[2].slow_immune = true
	battle.advance(19.9,true)
	verify(battle.beat==0 and is_equal_approx(targets[0].hp,500),family+" waits at 19.9 seconds")
	battle.advance(0.1,true)
	field.enemies.pop_back()
	for i in 5:
		var scale: float = [1.0,0.85,0.65,0.0,0.0][i]
		verify(is_equal_approx(500.0-float(targets[i].hp),budget*scale),"%s target %d actual %.2f expected %.2f" % [family,i,500.0-float(targets[i].hp),budget*scale])
	verify(is_equal_approx(battle.fusion_damage,budget*2.5) and is_equal_approx(field.build_damage,budget*2.5),family+" pays three real damage receipts")
	verify(battle.beat==1 and battle.window_left==0 and battle.last.kind==family+"_5",family+" instant settles once")
	battle.advance(0.1,true)
	verify(battle.beat==1 and is_equal_approx(battle.fusion_damage,budget*2.5),family+" no duplicate next frame")
	match family:
		"tide":
			verify(is_equal_approx(targets[0].family_tide_left,DATA.TIDE_SLOW_SECONDS),"surviving ordinary enemy receives slow")
			verify(is_equal_approx(targets[1].slow_left,4) and is_equal_approx(targets[1].slow_factor,0.5),"existing stronger longer slow survives")
			verify(float(targets[2].get("family_tide_left",0))==0,"immune boss damaged without slow")
		"crystal": verify(is_equal_approx(targets[0].fracture_left,DATA.FRACTURE_SECONDS) and is_equal_approx(targets[0].fracture,DATA.FRACTURE_FRACTION),"crystal applies armor fracture")
		"aether": verify(is_equal_approx(field.hp-1.0,minf(budget*2.5*0.08,field.max_health()*0.20)),"return life from actual damage only")

func test_arrival(family: String) -> void:
	prepare(family)
	var b = field.quality_battle
	var targets: Array = field.enemies.duplicate()
	field.enemies.clear()
	b.advance(19.9,false)
	verify(is_equal_approx(b.elapsed,19.9) and b.beat==0,family+" charges in an empty room")
	var fresh: Dictionary = targets[0]
	fresh.spawn_grace_left = 0.6
	fresh.spawn_grace_frame = Engine.get_physics_frames()
	field.enemies.append(fresh)
	field.enemies.append(targets[3])
	field.enemies.append(targets[4])
	verify(not FUSION.living(fresh) and FUSION.visible_enemies(field)==[fresh],family+" only pure resonance sees the fresh target")
	b.advance(0.1,true)
	verify(b.beat==1 and is_equal_approx(500.0-fresh.hp,b.last.budget*1.5),family+" hits a spawn on the exact release frame")
	verify(fresh.get("spawn_grace_left",0.0)==0.6 and targets[3].hp==500 and targets[4].hp==500,family+" leaves spawn protection, immune and offscreen targets intact")
	b.advance(0.1,true)
	verify(field.build_hits==1,family+" newborn is hit once")
	field.enemies.assign(targets)

func test_burning_targets() -> void:
	prepare("star")
	var b = field.quality_battle
	var base := float(b.recipe.budget)*1.5
	var targets: Array = field.enemies.duplicate()
	targets[0].hp = 1.0
	for i in [0,1,4]:
		targets[i].family_burn_left = 0.5
		targets[i].family_burn_elapsed = 0.25
		targets[i].family_burn_damage = DATA.BURN_DAMAGE
	b.advance(20.0,true)
	verify(not targets[0].has("family_burn_left") and targets[0].hp==0 and field.build_dummy_kills==1,"lethal burning target dies once and no longer burns")
	verify(is_equal_approx(targets[1].family_burn_left,DATA.BURN_SECONDS) and is_equal_approx(targets[1].family_burn_elapsed,0.25),"visible target refreshes burn without restarting its tick")
	verify(is_equal_approx(targets[1].family_burn_damage,DATA.BURN_DAMAGE) and is_equal_approx(targets[2].family_burn_damage,DATA.BURN_DAMAGE),"burn applies once per survivor and never stacks")
	verify(is_equal_approx(targets[4].family_burn_left,0.5) and not targets[3].has("family_burn_left"),"offscreen and immune targets are unaffected")
	var total := 1.0+base*(0.85+0.65)
	verify(is_equal_approx(b.fusion_damage,total) and is_equal_approx(field.build_damage,total),"burn does not deal extra instant damage")

func test_heal_receipts() -> void:
	prepare("aether")
	for n in 3:
		field.enemies[n].hp = 1.0
	field.hp = 1.0
	field.quality_battle.advance(20.0,true)
	verify(is_equal_approx(field.quality_battle.fusion_damage,3.0) and is_equal_approx(field.hp,1.24),"overkill cannot be converted into healing")
	prepare("aether")
	for target in field.enemies:
		target.erase("invulnerable")
		target.elite = false
		target.boss = false
		target.body.position = field.player.position
	field.hp=1.0
	field.quality_battle.advance(20,true)
	verify(is_equal_approx(field.hp-1.0,minf(field.max_health()*0.2,field.quality_battle.fusion_damage*0.08)),"large enemy group respects absolute healing cap")

func test_hold() -> void:
	prepare("crystal")
	var b = field.quality_battle
	for target in field.enemies:
		target.invulnerable=true
	b.advance(30,true)
	verify(b.beat==0 and b.elapsed==20 and is_zero_approx(b.fusion_damage),"no target holds one full charge")
	b.advance(5,false)
	verify(b.beat==0 and b.elapsed==20,"charged meter persists while traveling")
	var target: Dictionary = field.enemies[0]
	target.erase("invulnerable")
	b.advance(0.1,true)
	verify(b.beat==1 and is_equal_approx(500.0-target.hp,b.last.budget*1.5) and is_equal_approx(b.elapsed,0.1),"one legal target releases held charge once")
