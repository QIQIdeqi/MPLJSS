extends SceneTree

const CAT := preload("res://scripts/skills/quality_skill_catalog.gd")
const STAGE := "res://scenes/skill_test_stage.tscn"
const STEP := 1.0 / 30.0
const SUPPORT := ["sk_mist_flask","sk_brittle_mark","sk_frost_powder","sk_mica_armor","sk_wind_flask","sk_wind_boots",
	"sk_feather_draught","sk_return_wind_powder","sk_dew_tonic","sk_renewal_flask","sk_pulse_bandage"]

var stage: Variant
var manager: SkillManager
var failures: Array[String] = []
var checks := 0
var cases := 0


func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures.append(detail)
		printerr("FAIL ", detail)

func _run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(1)
		return
	change_scene_to_file(STAGE)
	for frame in 300:
		await process_frame
		if is_instance_valid(current_scene) and current_scene.get("startup_complete"):
			break
	stage = current_scene
	if not is_instance_valid(stage):
		quit(1)
		return
	stage.set_physics_process(false)
	stage.crit_chance = 0.0
	stage.player.set_physics_process(false)
	manager = stage.test_skills()
	for id: String in CAT.ids():
		_single(id)
		await process_frame
	_immune_mist()
	_calibrate()
	_dual_chamber()
	_rune_reaction()
	_base_stat_runes()
	_hud_reasons()
	print("QUALITY_SKILLS_LEVEL_ONE cases=%d checks=%d failures=%d" % [cases, checks, failures.size()])
	quit(1 if not failures.is_empty() else 0)

func _setup(id: String, count := 3, bindings := []) -> void:
	stage.test_dummy_count = count
	_check(stage.configure_quality_test([id], bindings), "equipment " + id)
	stage.skill_mobility.clear()
	stage.hp = 25.0
	stage.test_basic_attack = false
	stage.player.direction = Vector2.RIGHT
	for i in stage.enemies.size():
		var e: Dictionary = stage.enemies[i]
		e.body.position = Vector2(stage.player.position) + Vector2(90 + i * 4, i * 3)
		e.anchored = false
		e.hp = 2000.0
		e.max_hp = 2000.0

func _step(frames: int, moving := false, drift := 0.0) -> void:
	for step in frames:
		stage.player.walk_from = stage.player.position
		stage.player.walked_this_frame = moving
		if moving:
			stage.player.position.x += drift
		stage.advance_combat_skills(STEP, false)

func _single(id: String) -> void:
	_setup(id)
	var body: Node2D = stage.enemies[0].body
	var start := body.position
	var start_hp := float(stage.hp)
	var cast_before := manager.quality_sequence
	var witnessed := false
	match id:
		"sk_wind_boots", "sk_return_wind_powder":
			var origin: Vector2 = stage.player.position
			var scale: float = stage.skill_mobility.choose_dodge(origin, Vector2.RIGHT, true, 64.0)
			stage.skill_mobility._on_dodge_motion(origin,origin+Vector2.RIGHT*64.0*scale,false)
			stage.skill_mobility.on_dodge_finished(origin+Vector2.RIGHT*64.0*scale,Vector2.RIGHT)
			if id == "sk_return_wind_powder":
				scale = stage.skill_mobility.choose_dodge(origin,Vector2.RIGHT,false,64.0)
				stage.skill_mobility._on_dodge_motion(origin,origin+Vector2.RIGHT*64.0*scale,false)
				stage.skill_mobility.on_dodge_finished(origin+Vector2.RIGHT*64.0*scale,Vector2.RIGHT)
			witnessed = scale > 1.0
		"sk_feather_draught":
			_step(33,true,0.25)
			witnessed = stage.player.walk_speed_scale > 1.5
		"sk_fire_oil":
			for e in stage.enemies:
				e.body.position = Vector2(stage.player.position) + Vector2(32.0,0)
			_step(115,true,1.0)
		"sk_dew_tonic":
			_step(75,true,0.25)
			witnessed = stage.hp > start_hp
		"sk_frost_powder":
			_step(13)
			witnessed = float(stage.enemies[0].get("freeze_left",0.0)) > 0
		"sk_mica_armor":
			_step(2)
			witnessed = manager.mica_layers() == 3 and is_equal_approx(manager.absorb_mica(20.0,stage.player.position),6.0)
		"sk_wind_flask":
			_step(3)
			witnessed = start.distance_to(body.position) > 5.0

		"sk_mist_flask":
			var entrants: Array = []
			var record := func(enemy): entrants.append(enemy.body.get_instance_id())
			manager.mist_contact.connect(record)
			_step(28)
			manager.mist_contact.disconnect(record)
			_check(entrants.size()==stage.enemies.size() and stage.enemies.all(func(e): return e.body.get_instance_id() in entrants), "first mist contact registers each reagent target once")
			witnessed = stage.enemies.all(func(enemy):return enemy.get("slow_left",0.0) > 0 and is_equal_approx(float(enemy.slow_factor),0.4))
			_step(85)
			_check(stage.build_hits == 0 and stage.build_damage == 0.0 and stage.enemies.all(func(enemy):return enemy.hp == 2000.0), "mist slows every entrant without a damage tick")
		"sk_brittle_mark":
			_step(35)
			witnessed = manager.brittle_damage_multiplier(stage.enemies[0]) > 1.0
		"sk_renewal_flask", "sk_pulse_bandage":
			_step(85)
			witnessed = stage.hp > start_hp
		_:
			_step(110)
	var evidence := witnessed if id in SUPPORT else float(stage.build_damage) > 0.0
	_check(manager.quality_sequence > cast_before and evidence, "%s cast=%s damage=%.2f support=%s" % [id,manager.quality_sequence,float(stage.build_damage),witnessed])
	cases += 1

func _calibrate() -> void:
	# A partial loadout never receives bonus damage from the previous six-second system.
	for targets in [1, 3, 5]:
		_setup("sk_blast_flask",targets)
		_step(20)
		var per_enemy: float = 42.0 / mini(3, targets)
		for e in stage.enemies:
			_check(is_equal_approx(2000.0-float(e.hp),per_enemy), "base flask shared over %d targets" % targets)
	for id in ["sk_thunder_salt","sk_soul_needle","sk_renewal_flask"]:
		_setup(id,1)
		var start_hp := float(stage.hp)
		_step(149)
		if id == "sk_renewal_flask":
			_check(is_equal_approx(float(stage.hp)-start_hp,12.0),"base healing ticks: 12")
		else:
			_check(is_equal_approx(float(stage.build_damage),20.0),id+" base attack sequence: 20")
	_setup("sk_mica_armor",1)
	_step(1)
	var total := manager.absorb_mica(3.0,stage.player.position)
	total += manager.absorb_mica(30.0,stage.player.position)
	total += manager.absorb_mica(30.0,stage.player.position)
	_check(is_equal_approx(total,15.0),"three original armor layers absorb 3 + 6 + 6")
	_setup("sk_renewal_flask",1)
	stage.hp = stage.max_health()-3.0
	_step(74)
	_check(is_equal_approx(stage.hp,stage.max_health()),"pool clamps to maximum HP")
	_setup("sk_frost_powder",3)
	stage.enemies[2].boss = true
	_step(18)
	_check(is_equal_approx(float(stage.enemies[0].get("freeze_left",0)),1.1) and is_equal_approx(float(stage.enemies[1].get("freeze_left",0)),1.1) and not stage.enemies[2].get("freeze_left",0),"native two-target freeze and boss immunity")

func _dual_chamber() -> void:
	var host := "sk_dual_chamber_needle"
	_setup(host, 5)
	var origin: Vector2 = stage.player.position
	var offsets := [Vector2(260,0), Vector2(182,-15), Vector2(118,10), Vector2(68,0), Vector2(25,0)]
	for i in offsets.size():
		stage.enemies[i].body.position = origin + offsets[i]
	stage.hp = stage.max_health()
	_step(15)
	_check(stage.build_hits == 0, "needle ignores nearer targets on its outward flight")
	_step(4)
	_check(stage.build_hits == 1 and is_equal_approx(stage.enemies[0].hp, 1980.0),
			"the farthest enemy takes 20 and the needle pauses before opening")
	_step(45)
	_check(stage.build_hits == 4 and is_equal_approx(stage.build_damage, 50.0)
			and is_equal_approx(stage.enemies[0].hp, 1970.0)
			and stage.enemies.filter(func(e): return is_equal_approx(e.hp, 1990.0)).size() == 2,
			"at most three distinct return hits deal ten each, including the anchor")

	# At y=50 the side dummy is outside 48 px, inside the first +25% upgrade.
	for wide in [false, true]:
		var bindings := [{"host":host, "slot":0, "level":1, "rune":"area_up"}] if wide else []
		_setup(host, 3, bindings)
		stage.enemies[0].body.position = stage.player.position + Vector2(226,0)
		stage.enemies[1].body.position = stage.player.position + Vector2(122,50)
		stage.enemies[2].body.position = stage.player.position + Vector2(113,-64)
		_step(45)
		_check(is_equal_approx(stage.enemies[1].hp, 1990.0 if wide else 2000.0)
				and is_equal_approx(stage.enemies[2].hp, 2000.0),
				"needle return only reaches the extra target with a wider sweep, expanded=%s" % wide)
		if wide:
			var uid: String = stage.quality_battle.runes.slots[host][0]
			_check(stage.quality_battle.runes.marks.has(uid), "the additional return hit activates the area rune")

	_setup(host, 3, [{"host":host, "slot":0, "level":1, "rune":"bounce"}])
	stage.enemies[0].body.position = stage.player.position + Vector2(224,0)
	stage.enemies[1].body.position = stage.player.position + Vector2(150,86)
	stage.enemies[2].body.position = stage.player.position + Vector2(34,-132)
	stage.hp = stage.max_health()
	_step(24)
	# Original hits have landed. The two off-axis bounces cannot roll the family trait.
	stage.hp -= 30.0
	var before_return := float(stage.hp)
	_step(40)
	_check(stage.build_hits == 4 and is_equal_approx(stage.enemies[0].hp, 1970.0)
			and is_equal_approx(stage.enemies[1].hp, 1989.0) and is_equal_approx(stage.enemies[2].hp, 1989.0),
			"two tier-I bounces each deal 55% of 20 to a different off-axis target without another sweep")
	_check(is_equal_approx(stage.hp - before_return, 10.0), "the bounced projectile does not produce a second heal")

	_setup(host, 1)
	var before_miss := float(stage.hp)
	_step(2)
	stage.enemies[0].hp = 0.0
	_step(60)
	_check(stage.build_hits == 0 and is_equal_approx(stage.hp, before_miss) and manager.active.is_empty(),
			"losing the only target in flight cancels the return and healing")

func _rune_reaction() -> void:
	var ids := ["sk_thunder_salt","sk_soul_needle","sk_blast_flask"]
	var binds := [{"host":ids[0],"rune":"film","level":3,"slot":0},
		{"host":ids[1],"rune":"extract","level":2,"slot":0},{"host":ids[2],"rune":"concentrate","level":3,"slot":0}]
	_check(stage.configure_quality_test(ids,binds),"rune comparison equips both qualities")
	for e in stage.enemies:
		e.hp = 2000.0
		e.max_hp = 2000.0
	_step(20)
	_check(is_zero_approx(stage.quality_battle.runes.absorb_damage(10)),"salt shield III absorbs 10")
	var needle: SkillRuntime = manager.runtime_for("sk_soul_needle")
	var old := needle.cooldown_left
	stage.quality_battle.runes.on_xp_pickup()
	_check(needle.cooldown_left < old,"needle extract II shortens active cooldown")
	stage.quality_battle.advance(6.0,true)
	_check(stage.quality_battle.last.is_empty() and is_zero_approx(stage.quality_battle.elapsed),"runes work with three skills while five-slot resonance stays dormant")

func _stat_setup(host: String, rune: String, tier: int) -> void:
	var bindings := []
	if tier > 0:
		bindings.append({"host":host, "rune":rune, "level":tier, "slot":0 if rune=="quick" else 1})
	_setup(host, 1, bindings)

func _base_stat_runes() -> void:
	for tier in [0, 1, 2, 3]:
		_stat_setup("sk_thunder_salt", "damage_up", tier)
		_step(22)
		var expected: float = [10.0, 12.5, 15.0, 18.0][tier]
		_check(is_equal_approx(stage.build_damage, expected), "damage tier %d actual %.2f" % [tier, stage.build_damage])
		_stat_setup("sk_renewal_flask", "heal_up", tier)
		_step(75)
		expected = 25.0 + 12.0 * [1.0, 1.30, 1.55, 1.85][tier]
		_check(is_equal_approx(stage.hp, expected), "healing tier %d actual %.2f" % [tier, stage.hp])
		_stat_setup("sk_renewal_flask", "zone_time", tier)
		_step(112)
		_check(is_equal_approx(stage.hp, [37.0,40.0,46.0,46.0][tier]), "pool grants only complete pulses in first 112 steps at tier %d actual %.2f" % [tier, stage.hp])

	for tier in [0, 3]:
		_stat_setup("sk_renewal_flask", "area_up", tier)
		_step(1)
		stage.player.position.x += 88.0
		_step(68)
		_check(is_equal_approx(stage.hp, 37.0 if tier else 25.0), "extended healing radius at 88px tier %d actual %.2f" % [tier, stage.hp])
		_stat_setup("sk_frost_powder", "control_time", tier)
		_step(20)
		var frozen := float(stage.enemies[0].get("freeze_left", 0.0))
		_check(is_equal_approx(frozen, 1.1 * (2.0 if tier else 1.0)), "actual freeze duration tier %d actual %.3f" % [tier, frozen])
		_stat_setup("sk_wind_flask", "push_distance", tier)
		var before: Vector2 = stage.enemies[0].body.position
		_step(4)
		var pushed := before.distance_to(stage.enemies[0].body.position)
		_check(absf(pushed - 1.3*64.0*(1.90 if tier else 1.0)) < 0.1, "physical push tier %d actual %.2f" % [tier, pushed])
		_stat_setup("sk_thunder_salt", "cast_range", tier)
		stage.enemies[0].body.position = stage.player.position + Vector2.RIGHT * 405.0
		_step(20)
		_check((stage.build_damage > 0.0) == (tier > 0), "range reaches distant target only with rune tier %d" % tier)
		_stat_setup("sk_thunder_salt", "quick", tier)
		_step(72)
		_check(stage.build_casts.get("sk_thunder_salt", 0) == (2 if tier else 1), "original quick cooldown tier %d" % tier)

	var arrival := []
	for tier in [0, 3]:
		_stat_setup("sk_copper_stamp", "area_up", tier)
		var mark_center: Vector2 = stage.enemies[0].body.position
		_step(1)
		stage.enemies[0].body.position = mark_center + Vector2.DOWN * 64.0
		_step(25)
		_check((stage.build_damage > 0.0) == (tier > 0), "stamp hits only inside enlarged square tier %d" % tier)
		if tier > 0:
			var mark_uid: String = stage.quality_battle.runes.slots.sk_copper_stamp[1]
			_check(stage.quality_battle.runes.marks.get(mark_uid,{}).get("host") == "sk_copper_stamp", "expanded stamp contact activates the equipped area rune")
			_stat_setup("sk_copper_stamp", "area_up", tier)
			_step(27)
			_check(stage.build_damage > 0 and stage.quality_battle.runes.marks.is_empty(), "ordinary center contact does not mark the area rune")
		_stat_setup("sk_mist_flask", "zone_time", tier)
		_step(90)
		var pools: Array = manager.active.filter(func(item):return item.kind == "zone" and not item.get("finished",false))
		_check(pools.size() == (1 if tier else 0) and stage.build_hits == 0,"extended mist stays harmless tier %d"%tier)
		_stat_setup("sk_dual_chamber_needle", "shot_speed", tier)
		stage.enemies[0].body.position = stage.player.position + Vector2.RIGHT * 180.0
		var frames := 0
		while frames < 60 and stage.build_damage <= 0:
			_step(1)
			frames += 1
		arrival.append(frames)
	_check(arrival[1] < arrival[0] and arrival[0] < 60, "actual projectile arrives earlier %s" % [arrival])
	_stat_setup("sk_copper_stamp", "damage_up", 3)
	_step(1)
	var equipped = stage.quality_battle.runes
	equipped.relocate(equipped.slots.sk_copper_stamp[1], "", -1)
	_step(23)
	_check(is_equal_approx(stage.build_damage,36.0*1.8) and equipped.marks.is_empty(), "in-flight stamp keeps original damage and detached rune stays inactive")

	_setup("sk_thunder_salt", 1)
	var bindings := []
	for entry in [["cast_range", 0], ["damage_up", 1], ["shot_speed", 2], ["pierce", 3]]:
		bindings.append({"host":"magic_bolt", "rune":entry[0], "slot":entry[1], "level":3})
	_check(stage.configure_quality_test([], bindings, 1, true), "ten-slot magic bolt accepts three numeric runes and pierce")
	var foe: Dictionary = stage.enemies[0]
	foe.body.position = stage.player.position + Vector2.RIGHT * 180.0
	foe.hp = 1000.0
	stage.until_attack = 0.0
	stage.advance_combat_skills(STEP, true)
	_check(stage.basic_projectiles.size() == 1, "bolt acquires target beyond 148px")
	if stage.basic_projectiles.size() == 1:
		var shot: Dictionary = stage.basic_projectiles[0]
		_check(is_equal_approx(shot.speed, 1240.0), "bolt flight speed doubles")
		stage.advance_basic_projectiles(0.2)
		_check(is_equal_approx(1000.0 - float(foe.hp), stage.basic_bolt_damage()*1.8), "bolt boosted impact resolves on target")
		var onward: Array = stage.quality_battle.runes.flights.filter(func(f): return f.kind == "pierce")
		_check(onward.size() == 1 and is_equal_approx(onward[0].start.distance_to(onward[0].goal),148.0*1.7-180.0),
			"speed preserves the remaining enhanced reach after contact")
	stage.clear_combat_effects()

func _hud_reasons() -> void:
	var rack = stage.practice_rack
	_setup("sk_renewal_flask",1)
	stage.hp = stage.max_health()
	_step(2)
	stage._process(0.1)
	rack.get_node("BottleHit0").mouse_entered.emit()
	stage._process(0.1)
	_check("满血" in rack.tip_body.text,"full health reason displayed on HUD flask")
	_setup("sk_soul_needle",1,[{"host":"sk_soul_needle","rune":"pierce","slot":1,"level":2}])
	_step(42)
	stage._process(0.1)
	rack.get_node("BottleHit0").mouse_entered.emit()
	stage._process(0.1)
	_check("未命中后排" in rack.tip_body.text,"no rear enemy reason displayed on HUD flask")

func _immune_mist() -> void:
	_setup("sk_mist_flask")
	stage.enemies[0].boss=true
	stage.enemies[1].slow_immune=true
	stage.enemies[2].control_immune=true
	var hits: Array=[]
	var receive:=func(enemy): hits.append(enemy.body.get_instance_id())
	manager.mist_contact.connect(receive)
	_step(28)
	manager.mist_contact.disconnect(receive)
	for target in stage.enemies:
		_check(hits.count(target.body.get_instance_id())==1,"immune target still receives reagent once")
		_check(target.get("slow_left",0.0)<=0.0,"reagent does not bypass slow immunity")
		_check(target.hp==2000.0,"no standalone mist damage")
