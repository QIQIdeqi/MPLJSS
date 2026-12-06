extends SceneTree
## Normal Wilds pulse geometry must be replay-identical after optimization.
const WILDS := "res://scenes/levels/greyford_wilds.tscn"
const KEYS := [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-2, 1), Vector2i(4, 2), Vector2i(-4, -2)]
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(valid: bool, detail: String) -> void:
	checks += 1
	if not valid:
		failures += 1
		push_error("WILDS_PULSE_ROUTE: " + detail)


func run() -> void:
	var field = (load(WILDS) as PackedScene).instantiate()
	field.field_seed = 26
	field.stage_active = false
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	var spawns = field.encounter
	var r := RandomNumberGenerator.new()
	r.seed = 0x461903
	var clear_legs := 0
	var blocked_legs := 0
	var bent_lanes := 0
	var packs := 0
	for key: Vector2i in KEYS:
		var chunk: Dictionary = field._load_chunk(key)
		var rect: Rect2 = chunk.bounds
		for i in 130:
			var a := rect.position + Vector2(r.randf(), r.randf()) * rect.size
			var b := a + Vector2.from_angle(r.randf() * TAU) * r.randf_range(8.0, 425.0)
			var floor_mask: Dictionary = spawns._pulse_floor(a)
			var old_direct: bool = field._clip_line(a, b, 10.0).is_equal_approx(b)
			check(spawns._pulse_leg_clear(a, b, floor_mask) == old_direct, "same eight-pixel sampled segment, including seams")
			var old_bend := legacy_reachable(field, a, b)
			check(spawns._reachable_pulse(a, b, floor_mask) == old_bend, "same short bend around terrain")
			if old_direct:
				clear_legs += 1
			else:
				blocked_legs += 1
				bent_lanes += int(old_bend)
		var center: Vector2 = chunk.start
		var approaches: Array[Vector2] = [center]
		for spot: Dictionary in chunk.get("combat_sites", []):
			if spot.has("position"):
				approaches.append(spot.position)
		for hero: Vector2 in approaches:
			for count in [6, 12, 18]:
				var a := RandomNumberGenerator.new()
				var b := RandomNumberGenerator.new()
				a.seed = hash([hero, count])
				b.seed = a.seed
				var expected := legacy_positions(spawns, field, rect, hero, count, a)
				var actual: Array[Vector2] = spawns._pulse_positions(rect, hero, count, b)
				check(expected == actual and a.state == b.state, "same pulse sites, count, and RNG stream")
				packs += 1
	check(clear_legs > 100 and blocked_legs > 100 and bent_lanes >= 5 and packs >= 15,
		"covers open, blocked, bent, and seeded spawn requests")
	field.queue_free()
	await process_frame
	print("WILDS PULSE ROUTES %d/%d | clear=%d blocked=%d bent=%d packs=%d" % [checks - failures, checks, clear_legs, blocked_legs, bent_lanes, packs])
	quit(int(failures != 0))


func legacy_reachable(field, a: Vector2, b: Vector2) -> bool:
	if field._clip_line(a, b, 10.0).is_equal_approx(b):
		return true
	var normal := a.direction_to(b).orthogonal()
	for side: float in [-1.0, 1.0]:
		var bend := a.lerp(b, 0.47) + normal * side * 124.0
		if field._clip_line(a, bend, 10.0).is_equal_approx(bend) and field._clip_line(bend, b, 10.0).is_equal_approx(b):
			return true
	return false


func legacy_positions(spawns, field, rect: Rect2, hero: Vector2, count: int, roller: RandomNumberGenerator) -> Array[Vector2]:
	var positions: Array[Vector2] = []
	var heading := roller.randf() * TAU
	var inset := rect.grow(-26.0)
	for chance in count * 15 + 20:
		var bearing := heading + roller.randf_range(-0.72, 0.72) + (chance % 2) * 1.85 if chance < count * 6 else roller.randf() * TAU
		var p := hero + Vector2.from_angle(bearing) * roller.randf_range(224.0, 414.0)
		# Nobody has been spawned in this fixture. Keeping the production
		# candidate filter here isolates reachability and RNG as the variables.
		if not inset.has_point(p) or not spawns._valid_position(p, hero, positions) or not legacy_reachable(field, hero, p):
			continue
		positions.append(p)
		if positions.size() >= count:
			break
	return positions
