extends SceneTree

# Exercise the production SkillManager and field damage receipts against real test-stage actors.
const STAGE := "res://scenes/skill_test_stage.tscn"
var field
var m: SkillManager
var fx
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func verify(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("RESONANCE_EFFECT_FAIL ",label)

func load_case(kind: String, bindings := []) -> void:
	field.set_test_dummy_count(3)
	var ids: Array = field.BUILD_PRESETS[kind].duplicate()
	var singletons := {"star_41":"sk_renewal_flask","crystal_41":"sk_corrosive_flask","tide_41":"sk_fireball","aether_41":"sk_fire_hammer"}
	if singletons.has(kind): ids[3] = singletons[kind]
	verify(field.configure_quality_test(ids,bindings),"enter "+kind)
	m = field.test_skills()
	m.quality_context = field.skill_action_context()
	m.quality_origin = field.player.position
	m.quality_enemies = field.enemies
	for i in field.enemies.size():
		var enemy: Dictionary = field.enemies[i]
		enemy.max_hp = 500.0
		enemy.hp = 500.0
		enemy.anchored = false
		enemy.body.position = field.player.position+Vector2(92+i*27,0)
	verify(field.quality_battle.charge_practice(0),"charge "+kind)
	fx = field.quality_battle.effects
	verify(fx.kind == kind,"active effect matches "+kind)

func begin(id: String) -> SkillRuntime:
	var rt := m.runtime_for(id)
	if rt == null:
		printerr("Missing test runtime ",id)
		return null
	m._begin_cast(rt)
	return rt

func strike(id: String, enemy: Dictionary, raw := 10.0) -> float:
	var rt := begin(id)
	return m._hit(rt,enemy,field.damage_brew_enemy,1.0,0.0,0.0,true,raw)

func run() -> void:
	seed(72119)
	field = load(STAGE).instantiate()
	root.add_child(field)
	current_scene = field
	await process_frame
	field.set_physics_process(false)
	field.crit_chance = 0.0
	_test_blends()
	_test_cycle()
	_test_empty_room()
	_test_resume()
	_test_enhancements()
	four_plus_one()
	print("FIXED_RESONANCE_EFFECTS checks=%d failures=%d" % [checks,failures])
	field.queue_free()
	await process_frame
	quit(1 if failures else 0)

func report(id: String, label: String) -> float:
	return float(field.quality_battle.totals.get(id,{}).get(label,0.0))

func four_plus_one() -> void:
	load_case("star_41")
	var salt := "sk_fireball"
	var single := "sk_renewal_flask"
	var target: Dictionary = field.enemies[0]
	target.hp = 1
	strike(salt,target)
	verify(is_zero_approx(report(salt,"烈性受益施放")),"already lethal base hit is not credited")
	target = field.enemies[0]
	var rt := begin(salt)
	m._hit(rt,target,field.damage_brew_enemy,1,0,0,true,10)
	m._hit(rt,target,field.damage_brew_enemy,1,0,0,true,10)
	verify(is_equal_approx(report(salt,"烈性受益施放"),1),"multi-hit has one strengthened cast receipt")
	rt = begin(single)
	field.hp = field.max_health()-1
	m.quality_heal(rt,10,field.heal_player,m._family_cast)
	verify(is_zero_approx(report(single,"烈性受益施放")),"overheal excluded from receipt")
	field.hp -= 30
	var restored := m.quality_heal(rt,10,field.heal_player,m._family_cast)
	verify(is_equal_approx(restored,14) and is_equal_approx(report(single,"烈性受益施放"),1),"singleton produced extra real healing")

	load_case("crystal_41")
	single = "sk_corrosive_flask"
	rt = begin(single)
	target = field.enemies[0]
	var center: Vector2 = field.player.position
	var normal_radius := rt.radius_px()
	target.body.position = center
	m.quality_enemies = [target]
	m._family_cast.cycle = 1
	m.QUALITY_CASTS._launch(m,rt,center,target,rt.range_px())
	var cloud: Dictionary = m.active.back()
	m.motions.advance(m,cloud,.20,field.damage_brew_enemy)
	verify(is_zero_approx(report(single,"固形受益施放")),"enemies inside original area do not prove an area benefit")
	target.body.position = center + Vector2(normal_radius*1.15,0)
	m.motions.advance(m,cloud,.45,field.damage_brew_enemy)
	m.motions.advance(m,cloud,.45,field.damage_brew_enemy)
	verify(is_equal_approx(report(single,"固形受益施放"),1),"outer fringe hit credited once across ticks")

	load_case("tide_41")
	rt = m.runtime_for(salt)
	rt.cooldown_left=1.0
	m.cast_equipped(0.2,field.player.position,[],field.damage_brew_enemy,field.skill_action_context())
	verify(is_equal_approx(rt.cooldown_left,0.7) and is_equal_approx(report(salt,"急流定时提前秒"),0.1),"timed cooldown reports actual extra advance")
	rt.cooldown_left=0.06
	m.cast_equipped(0.2,field.player.position,[],field.damage_brew_enemy,field.skill_action_context())
	verify(is_equal_approx(report(salt,"急流定时提前秒"),0.1),"ordinary time already enough to ready skill")
	load_case("tide_41",[{"host":salt,"rune":"stride","level":1,"slot":0}])
	rt=begin(salt)
	rt.cooldown_left=1
	field.player.locked=false
	field.player.walked_this_frame=true
	field.player.forced_motion=false
	field.player.walk_from=field.player.position-Vector2(30,0)
	field.quality_battle.runes.tick(0.1,field.player.position,[])
	verify(is_equal_approx(report(salt,"急流步进提前秒"),30.0/64.0*.12*.5) and is_zero_approx(report(salt,"急流定时提前秒")),"stride contributes walking progress only")
	field.player.walked_this_frame=false
	field.quality_battle.runes.tick(0.1,field.player.position,[])
	verify(is_equal_approx(report(salt,"急流步进提前秒"),30.0/64.0*.12*.5),"no stride benefit while standing")

	load_case("aether_41")
	single="sk_fire_hammer"
	field.hp=field.max_health()-1
	rt=begin(single)
	target=field.enemies[0]
	m._hit(rt,target,field.damage_brew_enemy,1,0,0,true,10)
	var expected_shield: float = field.max_health()*0.04-1
	verify(is_equal_approx(report(single,"回流治疗"),1) and is_equal_approx(fx.shield,expected_shield),"effective heal and actual new shield accounted separately")
	m._hit(rt,target,field.damage_brew_enemy,1,0,0,true,10)
	verify(is_equal_approx(fx.shield,expected_shield),"repeat impact cannot claim second overheal shield")

	verify(is_zero_approx(fx.incoming(0.5)) and is_equal_approx(report(single,"共鸣护盾吸收"),0.5),"actual block only")

func _targets(kind: String, count := 1):
	field.set_test_dummy_count(count)
	verify(field.configure_quality_test(field.BUILD_PRESETS[kind],[]),"set "+kind)
	field.hp = field.max_health()
	field.crit_chance = 1.0
	m = field.test_skills()
	m.quality_context = field.skill_action_context()
	m.quality_origin = field.player.position
	m.quality_enemies = field.enemies
	for i in field.enemies.size():
		var e: Dictionary = field.enemies[i]
		e.hp = 10000.0
		e.max_hp = 10000.0
		e.anchored = false
		e.body.position = field.player.position + Vector2(92+18*i,0)
		e.boss = true
		e.elite = false
		e.invulnerable = false
	return field.quality_battle

func _test_blends() -> void:
	var ratios := {"star":{"tide":0.23,"crystal":0.25,"aether":0.21},
		"tide":{"star":0.24,"crystal":0.228,"aether":0.216},
		"crystal":{"star":0.23,"tide":0.24,"aether":0.20},
		"aether":{"star":0.24,"tide":0.21,"crystal":0.20}}
	for main in ratios:
		for accent in ratios[main]:
			for mode in [0,1]:
				var key := "%s_%s %s" % [main,accent,mode]
				var b = _targets(main+"_2111")
				var e: Dictionary = field.enemies[0]
				var init := float(e.hp)
				verify(b.charge_practice(mode,accent),key+" start")
				var ratio := float(ratios[main][accent])
				if mode==1:
					verify(b.last.extra!=accent and b.last.extra!=main,key+" different bonus")
					ratio += float(ratios[main][b.last.extra])/3.0
				var delta: float = ratio*float(b.recipe.budget)*0.65
				for i in 91:
					b.advance(0.1,true)
				verify(absf(init-float(e.hp)-5.0*delta)<0.001,"%s one dose per slot on a single boss expected %.4f actual %.4f" % [key,5.0*delta,init-e.hp])
				verify(is_zero_approx(b.window_left) and b.effects.world.blends.pending.is_empty(),key+" no outstanding release")
				verify(b.effects.shield <= field.max_health()*0.08+0.0001,key+" shield cap")
	var b = _targets("star_2111")
	var e: Dictionary = field.enemies[0]
	b.charge_practice(0,"tide")
	var test_id := str(b.active[4])
	for i in 8:
		b.effects.event(test_id,{"serial":i},"heal",1.0)
	b.advance(0.1,true)
	verify(is_equal_approx(10000.0-e.hp,b.recipe.budget*0.65*0.23),"repeats and heals still consume one charge")
	b.advance(7.9,true)
	verify(is_equal_approx(10000.0-e.hp,b.last.budget*0.65*0.23*5.0),"deadlines never repeat a spent slot")

func _test_cycle() -> void:
	var b = _targets("star_2111")
	var target: Dictionary = field.enemies[0]
	var prev := ""
	var last_strong := 0
	var batch := []
	for n in range(1,37):
		var before: Dictionary = b.cycle.snapshot()
		var rolled: Dictionary = b.cycle.preview(b.recipe)
		verify(rolled == b.recipe and before==b.cycle.snapshot(),"preview is read-only")
		target.invulnerable = true
		b.advance(20.0,true)
		verify(b.beat==n-1 and b.elapsed==20 and before==b.cycle.snapshot(),"invulnerable never eats a roll")
		target.invulnerable = false
		b.advance(0.01,true)
		verify(b.beat==n and b.last==rolled and b.last.accent!=prev,"new non-repeating deal")
		prev = b.last.accent
		batch.append(prev)
		if n%3==0:
			verify("tide" in batch and "aether" in batch and "crystal" in batch,"all three secondary families")
			batch.clear()
		if b.last.strong:
			verify(n-last_strong in [2,3,4],"interval 2-4")
			last_strong=n
		verify(n-last_strong<4,"no dry streak")
		var pre := float(b.window_left)
		target.invulnerable = true
		b.advance(4.0,true)
		verify(is_equal_approx(b.window_left,pre-4.0) and is_equal_approx(b.elapsed,4.01),"both clocks continue without legal targets")
		target.invulnerable = false
		b.advance(pre-4.0,true)
		if rolled.strong:
			verify(b.recipe.accent==rolled.extra,"borrow does not spend the next dose")
		target.hp=10000.0

func _test_empty_room() -> void:
	for key in ["star_41","aether_32","tide_311","crystal_221","star_2111"]:
		var b = _targets(key)
		var target: Dictionary = field.enemies.pop_back()
		var deck: Dictionary = b.cycle.snapshot()
		b.advance(62.0,false)
		verify(b.beat==0 and b.elapsed==20.0 and b.cycle.snapshot()==deck,key+" banks a single charge without rolling")
		target.spawn_grace_left = 0.4
		field.enemies.append(target)
		b.advance(0.01,true)
		verify(b.beat==0 and b.elapsed==20.0,key+" mixed releases respect spawn protection")
		target.erase("spawn_grace_left")
		b.advance(0.1,true)
		verify(b.beat==1 and is_equal_approx(b.window_left,7.9),key+" starts immediately on a legal target")
		field.enemies.clear()
		b.advance(7.9,false)
		verify(is_zero_approx(b.window_left) and b.effects.kind.is_empty() and is_equal_approx(b.elapsed,8.0),key+" ends in the empty room with next charge underway")
		field.enemies.append(target)
	var shell = _targets("crystal_2111")
	shell.charge_practice(0,"aether")
	shell.advance(1.61,true)
	verify(shell.effects.world.blends.pending.size()==1,"first shell is in flight")
	var returning: Dictionary = field.enemies.pop_back()
	shell.advance(1.70,false)
	verify(shell.effects.world.blends.pending.is_empty(),"the airborne shell expires without a target")
	field.enemies.append(returning)
	shell.advance(1.0,true)
	verify(returning.hp==10000.0 and shell.effects.world.blends.pending.is_empty(),"neither a delayed shell nor the missed second slot catches up")
	shell.advance(1.1,true)
	verify(is_equal_approx(10000.0-returning.hp,shell.last.budget*0.65*0.20),"third shell reaches the returned target on its original schedule")

func _test_resume() -> void:
	var b = _targets("crystal_2111")
	b.charge_practice(0,"aether")
	b.advance(1.61,true)
	var save: Dictionary = b.snapshot()
	var prior: Dictionary = b.cycle.snapshot()
	b.restore(save,1)
	verify(b.cycle.snapshot()==prior and b.recipe.accent=="aether","slot deck and pending shell survive save")
	b.advance(0.3,true)
	b.effects.incoming(2)
	b.advance(0.05,true)
	var target: Dictionary = field.enemies[0]
	var unit: float = b.last.budget*0.65*0.20
	verify(is_equal_approx(10000.0-target.hp,unit),"shield break fires once early")
	b.advance(7.2,true)
	verify(is_equal_approx(10000.0-target.hp,unit*5.0),"one shot per shell after transfer")
	for family in ["crystal","aether"]:
		var shell = _targets(family+"_2111",3)
		var pile: Array = field.enemies
		for dummy in pile:
			dummy.body.position = pile[0].body.position
		shell.charge_practice(0,"aether" if family=="crystal" else "crystal")
		shell.advance(1.61,true)
		var total_hp := 0.0
		for dummy in pile:
			total_hp += dummy.hp
		shell.effects.incoming(2)
		shell.advance(0.05,true)
		var hit: float = shell.last.budget*0.65*(0.20 if family=="crystal" else 0.07)
		for dummy in pile:
			total_hp -= dummy.hp
		verify(absf(total_hp-hit)<0.001,family+" shell hits only one overlapping target")
	var d = _targets("tide_311")
	d.charge_practice(1)
	d.advance(2.2,true)
	var mid: Dictionary = d.snapshot()
	var hp := float(field.enemies[0].hp)
	d.restore(mid,1)
	verify(d.last.strong and d.window_left>5 and is_equal_approx(hp,field.enemies[0].hp),"load neither loses strong window nor replays first beat")
	d.advance(5.8,true)
	verify(is_zero_approx(d.window_left) and field.enemies[0].hp<hp,"domain finishes after restore")

func _test_enhancements() -> void:
	for main in ["star","tide","crystal","aether"]:
		var b = _targets(main+"_5")
		b.charge_practice(1)
		verify(is_equal_approx(10000.0-field.enemies[0].hp,b.last.budget*1.5*0.65*4.0/3.0),main+" 5 strong no extra critical")
		b = _targets(main+"_41")
		b.charge_practice(1)
		for id in b.active:
			var single: bool = b.effects.size_of(id)==1
			if main in ["star","crystal"]:
				var key: String = b.REACTIONS.stat_field(id,main=="crystal")
				verify(is_equal_approx(b.effects.factor(id,key),1.4 if single else 1.3),main+" weighted 4+1")
			elif main=="tide":
				verify(is_equal_approx(b.effects.cooldown_factor(id),1.5 if single else 1.375),"tide 4+1")
			else:
				field.hp=5
				b.effects.event(id,{"serial":1},"heal",1.0)
				verify(is_equal_approx(field.hp-5.0,field.max_health()*(0.04 if single else 0.03)),"aether 4+1")
	field.crit_chance = 0.0
