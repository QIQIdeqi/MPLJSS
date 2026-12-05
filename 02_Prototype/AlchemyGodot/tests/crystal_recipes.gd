extends SceneTree

const COMBAT := preload("res://scripts/skills/crystal_recipe_combat.gd")
const FX := preload("res://scripts/crystal_recipe_fx.gd")
const PAINTER := preload("res://scripts/eleven_skill_painter.gd")
const MIRROR := COMBAT.MIRROR
const ROLLERS := COMBAT.ROLLERS

class Rules extends RefCounted:
	var enabled: StringName
	var committed := false
	var payload: Dictionary = {}
	var wall_x := INF
	var passage_half := INF

	func rune(_id: StringName, _modifier: StringName) -> bool:
		return false

	func direct_hit(_id: StringName, _entry: Dictionary) -> void:
		pass

	func mark_nearest(_id: StringName, _center: Vector2, _contacts: Array) -> bool:
		return false

	func ready(id: StringName) -> bool:
		return enabled == id and not committed

	func commit(id: StringName) -> float:
		if not ready(id):
			return 0.0
		committed = true
		return 1.0

	func emit(id: StringName, info: Dictionary) -> void:
		payload = info.duplicate()
		payload.skill_id = id

	func clip(_context: Dictionary, start: Vector2, end: Vector2) -> Vector2:
		if start.x < wall_x and end.x >= wall_x:
			return start.lerp(end, (wall_x - 0.5 - start.x) / (end.x - start.x))
		return end

	func clip_width(start: Vector2, end: Vector2, width: float) -> Vector2:
		var result := clip({}, start, end)
		if width * 0.5 > passage_half and start.x <= 100.0 and result.x > 100.0:
			result = start.lerp(result, (100.0 - start.x) / (result.x - start.x))
		return result

	func clear_path(context: Dictionary, start: Vector2, end: Vector2) -> bool:
		return clip(context, start, end).is_equal_approx(end)

var rules := Rules.new()
var combat := COMBAT.new()
var enemies: Array[Dictionary] = []
var bodies: Array[Node2D] = []
var player := Vector2.ZERO
var failures := 0
var checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	combat.setup(rules)
	_cage_footprint()
	_cage_cover()
	_core_growth(1.0 / 60.0)
	_core_growth(1.30)
	_core_wall()
	_core_side_clip()
	_cancel()
	_reset(MIRROR)
	print("CRYSTAL_RECIPE_LEVEL_ONE checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _reset(id: StringName) -> void:
	combat.clear()
	enemies.clear()
	for body in bodies:
		body.free()
	bodies.clear()
	rules.enabled = id
	rules.committed = false
	rules.payload = {}
	rules.wall_x = INF
	rules.passage_half = INF
	player = Vector2.ZERO


func _enemy(at: Vector2, rank := 0, hp := 100.0) -> Dictionary:
	var body := Node2D.new()
	body.position = at
	bodies.append(body)
	var entry := {"body":body, "hp":hp, "elite":rank == 1, "boss":rank == 2}
	enemies.append(entry)
	return entry


func _hit(_id: StringName, entry: Dictionary, amount: float) -> bool:
	entry.hp = maxf(0.0, entry.hp - amount)
	if entry.hp <= 0.0:
		enemies.erase(entry)
	return true


func _tick(delta: float) -> void:
	combat.tick(delta, player, enemies, {"combo_damage":_hit, "clip_skill_width":rules.clip_width})


func _expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", message)


func _render(label: String, check_surface := false) -> void:
	var p := PAINTER.new()
	p.canvas = Node2D.new()
	p.setup(rules.payload)
	p.time = p.state.age
	FX.draw(p)
	_expect(p.cursor >= 1, label + " shows PixelFX sprites")
	if check_surface:
		_expect(p.surfaces_used >= 1, label + " crops internal light to its solid triangle")
	p.canvas.free()


func _cage_footprint() -> void:
	_reset(MIRROR)
	var boss := _enemy(Vector2(200, 0), 2)
	var elite := _enemy(Vector2(196, 20), 1)
	var regular := _enemy(Vector2(188, -3))
	var escape := _enemy(Vector2(190, -10))
	var outsider := _enemy(Vector2(162, 0))
	var entrant := _enemy(Vector2(190, 74))
	_tick(0.0)
	var s: Dictionary = rules.payload.state
	_expect(s.center == boss.body.position and not combat.holds(elite), "prison folds around the strongest enemy without immediate control")
	player = Vector2(-920, 750)
	_tick(0.21)
	_render("folded crystal prison", true)
	_expect(combat.holds(regular) and combat.holds(elite) and not combat.holds(boss), "ordinary and elite enemies are held, boss can move")
	_expect(not combat.holds(outsider), "a foot inside the circumcircle but outside the triangle stays mobile")
	escape.body.position += Vector2(0, 85)
	entrant.body.position = Vector2(195, -8)
	_expect(not combat.holds(escape) and combat.holds(entrant), "the fixed footprint supports escape and late entry")
	_tick(0.589)
	_expect(regular.hp == 100.0, "charge causes no early damage")
	_tick(0.002)
	_render("crystal collapse")
	_expect(boss.hp == 64.0 and elite.hp == 64.0 and regular.hp == 64.0 and entrant.hp == 64.0,
			"the single collapse strikes every remaining foot in the triangle")
	_expect(escape.hp == 100.0 and outsider.hp == 100.0 and not combat.holds(elite), "escape is safe and collapse releases control")
	_tick(0.4)
	_expect(s.finished and boss.hp == 64.0, "collapse does not repeat its receipt")


func _cage_cover() -> void:
	_reset(MIRROR)
	rules.wall_x = 205.0
	var behind := _enemy(Vector2(215, 0), 2)
	_tick(0.1)
	_expect(not rules.committed, "hidden boss does not consume the recipe")
	var visible := _enemy(Vector2(180, 0), 1)
	_tick(0.0)
	_tick(0.3)
	_expect(not combat.holds(behind) and combat.holds(visible) and rules.payload.state.center == visible.body.position,
			"cage falls at the strongest visible foot")
	for edge: Vector2 in rules.payload.state.outline:
		if edge.x >= 205.0:
			_expect(false, "ground footprint never goes through cover")
			break
	_tick(0.6)
	_expect(behind.hp == 100.0 and visible.hp == 64.0, "wall blocks the real collapse")


func _core_growth(step: float) -> void:
	_reset(ROLLERS)
	var food := _enemy(Vector2(52, 0), 0, 10.0)
	_tick(0.0)
	var s: Dictionary = rules.payload.state
	# A missed enemy behind the first meal never takes a retroactive widened hit.
	var missed := _enemy(Vector2(12, 22))
	var wide := _enemy(Vector2(112, 23))
	var wider := _enemy(Vector2(178, 32))
	var outside := _enemy(Vector2(210, 36))
	var beyond := _enemy(Vector2(365, 0))
	player = Vector2(530, 400)
	_tick(0.15)
	_render("core forms")
	_expect(food.hp == 10.0 and s.tier == 0, "windup is harmless")
	var duration := 0.0
	while duration < 1.30:
		var dt := minf(step, 1.30 - duration)
		_tick(dt)
		duration += dt
	_expect(food.hp == 0.0 and wide.hp == 76.0 and wider.hp == 76.0, "successive meals widen the rolling contact on small and long steps")
	_expect(missed.hp == 100.0 and outside.hp == 100.0 and beyond.hp == 100.0, "no backwards growth, unlimited width or range")
	_expect(s.tier == 2 and is_equal_approx(s.radius, 0.53 * COMBAT.U) and s.distance == COMBAT.CORE_RANGE,
			"the single rolling body has exactly two growth stages and stops at five units")
	_tick(0.4)
	_expect(s.finished and wide.hp == 76.0 and wider.hp == 76.0, "the same enemy is hit once")


func _core_wall() -> void:
	_reset(ROLLERS)
	rules.wall_x = 151.0
	var first := _enemy(Vector2(72, 0))
	var second := _enemy(Vector2(106, 12))
	var hidden := _enemy(Vector2(162, 0))
	_tick(0.0)
	_tick(0.8)
	var s: Dictionary = rules.payload.state
	_expect(first.hp == 76.0 and second.hp == 76.0 and hidden.hp == 100.0, "solid wall blocks the thick core")
	_expect(s.ended_at >= 0.0 and s.pos.x + s.radius <= 151.001, "visual nose and collision stop at the wall")
	_render("grown rolling core")


func _core_side_clip() -> void:
	_reset(ROLLERS)
	rules.passage_half = 19.0
	var first := _enemy(Vector2(46, 0))
	var rear := _enemy(Vector2(135, 0))
	_tick(0.0)
	_tick(0.9)
	var s: Dictionary = rules.payload.state
	_expect(first.hp == 76.0 and rear.hp == 100.0 and s.tier == 1 and s.pos.x + s.radius <= 100.01,
			"new diameter is checked against narrow side cover on the same tick as growth")


func _cancel() -> void:
	_reset(MIRROR)
	var target := _enemy(Vector2(98, 0))
	_tick(0.0)
	_tick(0.3)
	var s: Dictionary = rules.payload.state
	combat.clear()
	_tick(1.0)
	_expect(s.finished and not combat.holds(target) and target.hp == 100.0, "mid-cast cleanup immediately releases a trapped enemy")
	_reset(ROLLERS)
	target = _enemy(Vector2(98, 0))
	_tick(0.0)
	_tick(0.2)
	s = rules.payload.state
	combat.clear()
	_tick(1.0)
	_expect(s.finished and target.hp == 100.0, "mid-roll cleanup cancels future contacts")
