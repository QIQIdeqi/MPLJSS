extends SceneTree
## Densest cast target and tie-break order remain identical.
const SKILLS := preload("res://scripts/skills/skill_manager.gd")
var checks := 0
var errors := 0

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

func reference(manager: SKILLS, at: Vector2, reach: float, candidates: Array, radius: float, neighbours: Array) -> Dictionary:
	var best := {}
	var best_score := -INF
	var population := candidates if neighbours.is_empty() else neighbours
	for candidate in candidates:
		if not manager._living(candidate) or candidate.body.position.distance_to(at) > reach:
			continue
		var score := 0.0
		for other in population:
			if manager._living(other) and other.body.position.distance_to(candidate.body.position) <= radius:
				score += 1.0
		score -= candidate.body.position.distance_to(at) / maxf(reach, 1.0) * .15
		if score > best_score:
			best_score = score
			best = candidate
	return best

func run() -> void:
	var manager := SKILLS.new()
	var left := make_entry(Vector2(-10, 0))
	var right := make_entry(Vector2(10, 0))
	var boundary := make_entry(Vector2(10, 5))
	var dead := make_entry(Vector2(10, 1), 0.0)
	var retired := make_entry(Vector2(10, -1))
	retired.body.queue_free()
	var pair := [left, right]
	expect(is_same(manager.densest_enemy(Vector2.ZERO, 10.0, pair, 5.0), left), "ties keep the first, exact reach boundary counts")
	expect(is_same(manager.densest_enemy(Vector2.ZERO, 10.0, pair, 5.0, [boundary]), right), "separate neighbours count exact radius boundary")
	expect(is_same(manager.densest_enemy(Vector2.ZERO, 10.0, pair, 5.0, [dead, retired]), left), "dead and queued neighbours cannot shift a tie")
	expect(manager.densest_enemy(Vector2.ZERO, 9.99, pair).is_empty(), "no false target beyond range")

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
			var neighbours: Array = population if masked else []
			var old := reference(manager, at, 142.0, candidates, 96.0, neighbours)
			var new := manager.densest_enemy(at, 142.0, candidates, 96.0, neighbours)
			expect((old.is_empty() and new.is_empty()) or is_same(old, new),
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
