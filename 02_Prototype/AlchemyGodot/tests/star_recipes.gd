extends SceneTree

const STAR := preload("res://scripts/skills/star_recipe_combat.gd")
const SKILLS := preload("res://data/skills/skill_data.gd")

class Actors extends Node2D:
	var casts: Array[Dictionary] = []
	func play_skill_fx(data: Dictionary) -> void:
		casts.append(data)

var actors := Actors.new()
var manager := SkillManager.new()
var combat := STAR.new()
var entries: Array[Dictionary] = []
var context: Dictionary
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.add_child(actors)
	manager.setup(&"", actors)
	combat.setup(manager.combo_rules)
	_fuse_path()
	_fuse_single_and_walls()
	_star_split()
	_star_empty_and_limits()
	_reset()
	actors.free()
	print("STAR_RECIPES checks=%d failures=%d" % [checks, failures])
	quit(int(failures != 0))


func _equip(id: StringName) -> void:
	_reset()
	for skill: StringName in SKILLS.combo_by_id(id).parents:
		_check(manager.add_skill(skill) and manager.runtime_for(skill).level == 1, "both recipe ingredients are level one")
		manager.runtime_for(skill).cooldown_left = 5.0


func _reset() -> void:
	combat.clear()
	manager.clear()
	entries.clear()
	actors.casts.clear()
	context = {"combo_damage":_damage}
	for child in actors.get_children():
		child.free()


func _target(pos: Vector2) -> Dictionary:
	var body := Node2D.new()
	actors.add_child(body)
	body.position = pos
	var entry := {"body":body, "hp":100.0}
	entries.append(entry)
	return entry


func _step(delta: float) -> void:
	combat.tick(delta, Vector2.ZERO, entries, context)


func _fuse_path() -> void:
	_equip(STAR.FUSE)
	var a := _target(Vector2(64, 0))
	var b := _target(Vector2(128, 64))
	var c := _target(Vector2(192, 64))
	_step(0.01)
	_check(actors.casts.size() == 1 and manager.chain_cooldowns.get(STAR.FUSE) == 10.0, "trail casts and commits without walking or melee pursuers")
	if actors.casts.is_empty():
		return
	var fuse: Dictionary = actors.casts[0].state
	_check(fuse.points == PackedVector2Array([Vector2.ZERO, a.body.position, b.body.position, c.body.position]), "three ordered visual anchors are real cast-time positions")
	var c_old: Vector2 = c.body.position
	c.body.position += Vector2.DOWN * 48
	var cross := _target(Vector2(96, 32))
	_step(0.21)
	_check(a.hp == 100 and cross.hp == 100 and b.hp == 100, "unlit wire causes no immediate damage")
	_step(0.21)
	_check(a.hp == 72 and cross.hp == 100 and b.hp == 100, "head burns first leg independently")
	_step(0.17)
	_check(a.hp == 72 and cross.hp == 72 and b.hp == 100, "newcomer can enter the fixed second segment")
	_step(0.7)
	_check(b.hp == 72 and c.hp == 100 and fuse.pos == c_old, "last anchor can dodge and flame ends on the original ground")
	_step(0.22)
	_check(fuse.finished and cross.hp == 72, "each enemy is hit only once across the polyline")


func _fuse_single_and_walls() -> void:
	_equip(STAR.FUSE)
	var a := _target(Vector2(110, 0))
	var through_wall := _target(Vector2(170, 10))
	context.clip_segment = _wall
	_step(0.01)
	if actors.casts.is_empty():
		_check(false, "single visible target should work")
		return
	_check(actors.casts[0].state.points.size() == 2, "wall excludes the hidden anchor")
	_step(0.8)
	_check(a.hp == 72 and through_wall.hp == 100, "single visible target still gets an actual traveling burn")
	_equip(STAR.FUSE)
	a = _target(Vector2(190, 0))
	_step(0.01)
	context.clip_segment = _wall
	_step(1.0)
	_check(a.hp == 100 and actors.casts[0].state.pos.is_equal_approx(Vector2(140, 0)), "a newly blocked wire stops at the wall")
	combat.clear()
	_check(actors.casts[0].state.finished, "clear immediately releases active fuse visuals")


func _star_split() -> void:
	_equip(STAR.CAST_STAR)
	var front := _target(Vector2(96, 0))
	var center := _target(Vector2(212, 0))
	var left := _target(Vector2(212, -52))
	var right := _target(Vector2(212, 52))
	var outside := _target(Vector2(180, 80))
	_step(0.01)
	if actors.casts.is_empty():
		_check(false, "mother star should form")
		return
	var s: Dictionary = actors.casts[0].state
	_check(manager.chain_cooldowns.get(STAR.CAST_STAR) == 8.5 and s.children.is_empty(), "starts with a single star and its own cooldown")
	_step(0.41)
	_check(front.hp == 100 and s.parent.pos == Vector2.ZERO, "molten charge stays at origin before release")
	_step(0.14)
	_check(s.parent.live and s.parent.pos.x > 60 and front.hp == 100, "single star visibly travels before first contact")
	_step(0.10)
	_check(front.hp == 72 and s.children.size() == 3 and not s.parent.live and center.hp == 100, "first contact splits at the reached point; no instant fan hit")
	_step(0.45)
	_check(front.hp == 72 and center.hp == 80 and left.hp == 80 and right.hp == 80 and outside.hp == 100, "three distinct child stars hit three lanes once each")
	_step(0.20)
	_check(s.finished, "all three child stars end after impact")


func _star_empty_and_limits() -> void:
	_equip(STAR.CAST_STAR)
	var far := _target(Vector2(300, 0))
	_step(0.01)
	_check(actors.casts.is_empty(), "no cast outside acquisition range")
	var bait := _target(Vector2(75, 0))
	_step(0.01)
	if actors.casts.is_empty():
		_check(false, "visible target should start charge")
		return
	var s: Dictionary = actors.casts[0].state
	bait.body.position = Vector2(80, 75)
	far.body.position = Vector2(300, 45)
	_step(2.0)
	_check(s.children.is_empty() and s.parent.pos.is_equal_approx(Vector2(384, 0)) and bait.hp == 100 and far.hp == 100, "aim stays fixed; an empty flight ends at six units without splitting")
	_equip(STAR.CAST_STAR)
	var first := _target(Vector2(90, 0))
	var behind := _target(Vector2(170, 0))
	var overlap := _target(Vector2(98, 0))
	context.clip_segment = _wall
	_step(0.01)
	_step(1.4)
	_check(first.hp == 72 and overlap.hp == 80 and behind.hp == 100, "overlapping children cannot repeat damage and blocked children do not cross walls")
	_equip(STAR.CAST_STAR)
	var original := _target(Vector2(200, 0))
	_step(0.01)
	context.clip_segment = _wall
	_step(1.6)
	_check(original.hp == 100 and actors.casts[0].state.children.is_empty(), "a mother star hitting a wall does not split")
	combat.clear()
	_check(actors.casts[0].state.finished, "clear ends pending star visuals")


func _wall(a: Vector2, b: Vector2) -> Vector2:
	if a.x <= 140.0 and b.x > 140.0:
		return a.lerp(b, (140.0 - a.x) / (b.x - a.x))
	return b


func _damage(_id: StringName, entry: Dictionary, amount: float) -> bool:
	entry.hp -= amount
	return true


func _check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("STAR_RECIPES: " + note)
