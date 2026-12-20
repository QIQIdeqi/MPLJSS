extends SceneTree
## Run in a real stock combat scene and in the actual streamed adventure.
const LEGACY := preload("res://tests/legacy_battle_fixture.gd")
const WILDS := "res://scenes/expedition_rebuild/greyford_wilds.tscn"
const FIXTURE := preload("res://tests/event_gate_fixture.gd")
var checked := 0
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checked += 1
	if not ok:
		errors += 1
		printerr("EVENT_RETRY_FAIL ", label)

func make(path: String) -> Node2D:
	var stage := LEGACY.make_legacy() if path.is_empty() else (load(path) as PackedScene).instantiate()
	stage.field_seed = 26
	root.add_child(stage)
	current_scene = stage
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage.stage_active = true
	return stage

func press_f(field: Node2D) -> void:
	var input := InputEventAction.new()
	input.action = &"interact"
	input.pressed = true
	field._unhandled_input(input)

func run() -> void:
	var former := make("")
	await process_frame
	var site := FIXTURE.clear_center(former, Vector2i.ZERO)
	check(site.is_finite(), "legacy finds a legal initial socket")
	if not site.is_finite():
		quit(1)
		return
	former.player.position = site
	former.world_events.offer(site)
	former.world_events.kind = former.world_events.C.Kind.WAVES
	exercise_retry(former, site)
	var legacy: Variant = former.world_events
	var snapshot: Dictionary = legacy.checkpoint()
	legacy.restore_checkpoint(snapshot)
	legacy.state = legacy.State.NONE
	legacy.tick(0.0)
	check(legacy.state == legacy.State.OFFERED and legacy.center == site,
		"legacy checkpoint preserves failure socket, not a live attempt")
	former.queue_free()
	await process_frame
	var wild := make(WILDS)
	await process_frame
	var events: Variant = wild.world_events
	check(events != null, "actual procedural scene starts and mounts event controller")
	if events == null:
		quit(1)
		return
	var choice := Vector2.INF
	for key in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN,Vector2i(2,1),Vector2i(-2,1)]:
		var chunk: Dictionary = wild._load_chunk(key)
		for socket: Dictionary in chunk.sites:
			wild.player.position = socket.position
			events.tick(0.0)
			if events.state == events.State.OFFERED and events.center == socket.position and events.kind == events.C.Kind.WAVES:
				choice = socket.position
				break
		if choice.is_finite():
			break
	check(choice.is_finite(), "choose an actual generated waves event for retry")
	if choice.is_finite():
		exercise_retry(wild, choice)
		var remembered: Dictionary = events.checkpoint()
		events.restore_checkpoint(remembered)
		events.tick(0.0)
		check(events.state == events.State.OFFERED and events.center == choice,
			"procedural failure survives checkpoint and does not consume the anchor")
		exercise_nearest(wild)
	wild.queue_free()
	await process_frame
	print("WORLD_EVENT_RETRY_TIMERS %d/%d" % [checked-errors,checked])
	quit(0 if errors == 0 else 1)

func exercise_retry(field: Node2D, site: Vector2) -> void:
	var rt: Variant = field.world_events
	var tracker: Control = field.get_node("Interface/WorldEventTracker")
	var hard: Label = tracker.get_node("TaskDetail")
	var mastery: Label = tracker.get_node("TaskExtraDetail")
	var original_kind: int = rt.kind
	var stock: bool = field.is_infinite_field()
	field.player.position = site
	press_f(field)
	rt.view._process(0.0)
	check(rt.state == rt.State.ACTIVE and "%d 秒" % int(rt.active_limit()) in hard.text and "%d 秒" % int(rt.mastery_limit()) in mastery.text
		and hard.visible and mastery.visible and mastery.position.y > hard.position.y,
		"%s starts two separate countdown rows" % field.level_id)
	rt.elapsed = rt.mastery_limit()
	rt.view._process(0.0)
	check(rt.state == rt.State.ACTIVE and hard.visible and not mastery.visible and mastery.text.is_empty() and not rt.mastery(),
		"%s mastery expiry removes the whole row but not the hard countdown or the attempt" % field.level_id)
	var payout_count: int = field.material_drops.size()
	rt.kill_count = 2
	rt.elapsed = rt.active_limit() - 0.1
	rt.tick(0.11)
	rt.view._process(0.0)
	check(rt.state == rt.State.RESULT and rt.result == "事件超时" and rt.kill_count == 0 and rt.mobs().is_empty()
		and field.material_drops.size() == payout_count and not hard.visible
		and (not mastery.visible or (not mastery.text.is_empty() and not mastery.text.begins_with("精通剩余"))),
		"%s timeout erases partial attempt with no payout" % field.level_id)
	rt.tick(5.0)
	check(rt.state == rt.State.OFFERED and rt.center == site and rt.kind == original_kind and rt.mobs().is_empty(),
		"%s timeout restores same socket as optional offer without auto-start" % field.level_id)
	press_f(field)
	check(rt.state == rt.State.ACTIVE and rt.elapsed == 0.0 and rt.kill_count == 0,
		"%s F opens a fresh attempt" % field.level_id)
	field.player.position = site + Vector2(1050.0,0.0)
	rt.tick(0.1)
	check(rt.state == rt.State.RESULT and rt.result == "已离开事件范围" and rt.mobs().is_empty(),
		"%s leaving event radius resets live enemies" % field.level_id)
	rt.tick(5.0)
	check(rt.state != rt.State.ACTIVE, "%s no automatic restart outside range" % field.level_id)
	field.player.position = site
	rt.tick(0.0)
	check(rt.state == rt.State.OFFERED and rt.center == site and rt.kind == original_kind and rt.mobs().is_empty(),
		"%s reapproach needs F and preserves anchor/kind" % field.level_id)
	if stock:
		var snapshot: Dictionary = rt.checkpoint()
		check(snapshot.retry_sites.size() == 1, "legacy writes exact retry socket to checkpoint")

func exercise_nearest(field: Node2D) -> void:
	var rt: Variant = field.world_events
	# Spread mode may not reveal the next site when standing directly on
	# the current one. Probe the actual shared reveal area instead.
	var sites: Array = rt.registered_sites()
	for a: Dictionary in sites:
		for b: Dictionary in sites:
			var gap: float = a.position.distance_to(b.position)
			if a.id == b.id or gap > 1450.0 or gap < 80.0:
				continue
			var near_a: Vector2 = a.position.lerp(b.position,.44)
			var near_b: Vector2 = a.position.lerp(b.position,.56)
			if not field.lab_can_walk(near_a,16.0) or not field.lab_can_walk(near_b,16.0):
				continue
			field.player.position = near_a
			rt.tick(0.0)
			if rt.center != a.position or rt.revealed_sites().size()<2:
				continue
			field.player.position = near_b
			rt.tick(0.0)
			if rt.center != b.position or rt.revealed_sites().size()<2:
				continue
			check(rt.has_navigation_marker() and rt.interaction_offer().is_empty(),
				"nearest revealed target guides at a distance without exposing an actionable F")
			check(rt.markers().any(func(p: Dictionary) -> bool: return p.id == a.id)
					and rt.markers().any(func(p: Dictionary) -> bool: return p.id == b.id),
				"changing floating focus still preserves both event markers")
			return

	check(false, "fixture needs two nearby sockets")
