extends SceneTree

const POOL := preload("res://scripts/run/combat_object_pool.gd")
const MOB := preload("res://scripts/field_enemy.gd")
var count := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	count += 1
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	var pool := POOL.new()
	pool.warm()
	pool.warm()
	var parent := Node2D.new()
	root.add_child(parent)
	var bounds := Rect2(0,0,2000,2000)
	check(pool.created == 300 and pool.shot_capacity == 500 and parent.get_child_count() == 0, "warm once without activating bodies")
	var first := pool.acquire_enemy(parent, MOB.Kind.BAT, bounds, null, Vector2(100,100))
	var peer := pool.acquire_enemy(parent, MOB.Kind.SLIME, bounds, null, Vector2(160,100))
	var normal := peer.art.material
	check(first.art.material == normal, "ordinary arrivals share one resting material")
	first.show_hurt()
	check(first.art.material != normal and first.art.material.get_shader_parameter("flash") == 1.0
			and peer.art.material.get_shader_parameter("flash") == 0.0, "one hit leaves its neighbor unchanged")
	var old_life := first.life_id
	first.begin_windup(Vector2(120,100))
	first.set_farm_elite()
	first.configure_event_elite(1.5,1.2)
	var feet_id := first.get_shape_owners()[0]
	check(first.get_shape_owners().size() == 1 and first.shape_owner_get_shape_count(feet_id) == 1
			and first.shape_owner_get_transform(feet_id) == Transform2D.IDENTITY
			and first.shape_owner_get_shape(feet_id, 0).radius == MOB.FOOT_RADIUS * 1.5
			and peer.shape_owner_get_shape(peer.get_shape_owners()[0], 0).radius == MOB.FOOT_RADIUS,
			"only the elite grows its centered collision circle")
	first.configure_difficulty(1.5,1.2)
	first.pursuing = true
	first.modulate.a = 0.2
	first.art.visible = false
	first.velocity = Vector2.ONE
	first.set_meta(&"ice_seal_fx",true)
	first.contact_receiver = check
	pool.release_enemy(first)
	pool.release_enemy(first)
	check(not first.visible and first.parked and not first.can_process() and first.velocity == Vector2.ZERO, "stop parked body")
	check(first.collision_layer == 0 and first.collision_mask == 0 and not first.contact_receiver.is_valid(), "park disconnects contact")
	pool.advance(POOL.BODY_DELAY - 0.01)
	var between := pool.acquire_enemy(parent, MOB.Kind.SPIDER, bounds, null, Vector2(22,22))
	check(between != first, "do not reuse while old targeting can linger")
	pool.advance(0.02)
	var next := pool.acquire_enemy(parent, MOB.Kind.SKELETON, bounds, null, Vector2(55,66))
	check(next == first and next.life_id > old_life and pool.reused == 1, "new life on same node")
	check(next.position == Vector2(55,66) and next.can_process() and next.collision_layer == 4 and next.collision_mask == 1, "restore physics")
	check(next.visible and next.art.visible and next.modulate == Color.WHITE and not next.has_meta(&"ice_seal_fx"), "no stale visuals")
	check(next.art.material == normal and next.shape_owner_get_shape(feet_id, 0).radius == MOB.FOOT_RADIUS,
			"an elite parked mid-flash returns with ordinary feet and resting material")
	check(next.state == MOB.State.CHASE and not next.pursuing and next.speed_multiplier == 1.0 and next.damage_multiplier == 1.0 and next._footprint_scale == 1.0, "restore ordinary AI")
	check(pool.acquire_enemy(parent, MOB.Kind.BAT, bounds, null, Vector2.ONE) != next, "double retirement ignored")
	var states: Array[Dictionary] = []
	for i in 500:
		states.append(pool.acquire_shot())
	var old := states[0]
	var serial: int = old._pool_generation
	old.target = first
	old.bounces = 4
	pool.release_shot(old)
	pool.release_shot(old)
	check(old.finished and pool.shot_returns == 1 and pool.shot_capacity == 500, "release once")
	pool.advance(POOL.SHOT_DELAY - 0.01)
	var extra := pool.acquire_shot()
	check(not is_same(old, extra) and pool.shot_capacity == 501, "grow instead of dropping a shot")
	pool.advance(0.02)
	check(old.finished and not old.has("target"), "drop expired target")
	var fresh := pool.acquire_shot()
	check(is_same(fresh, old) and serial < fresh._pool_generation and not fresh.has("finished") and not fresh.has("bounces"), "reuse clean state with new identity")
	var other := POOL.new()
	other.release_shot(fresh)
	check(other.shot_returns == 0 and fresh.has("_pool_owner"), "foreign pool ignored")
	pool.close()
	parent.free()
	check(pool.created == 0 and pool.shot_capacity == 0, "level teardown")
	print("COMBAT_POOL checks=",count," failures=",failures)
	quit(int(failures > 0))
