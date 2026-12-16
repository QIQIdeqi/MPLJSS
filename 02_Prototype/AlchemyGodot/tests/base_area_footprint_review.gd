extends SceneTree

# --headless --fixed-fps 60 --script res://tests/base_area_footprint_review.gd -- --migration-test
const HD_VIEW := preload("res://scripts/hd_battle_view.gd")
const STEP := 1.0 / 60.0
const OFFSET := Vector2(144.0, 0.0)
const PROBE_MARGIN := 2.0

var world
var manager: SkillManager
var battle: Node2D
var origin: Vector2
var enemies: Array[Dictionary] = []
var failed := false

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		push_error("Pass --migration-test to isolate the battle save")
		quit(1)
		return
	var packed: PackedScene = load("res://scenes/battle.tscn")
	battle = packed.instantiate()
	battle.field_seed = 22147
	root.add_child(battle)
	battle.set_physics_process(false)
	if not is_instance_valid(battle.hd_view):
		battle.hd_view = HD_VIEW.new()
		battle.add_child(battle.hd_view)
		battle.hd_view.attach(battle)
	world = battle.hd_view.world_view
	# The legacy footprint probes below use the pre-five-slot radii and
	# ability IDs. Entering battle now installs the five-slot manager. Use
	# a separate instance so setup() actually exercises the legacy path.
	manager = SkillManager.new()
	origin = battle.player.position

	_trial(&"sk_blast_flask", 96.0, "impact", 1)
	_trial(&"sk_brittle_mark", 89.6, "impact", 0)
	_trial(&"sk_corrosive_flask", 102.4, "zone_start", 6)
	_trial(&"sk_mist_flask", 140.8, "zone_start", 0)
	_trial(&"sk_gravity_stone", 140.8 * 0.62, "impact", 1)
	# Soul Needle no longer accepts burst. Check the supported single-target
	# salt cast instead, including the default 1.5x legacy radius.
	_trial(&"sk_thunder_salt", 81.0, "impact", 1, &"burst", &"sk_alchemy_burst")
	_split_crystals()
	_canvas_fallback()
	battle.queue_free()
	await process_frame
	print("BASE_AREA_FOOTPRINT_%s" % ("FAIL" if failed else "PASS"))
	quit(1 if failed else 0)

func _reset(id: StringName, ability: StringName) -> void:
	manager.clear()
	manager.setup(ability, battle)
	for fx in world.attack_effects.get_children():
		fx.free()
	for entry in enemies:
		entry.body.free()
	enemies.clear()
	_check(manager.add_skill(id), "Cannot equip " + id)
	_probe(origin + OFFSET)

func _probe(point: Vector2) -> void:
	var body := Node2D.new()
	battle.add_child(body)
	body.position = point
	enemies.append({"body": body, "hp": 1000.0, "count": 0})

func _record(entry: Dictionary, damage: float, _slow: float, _factor: float, _tint: Color) -> float:
	entry.count += 1
	var dealt := minf(entry.hp, damage)
	entry.hp -= dealt
	return dealt

func _trial(id: StringName, radius: float, event: String, hits: int,
		ability := &"initial", effect_id := &"") -> void:
	_reset(id, ability)
	var center := origin + OFFSET
	# Launch at the real target before introducing the inside/outside probes.
	manager.cast_equipped(0.0, origin, enemies, _record)
	_probe(center + Vector2.DOWN * (radius - PROBE_MARGIN))
	_probe(center + Vector2.DOWN * (radius + PROBE_MARGIN))
	var pull_radius := 140.8
	if id == &"sk_gravity_stone":
		_probe(center + Vector2.UP * (pull_radius - PROBE_MARGIN))
		_probe(center + Vector2.UP * (pull_radius + PROBE_MARGIN))
	manager.runtime_for(id).cooldown_left = 999.0
	for tick in 330:
		manager.cast_equipped(STEP, origin, enemies, _record)
	_check(enemies[1].count == hits and enemies[2].count == 0, "%s/%s boundary damage counts" % [id, ability])
	if id == &"sk_mist_flask":
		_check(enemies[0].count == 0 and is_equal_approx(enemies[0].get("slow_factor", 1.0), 0.4)
			and is_equal_approx(enemies[1].get("slow_factor", 1.0), 0.4) and not enemies[2].has("slow_factor"),
			"Mist slows all targets inside the visible edge and never damages them")
	var source: StringName = id if effect_id.is_empty() else effect_id
	var roots := _effects(source, event)
	_check(roots.size() == 1, "Expected one %s/%s footprint event" % [source, event])
	if roots.size() == 1:
		_check_disc(roots[0], center, radius, "PixelFXRangePool" if id == &"sk_corrosive_flask" else "GroundFootprint")
	if id == &"sk_brittle_mark":
		var targets: Array = []
		for mark in _effects(id, "mark_start"):
			targets.append(mark.state.target.body)
		_check(targets.size() == 2 and targets.has(enemies[0].body) and targets.has(enemies[1].body), "Brittle must mark the two in-range targets only")
	if id == &"sk_gravity_stone":
		var pull := _effects(id, "zone_start")
		_check(pull.size() == 1, "Missing sustained gravity field")
		if pull.size() == 1:
			_check_disc(pull[0], center, pull_radius)
		_check(center.distance_to(enemies[3].body.position) < pull_radius - PROBE_MARGIN - 1.0 and
				enemies[4].body.position.is_equal_approx(center + Vector2.UP * (pull_radius + PROBE_MARGIN)),
				"Gravity outer boundary must separate a moving and a stationary target")
func _split_crystals() -> void:
	_reset(&"sk_crystal_growth", &"split")
	_probe(origin + Vector2(60, 150))
	manager.cast_equipped(0.0, origin, enemies, _record)
	# The first segment of each lane lands in the cast tick. Save the remaining
	# eight scheduled collision centres before the renderer receives their impacts.
	var scheduled := {-1: [], 1: []}
	for state in manager.active:
		if state.kind == "delayed_hit":
			scheduled[int(state.split_side)].append(state.pos)
	for tick in 30:
		manager._update_active(STEP, origin, enemies, _record)
	var impacts := _effects(&"sk_crystal_growth", "impact")
	_check(impacts.size() == 5, "Split lanes must share the five crystal segments")
	var by_side := {-1: [], 1: []}
	for fx in impacts:
		var side := int(fx.get_meta("split_side", 0))
		_check(by_side.has(side), "Missing crystal split side")
		if by_side.has(side):
			var collision_center: Vector2 = fx.state.pos
			_check_disc(fx, collision_center, 33.6)
			by_side[side].append(collision_center)
	for side: int in [-1, 1]:
		var lane: Array = by_side[side]
		_check(lane.size() == (3 if side < 0 else 2) and scheduled[side].size() == lane.size() - 1, "Incomplete crystal lane %d" % side)
		for point in scheduled[side]:
			_check(lane.has(point), "Missing impact at scheduled crystal collision centre " + str(point))
		for i in range(1, lane.size()):
			_check(is_equal_approx(lane[i].distance_to(lane[i - 1]), 46.0), "Crystal segments must be spaced 46 pixels apart")
	if not by_side[-1].is_empty() and not by_side[1].is_empty():
		_check(by_side[-1][0] != by_side[1][0], "The two crystal lanes must have distinct first segments")

func _effects(id: StringName, event: String) -> Array:
	return world.attack_effects.get_children().filter(func(fx: Node) -> bool:
		return fx.get_meta("skill_id", "") == id and fx.get_meta("event", "") == event)

func _canvas_fallback() -> void:
	var hd = battle.hd_view
	battle.hd_view = null
	var center := origin + OFFSET
	var state := {"kind": "zone", "pos": center, "radius": 102.4, "finished": false}
	battle.play_skill_fx({"skill_id": "sk_corrosive_flask", "event": "zone_start", "target": center,
		"state": state, "radius": state.radius, "color": Color.GREEN_YELLOW})
	var pool = battle.effects.get_node_or_null("GroundFootprint2D")
	_check(pool != null and pool.position.is_equal_approx(center) and is_equal_approx(pool.radius, 102.4)
			and pool.acid_material != null, "2D default acid zone must use the projected PixelFX atlas")
	var landing := center + Vector2(32, 64)
	var previous: int = battle.effects.get_child_count()
	battle.play_skill_fx({"skill_id": "sk_gravity_stone", "event": "impact", "target": landing,
		"radius": 140.8, "impact_radius": 140.8 * 0.62, "state": {"kind":"projectile"}})
	var found := false
	for i in range(previous, battle.effects.get_child_count()):
		var child = battle.effects.get_child(i)
		if str(child.name).begins_with("GroundFootprint2D"):
			found = child.position.is_equal_approx(landing) and is_equal_approx(child.radius, 140.8 * 0.62)
	_check(found, "2D gravity impact must use the smaller damage radius")
	battle.hd_view = hd

func _check_disc(fx: Node3D, point: Vector2, radius: float, child := "GroundFootprint") -> void:
	var disc := fx.get_node_or_null(child) as MeshInstance3D
	_check(disc != null and disc.mesh is QuadMesh, "Missing footprint: " + child)
	if disc == null or not disc.mesh is QuadMesh:
		return
	var quad := disc.mesh as QuadMesh
	var diameter: float = 2.0 * radius * world.UNITS_PER_PIXEL
	var projected: Vector3 = world.world_at(point)
	var basis := disc.global_basis
	_check(is_equal_approx(quad.size.x * basis.x.length(), diameter) and
			is_equal_approx(quad.size.y * basis.y.length(), diameter), "Footprint diameter mismatch at " + str(point))
	_check(absf(basis.z.normalized().y) > 0.999 and Vector2(disc.global_position.x, disc.global_position.z).is_equal_approx(Vector2(projected.x, projected.z)),
			"Footprint must lie flat on the true center")

func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error("BASE_AREA_FOOTPRINT_FAIL: " + message)
		failed = true
