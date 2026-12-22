extends SceneTree
## Gameplay clock boundaries, event ownership and live Field integration.
const FLOW := preload("res://scripts/expedition_rebuild/route_flow_v5.gd")
const STAGE := "res://scenes/levels/greyford_wilds.tscn"
const ENEMY := preload("res://scripts/field_enemy.gd")
const SPACE := preload("res://scripts/expedition_rebuild/grid_space.gd")
var failed := 0
var checks := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error("EXPLORATION FLOW: " + label)


func _timing() -> void:
	for fps in [30,60,120]:
		var wave := FLOW.new()
		var starts: Array[int] = []
		var pulls := 0
		for frame in range(1, fps*60+1):
			if wave.step(1.0/fps,0) >= 0:
				starts.append(frame)
			if wave.collect_xp():
				pulls += 1
		var expected: Array[int] = []
		for i in 3:
			for at in [.7,4.0,7.0,10.5]:
				expected.append(roundi((i*20.0+at)*fps))
		check(starts == expected, "four releases per cycle at %d FPS" % fps)
		check(pulls == 6*fps and wave.cycle == 3, "two-second ordinary XP window")
	var flow := FLOW.new()
	flow.step(16,0)
	check(flow.collect_xp() and not flow.allow_pack(), "harvest suppresses new pack warnings")
	check(flow.attack_slots(Vector2i(3,1), &"manor_03") == Vector2i(2,1), "one fewer token")
	flow.step(4,7)
	check(flow.cycle == 0 and not flow.collect_xp(), "near attackers extend the lull, not attraction")
	flow.step(2,7)
	check(flow.cycle == 1 and is_zero_approx(flow.phase), "extension ends after two seconds")
	for rank in 4:
		var stage := FLOW.new()
		stage.tier = rank
		check(stage.refill_plan(0,false,0).is_empty(), "initial landing")
		stage.step(.7,0)
		check(stage.refill_plan(30,false,0).is_empty() and stage.refill_plan(35,false,0).is_empty(), "no top-up at target")
		check(stage.refill_plan(29,false,0).batch == 1, "one missing, one replacement")
		check(stage.refill_plan(28,false,0).batch == 2, "respond to a new small deficit on the next tick")
		stage.step(.25,0)
		check(stage.refill_plan(20,false,0).batch == 10, "ten missing, ten replacements")
		check(stage.refill_plan(21,false,0).is_empty(), "cooldown prevents duplicate large packs")
		stage.step(16,0)
		check(stage.refill_plan(0,false,0).batch == FLOW.REFILL_BURST[rank], "refill during harvest")
		stage.step(.3,0)
		stage.watching_mine = true
		check(stage.refill_plan(0,false,0).batch == 12, "mine uses opening rate")
	var charging := FLOW.new()
	charging.charging = true
	check(charging.step(.7,0) < 0 and not charging.allow_pack(), "no wave or ambush while charging")
	charging.charging = false
	check(charging.step(.5,0) < 0 and charging.step(2.8,0) == 1, "no catch-up after charging")


func _exploration() -> void:
	var flow := FLOW.new()
	flow.travel(Vector2.ZERO)
	for i in range(1,21):
		flow.travel(Vector2.RIGHT * i * 24.0)
	flow.step(20,0)
	check(flow.tier == 2, "new road promotes")
	for pass_index in 2:
		for i in range(19,-1,-1):
			flow.travel(Vector2.RIGHT * i * 24.0)
		for i in range(1,21):
			flow.travel(Vector2.RIGHT * i * 24.0)
		flow.step(20,0)
		check(flow.tier == 2-pass_index, "backtracking cannot repeatedly promote")
	flow.travel(Vector2(2400,2400))
	flow.step(20,0)
	check(flow.tier == 0, "teleport does not earn a rank")
	flow.discover("event1")
	flow.discover("event2")
	flow.step(20,0)
	check(flow.tier == 1, "two places still grant one promotion")
	flow.discover("event1")
	flow.step(20,0)
	check(flow.tier == 1, "a repeated discovery is ignored")
	flow.enter(Vector2i.RIGHT, 3)
	flow.step(.7,0)
	check(flow.refill_plan(0,false,0).is_empty(), "skip the landing slot")
	flow.step(2.4,0)
	flow.enter(Vector2i.RIGHT, 3)
	check(flow.has_visited(Vector2i.RIGHT) and flow.allow_pack(), "crossing again cannot farm protection")
	flow.record_hit()
	flow.step(.5,0)
	flow.record_hit()
	var resumed := FLOW.new()
	resumed.restore(flow.snapshot())
	check(resumed.snapshot() == flow.snapshot(), "snapshot round trip")
	check(resumed.refill_plan(20,false,0).batch == 6, "smaller fill after two recent injuries")
	resumed.step(.2,0)
	check(resumed.refill_plan(29,true,4).batch == 1, "injuries do not lower the target")
	flow = FLOW.new()
	flow.step(.7,0)
	flow.timed_elite()
	check(flow.refill_plan(0,false,0).batch == 6, "elite reduces one burst")
	flow.step(.25,0)
	check(flow.refill_plan(0,false,0).batch == 12, "normal refill resumes")


func _events() -> void:
	var flow := FLOW.new()
	flow.step(5,0)
	flow.begin_event()
	flow.step(11,0)
	check(not flow.collect_xp() and not flow.allow_pack(), "event takes over")
	flow.finish_event(false)
	check(flow.blocked() and not flow.collect_xp(), "failure cannot replay missed XP")
	flow.step(4,0)
	check(flow.allow_pack() and flow.tier == 1, "new cycle resumes after failure")
	flow.discover("first")
	flow.begin_event()
	for i in 25:
		check(flow.step(1,0) == -1, "no ordinary reinforcements during defense")
	flow.finish_event(true)
	flow.finish_event(true)
	check(flow.tier == 2 and flow.recovery_left == 4.0, "success promotes once and grants recovery")
	flow.step(4,0)
	check(flow.step(.7,0) == 0, "restart at first batch")
	flow.begin_event()
	for i in 24:
		flow.step(1,0)
	flow.finish_event(false)
	check(is_equal_approx(flow.phase,4.7) and flow.tier == 2 and flow.step(2.3,0) == 2,
		"failed event resumes in the new cycle with no backfill")
	flow = FLOW.new()
	flow.step(17,0)
	flow.begin_event()
	flow.step(46,0)
	flow.finish_event(false)
	check(flow.cycle == 3 and is_equal_approx(flow.phase,3.0) and flow.step(1,0) == 1,
		"a long event consumes all passed cycles even in a coarse simulation")
	var levels := FLOW.new()
	levels.tier = 3
	check(levels.multipliers(Vector2i.RIGHT,1,2).is_equal_approx(Vector3(1.3,1.1,1.0)),
		"first ring caps and no extra hostile speed")
	check(levels.multipliers(Vector2i.ZERO,1,3).is_equal_approx(Vector3(.825,.85,1.05)),
		"fragile final pack")
	check(levels.attack_slots(Vector2i(3,1), &"pilgrimage_04").x == 2, "pilgrimage opening")


func _field() -> void:
	var f = (load(STAGE) as PackedScene).instantiate()
	f.field_seed = 26
	f.stage_active = false
	f.save_path = "user://route_flow_isolated.cfg"
	root.add_child(f)
	current_scene = f
	f.set_physics_process(false)
	f.player.set_physics_process(false)
	f.stage_active = true
	f.update_camera(0.0)
	f.camera.force_update_scroll()
	var enc = f.encounter
	check(f.route_flow_enabled, "new surface enables the pacing clock")
	var launches := {}
	for i in 80:
		enc.advance(.2)
		if i in [16, 32, 48, 64]:
			for e: Dictionary in enc.owned_enemies.duplicate():
				enc._hibernate_member(e)
		for e: Dictionary in enc.owned_enemies:
			if e.has("ambient_batch"):
				launches[e.ambient_batch] = true
				check(e.ambient_cycle == 0 and e.hp == e.max_hp, "new mob carries its own birth stats")
	check(launches.size() == 4 and enc.flow.collect_xp(), "all four birth profiles in the actual scene")
	for e: Dictionary in enc.owned_enemies.duplicate():
		enc._hibernate_member(e)
	check(f._ordinary_orb_pull() == 64.0, "ordinary attraction wired")
	var hero: Vector2 = f.player.position
	var row = f.enemy_config.row_for_kind(ENEMY.Kind.SLIME)
	var control: Dictionary = f.add_enemy_at(row,hero,1.0,true)
	enc.flow.spawn_batch = 3
	var end: Dictionary = f.add_enemy_at(row,hero,1.0,true)
	enc.flow.spawn_batch = -1
	check(is_equal_approx(end.hp, control.hp*.75) and not control.has("ambient_batch"), "only ambient mobs get the final modifier")
	var floor_cells := PackedByteArray()
	floor_cells.resize(112*112)
	floor_cells.fill(1)
	var mock := {"grid":{"open":floor_cells,"size":Vector2i(112,112),"cell_size":24,"origin":Vector2.ZERO}}
	var space := SPACE.new()
	space.setup(mock)
	f.chunks[Vector2i.ZERO] = mock
	f._chunk_space[Vector2i.ZERO] = space
	var at := space.cell_center(Vector2i(56,56))
	enc._heading = Vector2.RIGHT
	var lane = enc._lanes(at)
	var nearby: Array[Vector2] = []
	var pairs: Array[Vector2] = enc._flank_pair(at,Vector2.RIGHT,Rect2(0,0,2688,2688),lane,8,nearby,enc._pulse_floor(at))
	check(pairs.size() == 4 and pairs[0].y+ pairs[1].y==at.y*2, "two-sided clear road")
	nearby.append(at + Vector2(238,94))
	nearby.append(at + Vector2(304,94))
	nearby.append(at + Vector2(366,94))
	check(enc._flank_pair(at,Vector2.RIGHT,Rect2(0,0,2688,2688),lane,8,nearby,enc._pulse_floor(at)).is_empty(),
		"one blocked shoulder falls back to the ordinary lane")
	print("V5 flow live ambient ",launches)
	f.queue_free()


func run() -> void:
	_timing()
	_exploration()
	_events()
	_field()
	await process_frame
	print("V5 EXPLORATION FLOW ", checks-failed, "/", checks)
	quit(int(failed!=0))
