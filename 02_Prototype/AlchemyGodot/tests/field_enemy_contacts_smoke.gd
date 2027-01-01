extends SceneTree
## Exercise actual V5 enemy bodies, arrival frames, guarded HP and kill receipts.
const STAGE := "res://scenes/levels/greyford_wilds.tscn"
const ENEMY := preload("res://scripts/field_enemy.gd")
const DT := 1.0 / 60.0

var f
var center: Vector2
var checks := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error("Enemy contacts: " + label)

func mob(offset := Vector2.ZERO, kind := ENEMY.Kind.SKELETON) -> Dictionary:
	return f.add_enemy_at(f.enemy_config.row_for_kind(kind), center + offset, 1.0, true)

func clear_group() -> void:
	for e: Dictionary in f.enemies:
		e.body.queue_free()
	f.enemies.clear()

func resolve(frames: int) -> void:
	for i in frames:
		f._enemy_contacts.solve(f, DT)

func stack() -> void:
	# A pull or a wave can put many bodies on exactly the same point.
	var hero: Vector2 = f.player.position
	for i in 30:
		mob()
	resolve(1)
	var first_max := 0.0
	for e: Dictionary in f.enemies:
		first_max = maxf(first_max, center.distance_to(e.body.position))
	check(first_max > 0.1 and first_max <= 5.01, "correction is bounded")
	resolve(90)
	var nearest := INF
	for i in f.enemies.size():
		var body: ENEMY = f.enemies[i].body
		check(body.position.is_finite() and f.lab_can_walk(body.position), "on walkable ground")
		for j in i:
			nearest = minf(nearest, body.position.distance_to(f.enemies[j].body.position))
	check(nearest >= 30.0, "30 coincident bodies spread, nearest %.2f" % nearest)
	check(f.player.position == hero, "no push on player")
	clear_group()

func priorities() -> void:
	var fixed := mob()
	var other := mob(Vector2.RIGHT * 4.0)
	for key in ["anchored", "rewinding", "displacement_immune", "root_left", "freeze_left"]:
		fixed[key] = 1.0 if key.ends_with("_left") else true
		other.body.position = center + Vector2.RIGHT * 4.0
		resolve(10)
		check(fixed.body.position == center and center.distance_to(other.body.position) >= 31.8, key)
		fixed.erase(key)
	fixed.body.set_farm_elite()
	fixed.body.begin_windup(center + Vector2.RIGHT * 140.0)
	check(fixed.body.committing_attack() and fixed.body.attack_action == &"charge", "calf winding up")
	var aimed: Vector2 = fixed.body.aim
	for state in [ENEMY.State.WINDUP, ENEMY.State.STRIKE]:
		fixed.body.state = state
		other.body.position = center + Vector2.RIGHT * 8.0
		resolve(10)
		check(fixed.body.position == center and fixed.body.aim == aimed and fixed.body.state == state, "charge not interrupted")
		check(other.body.position.distance_to(center) >= 42.8, "infantry yield to charge")
	fixed.body.state = ENEMY.State.CHASE
	other.body.position = center + Vector2.RIGHT * 7.0
	f.WORLD_EVENT_ARRIVAL.begin(other)
	resolve(2)
	check(fixed.body.position == center and other.body.position == center + Vector2.RIGHT * 7.0, "arrival holds")
	f.WORLD_EVENT_ARRIVAL.retire(other)
	resolve(10)
	check(fixed.body.position.distance_to(other.body.position) >= 42.8, "arrival joins crowd")
	clear_group()

func wall_contact() -> void:
	# The third contact tests the cell. A wall added on the next tick
	# must invalidate that result even with the same positions.
	for x in [-12, -11, -10]:
		mob(Vector2(x,0)).anchored = true
	var probe := mob(Vector2(12,0))
	resolve(1)
	check(probe.body.position.x > center.x + 12, "dense group shares open space")
	clear_group()
	var wall := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	shape.shape.size = Vector2(4, 120)
	wall.add_child(shape)
	wall.position = center
	f.actors.add_child(wall)
	await physics_frame
	for x in [-12, -11, -10]:
		mob(Vector2(x,0)).anchored = true
	probe = mob(Vector2(12,0))
	resolve(1)
	check(probe.body.position == center + Vector2(12,0), "dense group respects a new wall")
	clear_group()
	var a := mob(Vector2(-12, 0))
	var b := mob(Vector2(12, 0))
	resolve(6)
	check(a.body.position == center + Vector2(-12, 0) and b.body.position == center + Vector2(12, 0), "no force through wall")
	b.body.position = center + Vector2(-22, 0)
	resolve(24)
	check(a.body.position.x <= center.x - 10.9, "feet stop at wall")
	check(b.body.position.distance_to(a.body.position) >= 31.8, "free side can yield")
	clear_group()
	wall.queue_free()

func first_hit() -> void:
	var flow = f.encounter.flow
	flow.sweep.locked = true
	flow.spawn_batch = 1
	var ordinary := mob()
	check(ordinary.has("_first_hit_cap"), "dynamic guard enabled")
	var hp: float = ordinary.hp
	check(is_equal_approx(f.damage_enemy(ordinary, hp * 5.0), hp * 0.5), "ordinary first hit is capped")
	f.damage_enemy(ordinary, hp)
	var hurt := mob()
	check(f.damage_pure_resonance(hurt, 0.0) == 0.0 and hurt.has("_first_hit_cap"), "zero preserves guard")
	check(is_equal_approx(f.damage_pure_resonance(hurt, hp * 0.25), hp * 0.25) and not hurt.has("_first_hit_cap"), "sublethal ultimate spends guard")
	check(is_equal_approx(f.damage_enemy(hurt, hp), hp * 0.75), "follow-up can finish")
	flow.spawn_batch = -1
	var presets: Dictionary = load("res://scripts/skill_test_stage.gd").BUILD_PRESETS
	for family in ["star", "tide", "crystal", "aether"]:
		var battle = f.QUALITY_BATTLE.new()
		battle.setup(f, presets[family + "_5"])
		battle.advance(26.0, false)
		check(battle.beat == 0 and battle.elapsed == battle.PERIOD, "full charge stored " + family)
		flow.spawn_batch = 1
		var enemy := mob(Vector2(28, 12))
		flow.spawn_batch = -1
		flow.spawning_pursuit = true
		flow.pursuit.home = f.chunk_at(center)
		var pursuer := mob(Vector2(-28, 12))
		flow.spawning_pursuit = false
		check(enemy.has("_first_hit_cap") and pursuer.has("_first_hit_cap") and pursuer.body.pursuing, "both guarded")
		var total: float = enemy.hp + pursuer.hp
		var kills: int = f.kills
		f.WORLD_EVENT_ARRIVAL.begin(enemy)
		f.WORLD_EVENT_ARRIVAL.begin(pursuer)
		battle.advance(DT, f._quality_encounter_active())
		check(battle.beat == 1 and f.enemies.is_empty() and f.kills == kills + 2, "birth-frame sweep " + family)
		check(is_equal_approx(battle.fusion_damage, total), "actual HP only " + family)
		check(not enemy.has("spawn_grace_left") and not pursuer.has("spawn_grace_left"), "no orphan hold")
		battle.advance(1.5, false)
		check(f.kills == kills + 2 and battle.elapsed > 1.49, "no duplicate kills and next cycle advancing")

func run() -> void:
	f = load(STAGE).instantiate()
	f.field_seed = 26
	f.stage_active = false
	f.save_path = "user://test_contacts_%d.cfg" % OS.get_process_id()
	root.add_child(f)
	current_scene = f
	f.set_physics_process(false)
	f.player.set_physics_process(false)
	f.stage_active = true
	f.update_camera(0.0)
	f.camera.force_update_scroll()
	await process_frame
	center = f.player.position
	stack()
	priorities()
	await wall_contact()
	await process_frame
	first_hit()
	f.queue_free()
	await process_frame
	print("FIELD CONTACTS ", checks - failed, "/", checks)
	quit(int(failed > 0))
