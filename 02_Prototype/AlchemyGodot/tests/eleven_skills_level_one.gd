extends SceneTree

const DATA := preload("res://data/skills/skill_data.gd")
const STAGE := "res://scenes/skill_test_stage.tscn"
const IDS := [
	&"sk_magnesium_ribbon", &"sk_cinder_moths", &"sk_copper_stamp", &"sk_ember_flail",
	&"sk_iceland_prism", &"sk_geode_jaws", &"sk_mica_armor", &"sk_sandcrystal_die",
	&"sk_shadow_shuttle", &"sk_wraith_whale", &"sk_vital_scales",
]

var manager: SkillManager
var enemies: Array[Dictionary] = []
var bodies: Array[Node2D] = []
var player := Vector2.ZERO
var facing := Vector2.RIGHT
var wall_x := INF
var player_hp := 90.0
var hits: Array = []
var effects: Array = []
var cast_count := 0
var checks := 0
var failures := 0

class RuntimeLog extends Logger:
	var errors := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _why: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != Logger.ERROR_TYPE_WARNING:
			errors += 1

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		printerr("Run with --migration-test and an isolated APPDATA directory.")
		quit(1)
		return
	var runtime_log := RuntimeLog.new()
	OS.add_logger(runtime_log)
	for id in IDS:
		_start(id)
		_step(0.30)
		_expect(manager.runtime_for(id).ready() and cast_count == 0 and hits.is_empty(),
			"%s waits for an enemy without consuming cooldown" % id)
	for delta: float in [0.01, 0.8]:
		_ribbon(delta)
		_flail(delta)
		_die(delta)
		_distillate(delta)
		_distillate_side_walls(delta)
	_moths()
	_stamp()
	_prism()
	_jaws()
	_spool()
	_scales()
	_armor()
	_stage_combat()
	_production_combat()
	manager.clear()
	for body in bodies:
		body.free()
	await process_frame
	_expect(runtime_log.errors == 0, "no engine or script errors while running the checks")
	OS.remove_logger(runtime_log)
	print("ELEVEN_SKILLS_LEVEL_ONE checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)

func _expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", label)

func _start(id: StringName) -> void:
	if manager:
		manager.clear()
	manager = SkillManager.new()
	manager.setup(&"initial", self)
	manager.basic_skill_cast.connect(func() -> void: cast_count += 1)
	enemies.clear()
	hits.clear()
	effects.clear()
	player_hp = 90
	player = Vector2.ZERO
	facing = Vector2.RIGHT
	wall_x = INF
	cast_count = 0
	_expect(manager.add_skill(id) and manager.runtime_for(id).level == 1, "equip %s at level 1" % id)

func _enemy(x: float, y := 0.0) -> Dictionary:
	var body := Node2D.new()
	body.position = Vector2(x,y)
	bodies.append(body)
	var entry := {"body":body, "hp":100.0, "boss":false, "elite":false}
	enemies.append(entry)
	return entry

func _step(seconds: float) -> void:
	manager.cast_equipped(seconds, player, enemies, _damage, {
		"bounds":Rect2(-640,-640,1280,1280), "clip_segment":_clip,
		"heal":_heal, "missing_health":100.0 - player_hp, "facing":facing})

func _run_for(duration: float, step: float) -> void:
	var count := ceili(duration / step)
	for i in count:
		_step(minf(step, duration - i * step))

func _damage(entry: Dictionary, amount: float, _seconds: float, _scale: float, _color: Color) -> float:
	var received := 0.0 if entry.get("immune", false) else minf(entry.hp, amount)
	entry.hp -= received
	hits.append(int(entry.body.get_instance_id()))
	return received

func _heal(amount: float) -> float:
	var restored := minf(amount, 100.0 - player_hp)
	player_hp += restored
	return restored

func _clip(a: Vector2, b: Vector2) -> Vector2:
	if is_finite(wall_x) and (a.x - wall_x) * (b.x - wall_x) < 0:
		return a.lerp(b, (wall_x - a.x) / (b.x - a.x))
	return b

func play_skill_fx(fx: Dictionary) -> void:
	effects.append(fx.skill_id)

func _ribbon(dt: float) -> void:
	_start(IDS[0])
	var center := _enemy(150)
	_step(0)
	var path: PackedVector2Array = manager.active[0].points
	_expect(path.size() == 17 and path[8].distance_to(center.body.position) < 0.01,
		"ribbon crosses its target on a continuous curved centerline")
	var early := _enemy(path[3].x, path[3].y)
	var late := _enemy(path[13].x, path[13].y)
	_run_for(.51, dt)
	_expect(early.hp == 74 and late.hp == 100, "ribbon sweeps early segment first")
	var ash := _enemy(early.body.position.x, early.body.position.y)
	_run_for(.53, dt)
	_expect(center.hp == 74 and late.hp == 74 and ash.hp == 100 and hits.size() == 3,
		"ribbon sweeps to end, avoids old ash and duplicate damage")
	_expect(cast_count == 1 and effects.has(String(IDS[0])), "ribbon emits its effect once committed")
	enemies.assign([center])
	manager.runtime_for(IDS[0]).cooldown_left = 0.0
	_step(0)
	var next_path: PackedVector2Array = manager.active[0].points
	_expect(path[4].y * next_path[4].y < 0.0, "next cast curls to the opposite side of the same target")

func _flail(dt: float) -> void:
	_start(IDS[3])
	var hole := _enemy(25)
	var front := _enemy(1.45 * DATA.UNIT)
	var rear := _enemy(-1.45 * DATA.UNIT)
	_step(0)
	var state: Dictionary = manager.active[0]
	var start: Vector2 = state.pos
	player = Vector2(-120,-120)
	_run_for(.49,dt)
	_expect(front.hp == 68 and rear.hp == 100, "flail sweeps the facing half first")
	_run_for(.34,dt)
	var late := _enemy(start.x, start.y)
	_run_for(.14,dt)
	_expect(rear.hp == 68 and hole.hp == 100 and hits.size() == 2,
		"flail uses the original pivot and strikes both sides of the full circle once")
	_expect(not state.finished and start.distance_to(state.pos) < 0.05 and late.hp == 100,
		"the full-radius head fades in place without applying damage")
	_run_for(.11,dt)
	_expect(state.finished, "flail is removed after its fade")

func _die(dt: float) -> void:
	for wall: float in [INF, 100.0]:
		_start(IDS[7])
		wall_x = wall
		var one := _enemy(32)
		var border := _enemy(64)
		var two := _enemy(96)
		var three := _enemy(160)
		_step(0)
		_run_for(.91, dt)
		_expect(one.hp == 88 and border.hp == 88, "first die face hits shared edge once")
		var remaining := 88 if wall == INF else 100
		_expect(two.hp == remaining and three.hp == remaining, "die stops before incomplete step")
		var roll: Dictionary = manager.active[0]
		var first_stop := 0.12 + int(roll.steps) * 0.20
		_expect(is_equal_approx(roll.duration - first_stop, 0.70), "sand settles for 0.70s after the last step")
		var late := _enemy(roll.pos.x)
		_run_for(0.55, dt)
		_expect(late.hp == 100 and manager.active.is_empty(), "settled sand fades without another hit")
	_start(IDS[7])
	wall_x = 45.0
	_enemy(24)
	_step(.2)
	_expect(cast_count == 0, "die blocked before its first full step stays ready")

func _distillate(dt: float) -> void:
	_start(IDS[9])
	var center := _enemy(192)
	_step(0)
	var shadow := _enemy(45)
	var tip := _enemy(242)
	_run_for(.39,dt)
	_expect(hits.is_empty(), "distillate's travelling simmer does not hit")
	_run_for(.61,dt)
	_expect(center.hp == 66 and tip.hp == 66 and shadow.hp == 100 and hits.size() == 2,
		"distillate damages only targets inside the passing eruption")

func _distillate_side_walls(dt: float) -> void:
	_start(IDS[9])
	var center := _enemy(128)
	var a := 128.0 - 0.9 * 64.0
	var b := 128.0 + 0.9 * 64.0
	var probe := a + 96.0
	var side := Vector2.RIGHT.orthogonal()
	# The upper short wall crosses the long diagonal only. The lower one blocks a lateral vent.
	var walls := PackedVector2Array([Vector2(a + 48.0,12), Vector2(probe,-12),
		Vector2(128,0) + side * 4.0, Vector2(b,12)])
	var clip := func(from: Vector2, to: Vector2) -> Vector2:
		var end := to
		for wall: Vector2 in walls:
			var hit: Variant = Geometry2D.segment_intersects_segment(from, end,
				wall + Vector2.LEFT * 3.0, wall + Vector2.RIGHT * 3.0)
			if hit is Vector2:
				end = Vector2(hit).move_toward(from, 0.5)
		return end
	var context := {"clip_segment":clip}
	manager.cast_equipped(0.0, player, enemies, _damage, context)
	var state: Dictionary = manager.active[0]
	var vent: Vector2 = state.vents[2]
	_expect(is_equal_approx((vent - Vector2(128,0)).dot(side), 3.5),
		"distillate's alternating vent stays on the near side of a short wall")
	var open := _enemy(probe,24)
	var covered := _enemy(probe,-24)
	var start_edge := _enemy(a,24)
	var end_edge := _enemy(b,-24)
	var end_covered := _enemy(b,24)
	var count := ceili(0.8 / dt)
	for i in count:
		manager.cast_equipped(minf(dt, 0.8 - i * dt), player, enemies, _damage, context)
	_expect(center.hp == 66 and open.hp == 66 and covered.hp == 100 and start_edge.hp == 66
		and end_edge.hp == 66 and end_covered.hp == 100 and hits.size() == 4,
		"distillate side walls and sweep endpoints agree at step %.2f" % dt)

func _moths() -> void:
	for lethal in [false,true]:
		_start(IDS[1])
		var target := _enemy(100)
		target.hp = 5 if lethal else 100
		var nearby := _enemy(110)
		_step(0)
		_step(.39)
		_expect(hits.is_empty(), "moths wait until contact")
		_step(.03)
		_expect(hits.size() == 1, "first moth lands at .40")
		target.body.position += Vector2(26,12)
		_step(.56)
		_expect(hits.size() == (1 if lethal else 3) and nearby.hp == 100 and target.hp == (0 if lethal else 70),
			"moths pursue one living target and cancel after death")

func _stamp() -> void:
	_start(IDS[2])
	var escape := _enemy(180)
	_step(0)
	escape.body.position.y += 110
	var corner := _enemy(180 + 55,55)
	var outside := _enemy(180 + 58,0)
	_step(.419)
	_expect(hits.is_empty(),"stamp telegraph does not damage")
	_step(.002)
	_expect(corner.hp == 62 and outside.hp == 100 and escape.hp == 100, "stamp checks fixed square at .42")
	var late := _enemy(180)
	_step(.6)
	_expect(late.hp == 100 and hits.size() == 1, "stamp residue cannot burn")
	_start(IDS[2])
	var old := _enemy(90)
	_step(.3)
	var cd := manager.runtimes[0].cooldown_left
	manager.clear_active()
	_step(.5)
	_expect(old.hp == 100 and manager.runtimes[0].cooldown_left < cd and not manager.runtimes[0].ready(),
		"scene cleanup cancels committed stamp but keeps cooldown")

func _prism() -> void:
	_start(IDS[4])
	var overlap := _enemy(40)
	var straight := _enemy(200)
	var gap := _enemy(205,24)
	var rear := _enemy(284)
	wall_x = 260
	_step(.17)
	_expect(hits.is_empty(),"prism incident beam does not hit")
	_step(.2)
	_expect(overlap.hp == 76 and straight.hp == 76 and gap.hp == 100 and rear.hp == 100 and hits.size() == 2,
		"prism intersects distinct outgoing beams, respects their gaps and walls")

func _jaws() -> void:
	_start(IDS[5])
	var normal := _enemy(128)
	var elite := _enemy(135,4)
	elite.elite = true
	var boss := _enemy(140,7)
	boss.boss = true
	_step(.35)
	_expect(hits.is_empty(), "jaws do not hurt before they close")
	_step(.02)
	_expect(normal.hp == 80 and is_equal_approx(normal.get("root_left",0.0),.65),
		"jaws hurt and root an ordinary enemy")
	_expect(elite.hp == 80 and boss.hp == 80 and elite.get("root_left",0.0) == 0 and boss.get("root_left",0.0) == 0,
		"jaws do not immobilize elites or bosses")
	var late := _enemy(130)
	_step(.85)
	_expect(late.hp == 100, "closed teeth cannot damage late arrivals")

func _spool() -> void:
	for mode in ["ordinary","first_lost","second_lost","second_wall","second_out_of_range"]:
		_start(IDS[8])
		var isolated := _enemy(-32)
		_step(.2)
		_expect(cast_count == 0, "shuttle needs two valid endpoints")
		var a := _enemy(160)
		a.hp = 1
		var b := _enemy(230)
		manager.ability_id = &"echo"
		manager.add_skill(&"sk_brittle_mark")
		var source := manager.runtime_for(&"sk_brittle_mark")
		source.cooldown_left = 10.0
		manager.echo_mark(source.skill_id, b)
		_step(.16)
		_expect(cast_count == 1, "valid pair is found beyond isolated nearest enemy")
		var shot: Dictionary = manager.active[0]
		_expect(shot.pos.x > 0 and shot.pos.x < a.body.position.x and hits.is_empty(),
			"shuttle flies from the player's feet before the first impact")
		var between := _enemy(195)
		if mode == "first_lost":
			enemies.erase(a)
		_step(.10)
		_expect(a.hp == (1 if mode == "first_lost" else 0) and b.hp == 100,
			"shuttle lands the first strike independently before rebounding")
		if mode == "second_lost":
			enemies.erase(b)
		elif mode == "second_wall":
			wall_x = 200
		elif mode == "second_out_of_range":
			b.body.position.x = 520
		else:
			b.body.position.y += 7
		_step(.23)
		var landed: bool = mode == "ordinary"
		_expect(isolated.hp == 100 and between.hp == 100 and b.hp == (81 if landed else 100),
			"only the surviving, reachable second endpoint takes the rebound")
		var expected_source: StringName = IDS[8] if landed else source.skill_id
		_expect(manager.echo.get("source", &"") == expected_source and manager.echo.get("target") == b,
			"only a successful rebound replaces the earlier mark with the shuttle's own mark")
		_expect(is_equal_approx(source.cooldown_left,8.51 if landed else 9.51),
			"echo refunds its source once after valid shuttle impact")
	_start(IDS[8])
	var first := _enemy(80)
	var second := _enemy(140)
	_step(.65)
	_expect(hits == [int(first.body.get_instance_id()), int(second.body.get_instance_id())]
		and first.hp == 81 and second.hp == 81, "coarse step resolves both shuttle flights in order")

func _scales() -> void:
	for mode in ["ordinary","lethal","immune","fill_before_impact","clear_before_impact","wall_before_impact","lost_target"]:
		_start(IDS[10])
		player_hp = 100
		var foe := _enemy(98)
		_step(.10)
		_expect(cast_count == 0,"scales need missing health")
		player_hp = 85
		foe.hp = 1 if mode == "lethal" else 100
		foe.immune = mode == "immune"
		_step(.27)
		_expect(foe.hp == (1 if mode == "lethal" else 100) and manager.active[0].pos == player,
			"scales weighs above the caster before releasing its dose")
		_step(.12)
		var shot: Dictionary = manager.active[0]
		_expect(shot.pos.x > player.x and shot.pos.x < foe.body.position.x and player_hp == 85 and hits.is_empty(),
			"scales dose is in flight before either side's HP changes")
		if mode == "wall_before_impact":
			wall_x = 70
		if mode == "fill_before_impact":
			_heal(99)
		if mode == "clear_before_impact":
			manager.clear_active()
		if mode == "lost_target":
			enemies.erase(foe)
		else:
			foe.body.position.y += 9
		_step(.20)
		var accepted: bool = mode not in ["immune","wall_before_impact","clear_before_impact","lost_target"]
		_expect(foe.hp == (0 if mode == "lethal" else (82 if accepted else 100)),
			"scales %s consumes actual enemy HP on impact" % mode)
		var expected := 91 if accepted else 85
		if mode == "fill_before_impact":
			expected = 100
		_expect(player_hp == expected, "scales %s gives expected actual recovery on impact" % mode)
		_step(.28)
		_expect(player_hp == expected, "scales impact cannot heal twice")

func _armor() -> void:
	_start(IDS[6])
	_enemy(80)
	_step(0)
	_expect(manager.mica_layers() == 3 and cast_count == 1,"armor grants three layers on commit")
	for direction in [Vector2.LEFT, Vector2.UP, Vector2.RIGHT, Vector2.DOWN]:
		facing = direction
		player += facing * 7
		_step(0.02)
		_expect(manager.active[0].facing == facing and manager.active[0].pos == player,
			"mica follows the player's current heading and feet")
	_step(12.5)
	_expect(cast_count == 1 and manager.runtimes[0].ready(),"armor retains remaining layers after cooldown")
	for amount: float in [4,15,8]:
		_expect(manager.absorb_mica(amount, player) == minf(6,amount), "mica absorbs one full or partial hit")
	_expect(manager.mica_layers() == 0,"third hit consumes final layer")
	_step(.1)
	_expect(manager.mica_layers() == 3 and cast_count == 2,"empty armor can refill after cooldown")
	manager.clear_active()
	_expect(manager.mica_layers() == 0,"scene cleanup removes mica layers")

func _stage_combat() -> void:
	var stage = load(STAGE).instantiate()
	if not stage.has_method("test_skills"):
		_expect(false, "practice scene loads with its combat script")
		stage.free()
		return
	stage.start_in_legacy_demo = true
	root.add_child(stage)
	stage.set_physics_process(false)
	stage.crit_chance = 0.0
	stage.player.set_physics_process(false)
	stage.set_test_dummy_count(1)
	var manager_in_scene: SkillManager = stage.test_skills()
	var pool: Array = stage.alchemy_system.upgrades._build_pool()
	var cards := {}
	for card: Dictionary in pool:
		cards[StringName(card.skill_id)] = card
	var attribute_counts := {}
	for row: Dictionary in DATA.ROWS + DATA.CHAINS:
		attribute_counts[row.attribute] = int(attribute_counts.get(row.attribute, 0)) + 1
	_expect(pool.size() == 38 and DATA.CHAINS.size() == 20
		and attribute_counts == {"星火":15, "潮汐":15, "晶核":14, "以太":14},
		"starting reward pool and fixed recipes match the four attribute totals")
	for id in IDS:
		var button: Button = stage._panel._skill_toggles.get(id)
		_expect(button != null and cards.has(id) and String(cards[id].desc) != "",
			"%s appears in the stage selector and reward pool" % id)
		if button:
			button.pressed.emit()
			_expect(manager_in_scene.has_skill(id) and manager_in_scene.runtime_for(id).level == 1,
				"%s selector equips a level-one skill" % id)
			button.pressed.emit()
	stage.enemies[0].body.position = stage.player.position + Vector2(80,0)
	stage.toggle_test_skill(IDS[6])
	var enemy: Dictionary = stage.enemies[0]
	var at: Vector2 = stage.player.position
	var base_hp: float = stage.MAX_HP
	stage.hp = base_hp
	manager_in_scene.cast_equipped(0, at, stage.enemies, stage.damage_brew_enemy, stage.skill_action_context())
	stage.player.dodge = .1
	_expect(not stage.hurt(20, Vector2.ZERO, enemy.body) and manager_in_scene.mica_layers() == 3,
		"real dodge prevents peeling armor")
	stage.player.dodge = 0
	_expect(stage.hurt(4,Vector2.ZERO,enemy.body) and stage.hp == base_hp and manager_in_scene.mica_layers() == 2,
		"field full absorption preserves hp")
	_expect(not stage.hurt(4,Vector2.ZERO,enemy.body) and manager_in_scene.mica_layers() == 2,
		"real hit interval prevents double peeling")
	stage.clear_test_skills()
	stage.equip_test_combo(&"combo_thunder_coat")
	stage.toggle_test_skill(IDS[6])
	# Keep parent casts on cooldown so the dummy only receives the coat's counterattack.
	manager_in_scene.runtime_for(&"sk_thunder_salt").cooldown_left = 4
	manager_in_scene.runtime_for(&"sk_brittle_mark").cooldown_left = 4
	manager_in_scene.cast_equipped(0,at,stage.enemies,stage.damage_brew_enemy,stage.skill_action_context())
	stage.hurt_cooldown = 0
	var before: float = enemy.hp
	stage.hurt(20,Vector2.ZERO,enemy.body)
	_expect(is_equal_approx(stage.hp,base_hp-7.2) and manager_in_scene.mica_layers() == 2,
		"real hurt applies coat 34% then one mica layer")
	_expect(is_equal_approx(before - float(enemy.hp),24),"coat counter strikes once")
	stage.clear_test_skills()
	stage.toggle_test_skill(IDS[10])
	stage.hp = base_hp - 10
	manager_in_scene.cast_equipped(.34,at,stage.enemies,stage.damage_brew_enemy,stage.skill_action_context())
	_expect(is_equal_approx(enemy.hp,before - 24) and stage.hp == base_hp - 10,
		"training field waits for the airborne dose to hit")
	manager_in_scene.cast_equipped(.30,at,stage.enemies,stage.damage_brew_enemy,stage.skill_action_context())
	# Aether can additionally heal half of the 18 damage, capped by the 10 HP deficit.
	_expect(is_equal_approx(enemy.hp,before - 24 - 18) and (stage.hp == base_hp - 4 or stage.hp == base_hp),
		"training field applies both actual scales damage and healing on impact")
	stage.free()

func _production_combat() -> void:
	var field = load("res://scenes/battle.tscn").instantiate()
	if not field.has_method("advance_combat_skills"):
		_expect(false, "production battle loads with its combat script")
		field.free()
		return
	field.field_seed = 22147
	root.add_child(field)
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	if not field.startup_complete or field.enemies.is_empty():
		_expect(false, "production field supplies a living enemy")
		field.free()
		return
	var skills: SkillManager = field.alchemy_system.skills
	var target: Dictionary = field.enemies[0]
	target.body.position = field.player.position + Vector2(30,0)
	target.hp = 1.0
	field.hp = 50.0
	# The default production battle now equips a skill immediately. Isolate the
	# two skills under test so the opening soul needle cannot take this kill.
	skills.set_quality_skills([IDS[10],IDS[6]])
	_expect(skills.quality_mode and skills.runtimes.size() == 2,"default production battle uses the two selected quality skills")
	field.advance_combat_skills(.31,false)
	_expect(field.enemies.has(target) and target.hp == 1.0 and field.hp == 50.0,
		"production scales projectile launches before damaging its target")
	field.advance_combat_skills(.29,false)
	# The 8-point primary heal and the optional 50% Aether heal are independent.
	# Only one point of the enemy's remaining life can feed the family trait.
	var healed_hp: float = field.hp
	_expect(not field.enemies.has(target) and field.kills == 1 and (is_equal_approx(healed_hp,58.0) or is_equal_approx(healed_hp,58.5)),
		"quality scales restores 8 on impact, with at most half a point from the family trait")
	_expect(skills.mica_layers() == 3 and field.hurt(9) and is_equal_approx(field.hp,healed_hp-3.0) and skills.mica_layers() == 2,
		"production hurt uses mica's actual absorbed amount")
	field.free()
