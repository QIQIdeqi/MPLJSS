extends SceneTree
## Run the two level-one recipes through the production unlock, cooldown and effect bridges.
const COMBAT := preload("res://scripts/skills/aether_recipe_combat.gd")
const DATA := preload("res://data/skills/skill_data.gd")
const ZIP := COMBAT.FILM
const VALVE := COMBAT.SCALES

class Field extends Node2D:
	var casts: Dictionary = {}
	func play_skill_fx(info: Dictionary) -> void:
		casts[StringName(info.skill_id)] = info.state

var _field := Field.new()
var _manager := SkillManager.new()
var _combat := COMBAT.new()
var _enemies: Array = []
var _wall := INF
var _checks := 0
var _errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(_field)
	_manager.setup(&"", _field)
	_combat.setup(_manager.combo_rules)
	_test_zipper()
	_test_resistance_and_wall()
	_test_valve()
	_test_evade_and_clear()
	_test_empty()
	_combat.clear()
	_manager.clear()
	_field.free()
	print("AETHER_RECIPES checks=%d failures=%d" % [_checks, _errors])
	quit(1 if _errors else 0)


func _reset(id: StringName) -> void:
	_combat.clear()
	_manager.clear()
	_field.casts.clear()
	for child in _field.get_children():
		child.free()
	_enemies = []
	_wall = INF
	for parent_id: String in DATA.combo_by_id(id).parents:
		_manager.add_skill(StringName(parent_id))
		_manager.runtime_for(StringName(parent_id)).cooldown_left = 99.0


func _enemy(x: float, y: float, elite := false, boss := false) -> Dictionary:
	var body := Node2D.new()
	_field.add_child(body)
	body.position = Vector2(x, y)
	var entry := {"body":body, "hp":100.0, "elite":elite, "boss":boss}
	_enemies.append(entry)
	return entry


func _tick(dt: float, at := Vector2.ZERO) -> void:
	_combat.tick(dt, at, _enemies, _context())


func _context() -> Dictionary:
	return {"combo_damage":_damage, "clip_segment":_clip}


func _clip(a: Vector2, b: Vector2) -> Vector2:
	if (a.x < _wall and b.x >= _wall) or (a.x > _wall and b.x <= _wall):
		return a.lerp(b, (_wall - a.x) / (b.x - a.x)).move_toward(a, 0.2)
	return b


func _damage(_id: StringName, target: Dictionary, amount: float) -> bool:
	target.hp = maxf(0.0, float(target.hp) - amount)
	return true


func _incoming(amount: float, at := Vector2.ZERO) -> float:
	return _combat.intercept_damage(amount, at, _enemies, _context())


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_errors += 1
		push_error("Aether recipes: " + label)


func _test_zipper() -> void:
	_reset(ZIP)
	var isolated := _enemy(-30, -55)
	_tick(0.01)
	_check(_manager.combo_rules.ready(ZIP), "no paired target preserves readiness")
	var a := _enemy(65, 70)
	var b := _enemy(183, 70)
	_tick(0.14)
	var s: Dictionary = _field.casts.get(ZIP, {})
	_check(not s.is_empty() and _manager.chain_cooldowns[ZIP] == 10.0, "deploy despite cooling parents")
	if s.is_empty():
		return
	_check(is_same(s.first, a) and is_same(s.second, b), "first target is nearest with a valid partner")
	var intruder := _enemy(124, 71)
	var escaping := _enemy(124, 73)
	var outside := _enemy(124, 96)
	_check(a.body.position == s.a and b.body.position == s.b, "spools latch before pulling")
	_tick(0.23)
	_check(a.body.position.x > 65.0 and b.body.position.x < 183.0 and a.hp == 100.0, "gradual drag before pinch")
	escaping.body.position.y += 70.0
	_tick(0.29)
	_check(a.body.position.is_equal_approx(s.center) and b.body.position.is_equal_approx(s.center), "standard anchors reach seam")
	_check(a.hp == 68.0 and b.hp == 68.0 and intruder.hp == 68.0, "automatic pinch includes new arrivals")
	_check(outside.hp == 100.0 and escaping.hp == 100.0 and isolated.hp == 100.0, "preselected area never damages escaped targets")
	_tick(1.0)
	_check(s.finished and intruder.hp == 68.0, "one damage application per pinch")


func _test_resistance_and_wall() -> void:
	_reset(ZIP)
	var elite := _enemy(70, 0, true)
	var boss := _enemy(190, 0, false, true)
	_tick(0.66)
	_check(is_equal_approx(elite.body.position.x, 91.0) and boss.body.position.x == 190.0, "elite moves 35%, boss stays")
	_check(elite.hp == 100.0 and boss.hp == 100.0, "weight classes outside the mouth are unharmed")
	_reset(ZIP)
	var anchored := _enemy(60, 0)
	var rewinding := _enemy(180, 0)
	anchored.anchored = true
	rewinding.rewinding = true
	_tick(0.66)
	_check(anchored.body.position.x == 60.0 and rewinding.body.position.x == 180.0,
			"anchored targets and an ongoing rewind own their displacement")
	_reset(ZIP)
	var left := _enemy(80, 0)
	var right := _enemy(200, 0)
	_tick(0.16)
	_wall = 123.0
	_tick(0.50)
	_check(left.body.position.x < _wall and left.hp == 100.0 and right.hp == 68.0, "wall clips pulling and final pinch")
	_reset(ZIP)
	left = _enemy(70, 0)
	right = _enemy(180, 0)
	_wall = 110.0
	_tick(0.50)
	_check(_manager.combo_rules.ready(ZIP) and left.hp == 100.0 and right.hp == 100.0, "cannot seed a seam through walls")
	_reset(ZIP)
	_enemy(95, 0)
	_enemy(145, 0)
	_tick(0.30)
	var state: Dictionary = _field.casts[ZIP]
	_combat.clear()
	_tick(1.0)
	_check(state.finished and _enemies[0].hp == 100.0, "room cleanup cancels an unfinished pinch")


func _test_valve() -> void:
	_reset(VALVE)
	_tick(0.5)
	_check(_manager.combo_rules.ready(VALVE) and not _combat.is_guarding(), "no visible enemies means no guard or cooldown")
	var target := _enemy(80, 4)
	var far := _enemy(140, 0)
	_tick(0.34)
	_check(not _combat.is_guarding() and _incoming(15.0) == 15.0, "filling cannot absorb")
	_tick(0.02)
	_check(_combat.is_guarding() and _manager.chain_cooldowns[VALVE] == 11.0, "loaded valve protects while parents cool")
	_check(_incoming(0.0) == 0.0 and _combat.is_guarding(), "a fully avoided hit does not spend pressure")
	_check(_incoming(20.0) == 8.0 and not _combat.is_guarding(), "first hit absorbs exactly 12")
	_check(_incoming(4.0) == 4.0 and target.hp == 100.0, "valve is single use and jet takes time")
	_tick(0.23)
	_check(target.hp == 100.0, "weight falls and jet travels before damage")
	_tick(0.02)
	_check(target.hp == 76.0 and far.hp == 100.0, "nearest visible target takes twice actual absorption once")
	_tick(1.0)
	_check(target.hp == 76.0, "discharge cannot hit twice")
	_reset(VALVE)
	var small := _enemy(70, 0)
	_tick(0.35)
	_check(_incoming(3.5) == 0.0, "under-cap hit fully absorbed")
	_tick(0.25)
	_check(small.hp == 93.0, "counterweight scales to lower actual absorption")


func _test_evade_and_clear() -> void:
	for cause in ["wall", "evade", "dead", "room"]:
		_reset(VALVE)
		var target := _enemy(100, 0)
		_tick(0.35)
		_incoming(8.0)
		match cause:
			"wall": _wall = 42.0
			"evade": target.body.position.y += 48.0
			"dead": _enemies.erase(target)
			"room": _combat.clear()
		_tick(0.3)
		_check(target.hp == 100.0, "jet respects " + cause)


func _test_empty() -> void:
	_reset(VALVE)
	var target := _enemy(110, 0)
	_tick(0.35)
	_enemies.clear()
	_check(_incoming(9.0) == 0.0, "armed valve still blocks when enemies vanish")
	_enemies.append(target)
	_tick(0.58)
	_check(target.hp == 100.0 and not _combat.is_guarding(), "an untargeted exhaust cannot hit arrivals")
	_reset(VALVE)
	target = _enemy(110, 0)
	_tick(0.35)
	_tick(2.49)
	_check(_combat.is_guarding(), "window remains open for 2.5 seconds after filling")
	_tick(0.02)
	_check(not _combat.is_guarding() and _incoming(11.0) == 11.0 and target.hp == 100.0, "spent valve vents without damage")
