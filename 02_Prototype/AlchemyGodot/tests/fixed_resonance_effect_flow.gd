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
	verify(field.configure_quality_test(field.BUILD_PRESETS[kind],bindings),"enter "+kind)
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
	verify(field.quality_battle.charge_practice(),"charge "+kind)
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
	star()
	tide()
	crystal()
	aether()
	four_plus_one()
	print("FIXED_RESONANCE_EFFECTS checks=%d failures=%d" % [checks,failures])
	field.queue_free()
	await process_frame
	quit(1 if failures else 0)

func report(id: String, label: String) -> float:
	return float(field.quality_battle.totals.get(id,{}).get(label,0.0))

func four_plus_one() -> void:
	load_case("star_41")
	var salt := "sk_thunder_salt"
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
	var radius := normal_radius*m.stat_factor(rt,"area_up",m._family_cast)
	target.body.position = center
	m._hit_area(rt,center,radius,[target],field.damage_brew_enemy)
	verify(is_zero_approx(report(single,"固形受益施放")),"enemies inside original area do not prove an area benefit")
	target.body.position = center + Vector2(normal_radius*1.15,0)
	m._hit_area(rt,center,radius,[target],field.damage_brew_enemy)
	m._hit_area(rt,center,radius,[target],field.damage_brew_enemy)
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
	rt=m.runtime_for(salt)
	rt.cooldown_left=1
	field.player.locked=false
	field.player.walked_this_frame=true
	field.player.forced_motion=false
	field.player.walk_from=field.player.position-Vector2(30,0)
	field.quality_battle.runes.tick(0.1,field.player.position,[])
	verify(is_equal_approx(report(salt,"急流步进提前秒"),0.1) and is_zero_approx(report(salt,"急流定时提前秒")),"stride contributes walking progress only")
	field.player.walked_this_frame=false
	field.quality_battle.runes.tick(0.1,field.player.position,[])
	verify(is_equal_approx(report(salt,"急流步进提前秒"),0.1),"no stride benefit while standing")

	load_case("aether_41")
	single="sk_copper_stamp"
	field.hp=field.max_health()-1
	rt=begin(single)
	target=field.enemies[0]
	m._hit(rt,target,field.damage_brew_enemy,1,0,0,true,10)
	var expected_shield: float = field.max_health()*0.04-1
	verify(is_equal_approx(report(single,"回流治疗"),1) and is_equal_approx(report(single,"回流新生护盾"),expected_shield),"effective heal and actual new shield accounted separately")
	m._hit(rt,target,field.damage_brew_enemy,1,0,0,true,10)
	verify(is_equal_approx(report(single,"回流新生护盾"),expected_shield),"repeat impact cannot claim second overheal shield")

func star() -> void:
	load_case("star_32")
	var target: Dictionary = field.enemies[0]
	strike("sk_thunder_salt",target)
	verify(target.get("family_fire_mark",false),"live fire mark")
	var hp := float(target.hp)
	strike("sk_soul_needle",target)
	verify(target.hp<hp-10 and not target.has("family_fire_mark"),"alive target detonates once")
	load_case("star_311")
	target = field.enemies[0]
	strike("sk_soul_needle",target)
	var rt := begin("sk_fire_oil")
	var d1 := m._hit(rt,target,field.damage_brew_enemy,1,0,0,true,10)
	field.quality_battle.advance(8.01,true)
	var d2 := m._hit(rt,target,field.damage_brew_enemy,1,0,0,true,10)
	verify(is_equal_approx(d1,19) and is_equal_approx(d2,7),"oil frontloads and deducts ticks beyond its window")
	load_case("star_221")
	target = field.enemies[0]
	var neighbor: Dictionary = field.enemies[1]
	hp = neighbor.hp
	strike("sk_thunder_salt",target)
	strike("sk_copper_stamp",target)
	verify(is_equal_approx(hp,neighbor.hp),"same pair cannot spread")
	strike("sk_soul_needle",target)
	verify(neighbor.hp<hp,"other pair spreads actual hit")
	load_case("star_2111")
	target = field.enemies[0]
	target.hp = 10.0
	neighbor = field.enemies[1]
	strike("sk_thunder_salt",target,100)
	verify(is_equal_approx(float(fx.memory.get("excess",0)),minf(31.5,fx.window.budget*0.5)),"overkill bank uses uncapped hit")
	var follow := strike("sk_mist_flask",neighbor)
	verify(follow>10 and not fx.memory.has("excess"),"singleton takes excess once")

func tide() -> void:
	load_case("tide_32")
	var target: Dictionary = field.enemies[0]
	var start: Vector2 = target.body.position
	strike("sk_mist_flask",target)
	target.body.position += Vector2(70,0)
	strike("sk_thunder_salt",target)
	verify(target.body.position.distance_to(start)<3,"pair recalls ordinary enemy")
	load_case("tide_311")
	target = field.enemies[0]
	var rt := begin("sk_mist_flask")
	var old: Vector2 = field.player.position-Vector2(140,0)
	var zone := {"kind":"zone","runtime":rt,"pos":old,"radius":34.0,"duration":2.0,"left":1.5,"tick_left":0.23,"shared_hits":{}}
	m._add_active(zone)
	strike("sk_thunder_salt",target)
	verify(zone.pos==old,"occupied or too early zone stays")
	field.quality_battle.advance(0.41,true)
	strike("sk_thunder_salt",target)
	verify(zone.pos==target.body.position and is_equal_approx(zone.tick_left,0.23),"same zone moves without resetting tick")
	load_case("tide_221")
	for r: SkillRuntime in m.runtimes:
		r.cooldown_left = 5.0
	m.runtime_for("sk_renewal_flask").cooldown_left = 0
	rt = m.runtime_for("sk_soul_needle")
	field.quality_battle.advance(1,true)
	verify(is_equal_approx(rt.cooldown_left,4.5),"ready healing partner lends half a second")
	field.quality_battle.advance(1,false)
	verify(is_equal_approx(rt.cooldown_left,4.5),"exploration earns no idle credit")
	load_case("tide_2111")
	target = field.enemies[0]
	field.family_preset = m.SKILLS.ATTRIBUTE_TIDE
	strike("sk_mist_flask",target)
	verify(is_equal_approx(fx.projectile_factor(target,true),0.65) and is_equal_approx(fx.projectile_factor(target,false),1.0),"only ordinary missiles inherit tide")
	# Missiles use world coordinates while the five slots resolve on the actors layer.
	field.actors.position += Vector2(60,20)
	var shot := {"position":target.body.global_position,"resonance_speed":0.65}
	field.web_shots.append(shot)
	strike("sk_soul_needle",target)
	verify(not field.web_shots.has(shot),"singleton dispels tagged missile")
	field.actors.position -= Vector2(60,20)

func crystal() -> void:
	load_case("crystal_32")
	var target: Dictionary = field.enemies[0]
	begin("sk_frost_powder")
	begin("sk_spirit_gel")
	verify(fx.memory.get("stored","")=="sk_spirit_gel","crystal triple seals spirit gel from the pair")
	target.body.position = field.player.position
	m.crystal_trait.tick(0.02,field.player.position,field.enemies,field.skill_action_context())
	verify(float(target.get("slow_left",0))>0 and not fx.memory.has("stored"),"guard releases the stored slow at contact")
	load_case("crystal_311")
	target = field.enemies[0]
	strike("sk_thunder_salt",target)
	var rt := begin("sk_frost_powder")
	m.quality_freeze(rt,m._family_cast,target,0.04)
	field.quality_battle.advance(0.05,true)
	verify(target.freeze_left>0.4 and fx.memory.get("fix",0)==0,"one expiring freeze is extended")
	load_case("crystal_221")
	target = field.enemies[0]
	var neighbor: Dictionary = field.enemies[1]
	rt = begin("sk_frost_powder")
	m.quality_freeze(rt,m._family_cast,target,1.0)
	var hp := float(neighbor.hp)
	strike("sk_soul_needle",target)
	verify(is_equal_approx(neighbor.hp,hp-5),"second pair refracts its own attack")
	load_case("crystal_2111")
	field.family_preset = m.SKILLS.ATTRIBUTE_CRYSTAL_CORE
	begin(String(field.BUILD_PRESETS.crystal_2111[0]))
	field.skill_mobility._dew_charge = 0.8
	field.skill_mobility.interrupt_dew()
	verify(field.skill_mobility.dew_is_charging() and m.crystal_trait.remaining<=0,"guard preserves active dew charge once")
	field.skill_mobility.interrupt_dew()
	verify(not field.skill_mobility.dew_is_charging(),"next injury really interrupts")

func aether() -> void:
	load_case("aether_32")
	var target: Dictionary = field.enemies[0]
	field.hp = field.max_health()
	strike("sk_soul_needle",target,50.0)
	strike("sk_thunder_salt",target)
	verify(is_equal_approx(fx.memory.get("red",0.0),5.0),"full health leaves red stored")
	field.hp = field.max_health()*0.3
	var rt := begin("sk_renewal_flask")
	var paid := m.quality_heal(rt,6,field.heal_player,m._family_cast)
	var before: float = field.hp
	fx.hit("sk_thunder_salt",{},target,100.0,10.0,0.0)
	verify(is_equal_approx(field.hp,before) and fx.memory.has("red"),"no actual damage cannot spend red")
	var boosted := strike("sk_thunder_salt",target)
	verify(is_equal_approx(boosted,10.0+paid*0.5) and not fx.memory.has("white"),"white from actual healing empowers damage")
	verify(is_equal_approx(field.hp,before+5.0) and not fx.memory.has("red") and is_equal_approx(report("sk_thunder_salt","红瓶治疗"),5.0),"nonhealing pair spends red after a real hit")
	strike("sk_thunder_salt",target)
	verify(is_equal_approx(field.hp,before+5.0),"red spent at most once")
	load_case("aether_311")
	strike("sk_soul_needle",field.enemies[0])
	# Soul Needle can heal on hit. Measure deferred damage from the HP just before hurt.
	var hp := float(field.hp)
	field.hurt(40.0)
	verify(is_equal_approx(field.hp,hp-28.0) and is_equal_approx(fx.debt,12.0),"forty hit defers twelve")
	var armor: float = fx.prepare_guard("sk_mica_armor",5.0,2)
	verify(is_zero_approx(armor) and is_equal_approx(fx.debt,2.0) and is_equal_approx(field.hp,hp-28.0),"single mica shield pays debt without double absorption")
	field.quality_battle.advance(3.01,true)
	verify(is_zero_approx(fx.debt) and is_equal_approx(field.hp,hp-30.0),"deferred damage settles after three seconds")
	load_case("aether_221")
	var left: Dictionary=field.enemies[0]
	var right: Dictionary=field.enemies[1]
	strike("sk_soul_needle",left)
	strike("sk_thunder_salt",right)
	hp=right.hp
	strike("sk_soul_needle",left,20)
	verify(is_equal_approx(right.hp,hp-5),"two living endpoints transfer one quarter")
	load_case("aether_2111")
	left=field.enemies[0]
	right=field.enemies[1]
	m.quality_slow(begin("sk_spirit_gel"),m._family_cast,left,0.3,1.4)
	strike("sk_soul_needle",left)
	field.damage_enemy(left,left.hp)
	field.quality_battle.advance(0.2,true)
	strike("sk_rift_wedge",right)
	verify(float(right.get("slow_left",0))>=1.19 and float(right.get("slow_left",0))<=1.21,"death carries only remaining slow duration")
