extends SceneTree

# Exercise actual cast and kill receipts. The stage's dummy respawn timer is
# deliberately held still to test an exhausted target list.
const STEP := 1.0 / 60.0
const FIREBALL := "sk_fireball"
const BOLT := "magic_bolt"
const DUMMY := preload("res://scripts/skill_test_dummy.gd")
const CATALOG := preload("res://scripts/skills/quality_rune_catalog.gd")
var stage: Variant
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("KILL_CHAIN_FAIL ", label)

func _run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	change_scene_to_file("res://scenes/menu.tscn")
	await scene_changed
	current_scene.get_node("Actions/SkillTest").pressed.emit()
	await scene_changed
	stage = current_scene
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage.crit_chance = 0.0
	var reactions := preload("res://scripts/run/quality_reactions.gd")
	check(reactions.stat_field("sk_mist_flask",false) == "control", "mist amplifies slow duration")
	check(reactions.stat_field("sk_bubble",true) == "range", "bubble amplifies reach")
	check((CATALOG.GENERAL + CATALOG.SPECIAL).slice(0,30) == preload("res://scripts/hd2d/rune_icons.gd").ORDER.slice(0,30), "original 30 stone indices unchanged")
	check(not CATALOG.supports("sk_mist_flask","kill_chain"), "non-damaging mist is ineligible")
	for host in CATALOG.CHART.ids() + [BOLT]:
		var native_chain: bool = host == "sk_soul_orb_v9"
		check(CATALOG.supports(host,"kill_chain") == (CATALOG.supports(host,"damage_up") and not native_chain), host + " eligibility")
	for level in [1,2,3]:
		_limit(FIREBALL,level)
		_limit(BOLT,level)
	_stops()
	_group_and_ticks()
	_split()
	_source_and_cycle()
	await _damage_hosts()
	await _practice_layout()
	print("KILL_CHAIN checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)

func _equip(host: String, level: int, companion := "") -> void:
	var bindings := [{"host":host,"slot":0,"rune":"kill_chain","level":level}]
	if not companion.is_empty():
		bindings.append({"host":host,"slot":1,"rune":companion,"level":1})
	stage.test_dummy_count = 5
	check(stage.configure_quality_test([] if host == BOLT else [host],bindings), host + " equips")
	while stage.enemies.size() < 7:
		var target: Dictionary = stage.enemies[0].duplicate()
		target.body = DUMMY.new()
		stage.actors.add_child(target.body)
		stage.enemies.append(target)
	for i in stage.enemies.size():
		var entry: Dictionary = stage.enemies[i]
		entry.hp = 1.0
		entry.max_hp = 1.0
		entry.body.position = stage.player.position + Vector2(32+i*11,0)

func _tick(frames: int) -> void:
	for i in frames:
		stage.advance_combat_skills(STEP,false)

func _limit(host: String, level: int) -> void:
	_equip(host,level)
	stage.advance_combat_skills(STEP,host == BOLT)
	var count := 3 + level
	if host == BOLT:
		var initial: float = stage.until_attack
		for frame in 90:
			stage.quality_battle.runes.tick(STEP,stage.player.position,stage.enemies)
			stage.advance_basic_projectiles(STEP)
		check(is_equal_approx(initial,stage.until_attack),"bolt follow-ups preserve the ordinary cooldown")
	else:
		var runtime: SkillRuntime = stage.test_skills().runtime_for(host)
		var initial := runtime.cooldown_left
		_tick(90)
		check(is_equal_approx(runtime.cooldown_left, initial-90.0*STEP), "no cooldown reset during chain")
	check(stage.build_casts.get(host,0) == count and stage.build_dummy_kills == count,
			"%s L%d stops after %d releases, including the first" % [host,level,count])
	check(stage.enemies.size() == 7-count, "live targets remain when the cap is hit")

func _stops() -> void:
	_equip(FIREBALL,3)
	stage.enemies[1].hp = 500.0
	_tick(55)
	check(stage.build_casts.get(FIREBALL,0) == 2 and stage.build_dummy_kills == 1, "a survivor ends a run")
	_equip(FIREBALL,3)
	for i in range(1,7):
		stage.enemies[i].body.position.x += 1800.0
	_tick(25)
	check(stage.build_casts.get(FIREBALL,0) == 1 and stage.build_dummy_kills == 1, "no target means no empty cast")
	stage.enemies[0].body.position = stage.player.position + Vector2(60,0)
	_tick(25)
	check(stage.build_casts.get(FIREBALL,0) == 1, "no banked repeat for a later target")
	_equip(FIREBALL,3)
	_tick(1)
	var runes = stage.quality_battle.runes
	check(runes.relocate(runes.slots[FIREBALL][0],"",-1), "unequip in flight")
	_tick(25)
	check(stage.build_casts.get(FIREBALL,0) == 1 and stage.build_dummy_kills == 1, "a detached rune cannot repeat")

func _group_and_ticks() -> void:
	for host in ["sk_blast_flask","sk_corrosive_flask"]:
		_equip(host,3)
		for i in range(3,7):
			stage.enemies[i].hp = 500.0
		_tick(120)
		check(stage.build_dummy_kills >= 2 and stage.build_casts.get(host,0) == 2,
				host + " multi-kill earns only one new cast")
	_equip("sk_corrosive_flask",3)
	for i in range(1,7):
		stage.enemies[i].hp = 500.0
	_tick(60)
	check(stage.build_casts.get("sk_corrosive_flask",0) == 2, "first lethal pool tick earns a follow-up")
	var zones: Array = stage.test_skills().active.filter(func(s): return s.get("area",false))
	check(zones.size() >= 1, "the first pool is still ticking")
	if not zones.is_empty():
		var serial := int(zones[0].family_cast.serial)
		check(not stage.quality_battle.runes.claim_kill_chain("sk_corrosive_flask",serial,1,1),
				"the original zone's later kills cannot open another branch")

func _split() -> void:
	_equip(FIREBALL,1,"split")
	_tick(90)
	var waves := {}
	for rec in stage.quality_battle.runes.casts.values():
		if rec.get("_host","")==FIREBALL:
			waves[rec._wave.serial] = true
	check(waves.size()==4, "each wave only earns one follow-up across all split hits")
	check(stage.build_dummy_kills==7 and stage.build_casts.get(FIREBALL,0)<=8, "each of four waves may split once and stops without targets")

func _source_and_cycle() -> void:
	_equip("sk_fireball",3,"burst")
	stage.enemies[0].hp = 500.0
	_tick(45)
	check(stage.build_dummy_kills > 0 and stage.build_casts.get("sk_fireball",0) == 2,
			"a burst kill can claim the wave exactly once")
	_equip(FIREBALL,1)
	_tick(90)
	check(stage.build_dummy_kills == 4, "first chain stops at its own cap")
	_tick(90)
	check(stage.build_dummy_kills == 7 and stage.build_casts.get(FIREBALL,0) == 7,
			"a new cooldown cycle earns its own repeats independently")

func _toughen_survivors(start: int) -> void:
	for i in range(start,stage.enemies.size()):
		stage.enemies[i].hp = 500.0
		stage.enemies[i].max_hp = 500.0

# One lethal target and durable neighbours let every damage skill recast,
# even when its first hit covers the whole group. Hold natural casts back.
func _damage_hosts() -> void:
	for host in CATALOG.CHART.ids():
		if not CATALOG.supports(host,"kill_chain"):
			continue
		_equip(host,1)
		stage.hp = 25.0
		stage.test_basic_attack = false
		var number := CATALOG.CHART.number(host)
		var rt: SkillRuntime = stage.test_skills().runtime_for(host)
		var approach := number in [28,29,58,88,108,128]
		# Hotspot chooses a fresh random target per pulse. Make the first
		# pulse lethal regardless of target, then toughen all survivors.
		if number != 47:
			_toughen_survivors(1)
		var victim: Dictionary = stage.enemies[0]
		if approach:
			for i in stage.enemies.size():
				stage.enemies[i].body.position = stage.player.position + Vector2(228+4*i,24*i)
		elif number == 5:
			victim.body.position = stage.player.position + Vector2.RIGHT * rt.range_px() * .25
		elif number in [44,63]:
			# The closer, sturdy dummy aims along the gap between the two lanes.
			var lane := rt.radius_px() * (1.0 if number == 44 else .74)
			victim.body.position = stage.player.position + Vector2(68,lane)
		elif number == 83:
			# Any three random acid splashes should reach the weak dummy.
			for i in stage.enemies.size():
				stage.enemies[i].body.position = stage.player.position + Vector2(48+2*i,0)
		for frame in 126:
			if approach and frame >= 12 and stage.build_dummy_kills == 0:
				victim.body.position = Vector2(victim.body.position).move_toward(stage.player.position,192.0*STEP)
			if number in [26,69,109,139]:
				stage.player.walked_this_frame = true
				stage.player.walk_from = stage.player.position
				stage.player.position.x += 1.75
			if frame == 14 and number in [80,129]:
				for e in stage.enemies: e._hit_counter = int(e.get("_hit_counter",0))+1
			stage.advance_combat_skills(STEP,false)
			if number == 47 and stage.build_dummy_kills == 1:
				_toughen_survivors(0)
			if stage.build_casts.get(host,0) >= 1:
				rt.cooldown_left = 10.0
			if stage.build_casts.get(host,0) >= 2:
				break
		stage.player.walked_this_frame = false
		check(stage.build_dummy_kills == 1 and stage.build_casts.get(host,0) == 2,
				host + " triggers one additional cast from a real kill")
		await process_frame

# Run the same low-health fixture as the practice panel, including the real
# target revival and cooldown clocks. Capturing is optional and local.
func _practice_layout() -> void:
	const HOST := "sk_fireball"
	var folder := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			folder = arg.trim_prefix("--capture-dir=")
	if not folder.is_empty() and (DisplayServer.get_name()=="headless" or DirAccess.make_dir_recursive_absolute(folder)!=OK):
		check(false,"capture folder needs a rendered view")
		return
	for level in [1,2,3]:
		var binding := {"host":HOST,"slot":0,"rune":"kill_chain","level":level}
		check(stage.configure_quality_test([HOST],[binding]),"prepare fireball chain")
		stage.test_basic_attack = false
		stage.prepare_quality_example(HOST,"kill_chain")
		check(stage.enemies.size()==6 and stage.enemies.all(func(e):return e.hp==1.0),"six weak practice targets")
		if level == 3 and not folder.is_empty():
			stage._build_panel.hide()
			# Let the preceding cases' one-shot visuals finish before recording.
			for i in 45:
				await process_frame
		for frame in range(1,64):
			stage._physics_process(1.0/30.0)
			if level == 3 and not folder.is_empty():
				await process_frame
				await RenderingServer.frame_post_draw
				var view := root.get_texture().get_image()
				var box := Rect2i(view.get_width()/2-364,view.get_height()/2-218,728,384)
				check(view.get_region(box).save_jpg(folder.path_join("sk_kill_chain-%03d.jpg"%frame),0.94)==OK,"practice recording")
		print("CHAIN_DEMO tier=",level," casts=",stage.build_casts.get(HOST,0)," kills=",stage.build_dummy_kills)
		check(stage.build_casts.get(HOST,0)==3+level and stage.build_dummy_kills==3+level,"normal clock chain tier "+str(level))
