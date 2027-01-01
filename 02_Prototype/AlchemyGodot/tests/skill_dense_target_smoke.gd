extends SceneTree
## Check the current distillery targeting rule against a linear-distance
## reference in dense groups. Masked and excluded targets are different cases.
const SKILLS := preload("res://scripts/skills/skill_manager.gd")
const CASTS := preload("res://scripts/skills/distillery_casts.gd")
var checks := 0
var errors := 0

class HitProbe extends "res://scripts/skills/distillery_motion.gd":
	var contacts := []

	func _strike(e: Dictionary, share := 1.0, step := 0) -> bool:
		contacts.append([e.body.position, share])
		s.touched[e.body.get_instance_id()] = step
		return true

func _initialize() -> void:
	run.call_deferred()

func make_entry(at: Vector2, hp := 1.0) -> Dictionary:
	var body := Node2D.new()
	body.position = at
	root.add_child(body)
	return {"body": body, "hp": hp}

func expect(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		printerr("SKILL_DENSE_TARGET_FAIL ", why)

func reference(at: Vector2, reach: float, candidates: Array, excluded: Array) -> Dictionary:
	var best := {}
	var closest := INF
	for candidate in candidates:
		if candidate.hp <= 0 or not is_instance_valid(candidate.body) or candidate.body.is_queued_for_deletion() or candidate.body in excluded:
			continue
		var distance: float = candidate.body.position.distance_to(at)
		if distance <= reach and distance < closest:
			closest = distance
			best = candidate
	return best

func check_cast(manager, at: Vector2, candidates: Array) -> void:
	# Match the full sort even for equal distances and a hidden first choice.
	var expected := candidates.filter(func(e):
		return manager._living(e) and at.distance_squared_to(e.body.position) <= 142.0 * 142.0)
	expected.sort_custom(func(a,b): return at.distance_squared_to(a.body.position) < at.distance_squared_to(b.body.position))
	expected = expected.filter(func(e):
		var p: Vector2 = e.body.position
		return manager._flight_clip(at, p).distance_squared_to(p) <= 1.0)
	var full := CASTS._targets(manager, at, 142.0, candidates)
	expect(full == expected, "group cast retains ordering, range and visibility")
	var single := CASTS._targets(manager, at, 142.0, candidates, true)
	expect(single.size() == mini(1, full.size()) and (full.is_empty() or is_same(single[0], full[0])),
		"single cast and group cast agree on first reachable target")

func check_areas() -> void:
	var probe := HitProbe.new()
	probe.m = SKILLS.new()
	probe.m.quality_context = {"ground_effect_reaches": func(_from, to): return to.x >= 0}
	probe.s = {"generation": probe.m._battle_generation, "power": 1.0, "group": 10,
		"points": [Vector2(-10,0), Vector2(10,0), Vector2(100,0), Vector2(110,0)],
		"active_ends": 2, "touched": {}}
	var freed := make_entry(Vector2.ZERO)
	freed.body.free()
	var queued := make_entry(Vector2.ZERO)
	queued.body.queue_free()
	probe.enemies = [freed, queued, make_entry(Vector2.ZERO, 0), make_entry(Vector2(-1,0)),
		make_entry(Vector2(29,0)), make_entry(Vector2(29.1,0)), make_entry(Vector2(10,19)),
		make_entry(Vector2(125.5,0)), make_entry(Vector2(126,0)), make_entry(Vector2(50,0))]
	probe._disk(Vector2.ZERO,20,1.0,0,28)
	expect(probe.contacts == [[Vector2(29,0),1.0]], "disk keeps exact rim and excludes inner hole")
	probe.contacts.clear()
	probe._sweep(10)
	expect(probe.contacts == [[Vector2(29,0),1.0], [Vector2(10,19),1.0],
		[Vector2(125.5,0),1.0], [Vector2(126,0),1.0]], "sweep preserves endpoints, gaps, ground and order")
	probe.contacts.clear()
	probe.s.touched.clear()
	probe._burn_lines(10,1.0,.25,0)
	probe._burn_lines(10,1.0,.25,0)
	expect(probe.contacts == [[Vector2(29,0),1.0], [Vector2(10,19),1.0], [Vector2(125.5,0),.25]],
		"firewall keeps narrow trace, exact grazes and one hit per pulse")
	probe.contacts.clear()
	probe.m._battle_generation += 1
	probe.t = 1.0
	probe._burn_lines(10,1.0,.25,1)
	probe._sweep(10)
	probe._disk(Vector2.ZERO,200)
	expect(probe.contacts.is_empty(), "retired cast cannot hit")
	for e in probe.enemies:
		if is_instance_valid(e.body): e.body.queue_free()

func run() -> void:
	check_areas()
	var manager := SKILLS.new()
	var left := make_entry(Vector2(-10, 0))
	var right := make_entry(Vector2(10, 0))
	var boundary := make_entry(Vector2(10, 5))
	var dead := make_entry(Vector2(1, 0), 0.0)
	var retired := make_entry(Vector2(-1, 0))
	retired.body.queue_free()
	var pair := [left, right]
	check_cast(manager, Vector2.ZERO, pair)
	var tied: Array = []
	for i in 64:
		tied.append(make_entry(Vector2(10 if i % 2 else -10, i % 3)))
	check_cast(manager, Vector2.ZERO, tied)
	for hit in tied:
		hit.body.queue_free()
	check_cast(manager, Vector2.ZERO, [])
	manager._path_check = func(from: Vector2, to: Vector2) -> Vector2:
		return from if to.x < 0.0 else to
	check_cast(manager, Vector2.ZERO, [dead, retired, left, boundary])
	check_cast(manager, Vector2.ZERO, [left])
	expect(is_same(manager.nearest_enemy(Vector2.ZERO, 10.0, pair), left), "ties keep the first, exact reach boundary counts")
	expect(is_same(manager.nearest_enemy(Vector2.ZERO, 10.0, pair, [left.body]), right), "exclude a previous target")
	expect(is_same(manager.nearest_enemy(Vector2.ZERO, 10.0, [dead, retired, left, right]), left), "dead and queued bodies cannot be selected")
	expect(manager.nearest_enemy(Vector2.ZERO, 9.99, pair).is_empty(), "no false target beyond range")
	expect(is_same(manager.nearest_enemy(Vector2(10, 10), 5.0, [right, boundary]), boundary), "translated exact radius boundary")
	expect(manager.nearest_enemy(Vector2.ZERO, 10.0, pair, [left.body, right.body]).is_empty(), "all targets excluded")

	var rng := RandomNumberGenerator.new()
	rng.seed = 26
	for crowd: int in [24, 48, 72, 96]:
		var population: Array = []
		var visible: Array = []
		for i in crowd:
			var hit := make_entry(Vector2(rng.randf_range(-140, 140), rng.randf_range(-140, 140)),
				0.0 if i % 11 == 0 else 10.0)
			if i % 13 == 0:
				hit.body.queue_free()
			population.append(hit)
			if i % 5 != 0:
				visible.append(hit)
		for i in 60:
			var at := Vector2(rng.randf_range(-65, 65), rng.randf_range(-65, 65))
			var masked := i % 2 == 1
			var candidates := visible if masked else population
			check_cast(manager, at, candidates)
			var excluded: Array = [population[i % crowd].body, population[(i+1) % crowd].body] if i % 3 else []
			var expected := reference(at, 142.0, candidates, excluded)
			var actual := manager.nearest_enemy(at, 142.0, candidates, excluded)
			expect((expected.is_empty() and actual.is_empty()) or is_same(expected, actual),
				"same target for dense crowd %d with caller-provided visibility %s" % [crowd, masked])
		for hit: Dictionary in population:
			hit.body.queue_free()
		await process_frame
	left.body.queue_free()
	right.body.queue_free()
	dead.body.queue_free()
	boundary.body.queue_free()
	await process_frame
	print("SKILL_DENSE_TARGET checks=%d failures=%d" % [checks, errors])
	quit(int(errors > 0))
