extends SceneTree
## Use the production outdoor field, encounter manager, enemy factory and
## perspective camera. No profile, attack simulation or UI is required.
const STAGE := "res://scenes/levels/greyford_wilds.tscn"
const SITES := preload("res://scripts/expedition_rebuild/pursuit_sites_v5.gd")
const FLOW := preload("res://scripts/expedition_rebuild/route_flow_v5.gd")
const VIEW := preload("res://scripts/hd_battle_view.gd")
const ENEMY := preload("res://scripts/field_enemy.gd")
var failed := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error("Pursuit: " + message)


func _clock() -> void:
	var f := FLOW.new()
	f.pursuit.set_seed(421)
	var due := roundi(f.pursuit.remaining * 10.0)
	check(due >= 360 and due <= 460, "first timer in range")
	for tick in range(1, 1261):
		f.step(.1,0)
		if f.pursuit.step(Vector2i.ZERO,.1,false,f.phase,false):
			check(tick == due, "release at rolled time, independent of ambient cycle")
			f.pursuit.launched()
			var delay := roundi(f.pursuit.remaining * 10.0)
			check(delay >= 300 and delay <= 400, "later timers stay in reduced range")
			due = tick + delay
			check(not f.allow_pack(), "ambient openings protected")
		if tick == 579:
			var saved := f.snapshot()
			var old := f.pursuit
			f = FLOW.new()
			f.restore(saved)
			check(f.snapshot() == saved, "pursuit clock resumes")
			var replay := FLOW.new()
			replay.restore(saved)
			for i in 8:
				replay.pursuit.launched()
				old.launched()
				check(replay.pursuit.remaining == old.remaining, "future draws survive save")
	check(f.pursuit.sent >= 3, "at least three groups due by 126s")
	var clock := f.pursuit
	clock.step(Vector2i.UP,2.0,false,2.0,false)
	var left := clock.remaining
	check(clock.sent == 0 and left >= 34 and left <= 44 and clock.approach_left == 0, "change of chunk")
	check(not clock.step(Vector2i.UP,50,true,4,false) and clock.remaining == left, "event does not count")
	check(not clock.step(Vector2i.UP,left,false,17,true), "do not pile onto a struggling player")
	check(clock.step(Vector2i.UP,.1,false,17.1,false), "do not round a safe late roll to next cycle")
	check(not clock.step(Vector2i.UP,.1,false,17.2,false), "no expensive per-frame retries")
	clock.restore({"remaining":11.25,"sent":2,"home":Vector2i.UP})
	check(clock.remaining == 11.25 and clock.sent == 2 and clock.home == Vector2i.UP, "old fixed countdown preserved")
	# Each 11-slot band uses the same descending weights. Exercise a fresh
	# opening roll on every new chunk and two independent repeats per stay.
	clock.set_seed(231)
	var first := PackedInt32Array()
	var repeats := PackedInt32Array()
	first.resize(11)
	repeats.resize(11)
	for i in 11000:
		clock.step(Vector2i(i+1,0),0.0,false,0.0,false)
		first[int(clock.remaining)-36] += 1
		for j in 2:
			clock.launched()
			repeats[int(clock.remaining)-30] += 1
	for i in 11:
		check(absi(first[i] - 100*(15-i)) < 200, "opening weight %d" % i)
		check(absi(repeats[i] - 200*(15-i)) < 300, "repeat weight %d" % i)
	print("PURSUIT DRAWS opening=",first," repeats=",repeats)
	f.restore({"cycle":2})
	check(f.pursuit.remaining >= 36 and f.pursuit.remaining <= 46, "older flow snapshot")
	f.tier = 3
	check(f.refill_plan(20,false,12).batch == 6, "close crowd slows refill but retains the target")
	f.step(10.5,0)
	check(is_equal_approx(f.chase_scale(),1.0), "normal wave speed")
	f.step(6.5,0)
	check(is_equal_approx(f.chase_scale(),.45), "harvest gap")
	f.step(5,0)
	check(is_equal_approx(f.chase_scale(),1.0), "speed recovers next wave")


func _exits() -> void:
	# East is geometrically closest. A fence forces a long detour around
	# the south end, so the nearest walkable exit is actually to the west.
	var cells := PackedByteArray()
	cells.resize(11*11)
	cells.fill(1)
	var west := Vector2i.LEFT
	var east := Vector2i.RIGHT
	var info := {"grid":{"open":cells,"size":Vector2i(11,11),"cell_size":24},
		"seams":{west:{"cell":Vector2i(0,4),"width_cells":1},east:{"cell":Vector2i(10,4),"width_cells":1}}}
	var space := SITES.SPACE.new()
	space.setup(info)
	var key := Vector2i.ZERO
	var field := {"_chunk_space":{key:space},"chunks":{key:info}}
	var cell := Vector2i(7,4)
	var pos := space.cell_center(cell)
	var placement := SITES.new()
	var nearest := placement._opening(field,key,pos,placement._distances(space,cell))
	check(nearest.direction == east, "unobstructed nearest exit")
	for y in 10:
		space.cells[11*y+8] = 0
	nearest = placement._opening(field,key,pos,placement._distances(space,cell))
	check(nearest.direction == west, "walkable distance beats the blocked shortcut")
	space.cells[11*4] = 0
	space.cells[11*10+8] = 0
	check(placement._opening(field,key,pos,placement._distances(space,cell)).is_empty(), "closed doors do not become spawn anchors")


func _remove_all(enc) -> void:
	for e in enc.owned_enemies.duplicate():
		enc._hibernate_member(e)


func _ownership(f) -> void:
	var own := preload("res://scripts/expedition_lab/encounters.gd").new()
	own.field = f
	var original: Array = f.enemies.duplicate()
	var a := {"body": f.player, "slot": 1}
	var b := {"body": f.player, "slot": 2}
	var c := {"body": f.player, "slot": 3}
	var event := {"body": f.player, "slot": 4}
	own.owned_enemies.assign([a, b, c])
	f.enemies.assign([a, event, b, c])
	own._reap_owned()
	check(own.owned_enemies == [a, b, c], "interleaved event does not evict an owned body")
	f.enemies.assign([c, event, a])
	own._reap_owned()
	check(own.owned_enemies == [a, c], "reordered field retains both live members around a removal")
	f.enemies.clear()
	own._reap_owned()
	check(own.owned_enemies.is_empty(), "empty field retires all owned actors")
	f.enemies.assign(original)


func _field(f) -> void:
	var enc = f.encounter
	var hero: Vector2 = f.player.position
	var key: Vector2i = f.chunk_at(hero)
	# The opening stretch keeps its full density, including a low-speed
	# harvest phase reached while exploring fresh ground.
	for frame in 24:
		enc.advance(.1)
	check(enc.owned_enemies.size() == 30 and enc._pack_load() <= 8, "30 visible do not starve authored packs")
	for count in [29, 25, 20, 12, 0]:
		enc.flow.phase = 16.0
		enc.flow.pursuit.remaining = 5.0
		while enc.owned_enemies.size() > count:
			enc._hibernate_member(enc.owned_enemies.back())
		for tick in 20:
			enc.advance(.1)
		check(enc._cull_outside_view(key) == 30 and enc.owned_enemies.size() == 30, "recover from %d during harvest" % count)
	var peak := 0
	for e in enc.owned_enemies:
		if e.has("spawn_grace_left"):
			e.spawn_grace_frame -= 1
			enc.ARRIVAL.hold(e,1.0)
		if e.hp > 0 and not e.has("spawn_grace_left") and SITES.on_screen(f,e.body.position):
			peak += 1
	check(peak == 30, "visible on open ground after grace, got %d" % peak)
	enc.flow.phase = 6.0
	enc.flow.pursuit.remaining = .1
	enc.advance(.1)
	check(enc.flow.pursuit.sent == 1 and enc.owned_enemies.size() == 50, "30 visible allow 20 offscreen pursuers")
	var empty: Array[Vector2] = []
	var plan := SITES.new().choose(f,key,empty)
	check(not plan.is_empty(), "real camera has enough off-screen ground")
	if plan.is_empty():
		return
	var pack := 0
	for e in enc.owned_enemies:
		var body: Node2D = e.body
		if not body.pursuing:
			continue
		pack += 1
		var pos := body.position
		check(not f.get_viewport_rect().grow(96).has_point(f.actors.get_global_transform_with_canvas() * pos), "off-screen margin")
		check((pos - hero).dot(plan.exit - hero) < 0, "opposite nearest exit")
		check(f.lab_can_walk(pos,10.0) and not e.has("spawn_grace_left"), "mobile, legal start")
		check(body.kind in [ENEMY.Kind.SKELETON, ENEMY.Kind.BAT] and not e.elite and not e.has("ambient_batch"), "ordinary melee")
		check(body.chase_speed(380)>200.0 and body.chase_speed(200)>body.chase_speed(80) and body.chase_speed(80)<200.0, "smooth approach")
	check(pack == 20 and enc.flow.pursuit.sent == 1, "one complete wave immediately")
	for frame in 12:
		enc.advance(.1)
	check(enc.owned_enemies.size() == 50, "no early culling or duplicate waves")
	var arriving: Array = enc.owned_enemies.filter(func(e): return e.body.pursuing)
	var first: Dictionary = arriving[0]
	var second: Dictionary = arriving[1]
	var offscreen: Vector2 = first.body.position
	first.body.position = hero
	second.body.position = hero
	enc._cull_outside_view(key)
	first.body.position = offscreen
	enc._cull_outside_view(key)
	check(not f.enemies.has(first), "a pursuit arrival loses its offscreen allowance upon first entry")
	enc._cull_outside_view(key+Vector2i.LEFT)
	check(not second.body.pursuing and f.enemies.has(second) and not second.body.dying, "crossing ends sprint but not a visible chase")
	_remove_all(enc)
	print("CAMPAIGN visible=",peak," pursuit=",pack," nearest=",plan.direction)
	# Exercise the actual damage receipt, including a mixed three-batch run.
	var row = f.enemy_config.row_for_kind(ENEMY.Kind.SKELETON)
	enc.flow.spawn_batch = 1
	var earlier: Dictionary = f.add_enemy_at(row, hero, 1.0, true)
	var old_hp: float = earlier.max_hp
	var previous = f.quality_battle
	f.quality_battle = preload("res://scripts/run/quality_battle.gd").new()
	f.quality_battle.setup(f, [])
	var solo: Dictionary = f.add_enemy_at(row, hero, 1.0, true)
	f._apply_bolt_hit(solo, old_hp * 2.0, {}, false)
	check(enc.flow.sweep.snapshot().samples.size() == 1 and enc.flow.sweep.snapshot().samples[0].lethal, "empty loadout samples the ten-slot bolt")
	enc.flow.sweep.restore({})
	f.quality_battle = preload("res://scripts/run/quality_battle.gd").new()
	f.quality_battle.setup(f, ["sk_soul_needle"])
	for i in 12:
		f.run_time = 8.0 + i
		enc.flow.spawn_batch = i % 3
		var mob: Dictionary = f.add_enemy_at(row,hero,1.0,true)
		f._apply_bolt_hit(mob, mob.max_hp * 0.05, {}, false)
		check(mob.hp < mob.max_hp and not mob.has("_sweep_sampled"), "basic bolt damage does not consume skill sample")
		var remaining: float = mob.hp
		check(is_equal_approx(f.damage_enemy(mob, mob.max_hp),remaining), "full-bar skill counts but only actual HP is paid")
	f.quality_battle = previous
	check(not enc.flow.sweep.locked and enc.flow.sweep.activate_at == 49.0, "30 seconds after recognition, not expedition start")
	var waiting: Dictionary = f.capture_run().outdoor_flow.waves
	enc.flow = FLOW.new()
	enc.flow.restore(waiting)
	f.run_time = 48.999
	f._advance_ordinary_spawns(0.0)
	check(not enc.flow.sweep.locked, "no premature increase after restoring a pending checkpoint")
	f.run_time = 49.0
	f._advance_ordinary_spawns(0.0)
	enc.flow.spawn_batch = 1
	var later: Dictionary = f.add_enemy_at(row,hero,1.0,true)
	enc.flow.spawn_batch = -1
	check(enc.flow.sweep.locked and is_equal_approx(later.hp,old_hp*2.0), "one change on the next spawn")
	check(earlier.hp == old_hp and earlier.max_hp == old_hp, "survivor HP is immutable")
	check(is_equal_approx(later.body.attack_damage_multiplier(),earlier.body.attack_damage_multiplier()*1.20), "new ordinary attack scale")
	check(is_equal_approx(f.damage_enemy(earlier,old_hp),old_hp) and not f.enemies.has(earlier), "older creature is still one-shot")
	_two_hits(f,later,old_hp,1.0)
	var saved: Dictionary = f.capture_run().outdoor_flow.waves
	enc.flow = FLOW.new()
	enc.flow.restore(saved)
	check(enc.flow.sweep.locked, "saved expedition retains two-hit pressure")
	enc.flow.sweep.pause_sampling(true)
	enc.flow.tier = 0
	for batch in 4:
		enc.flow.spawn_batch = batch
		var mob: Dictionary = f.add_enemy_at(row,hero,1.0,true)
		enc.flow.spawn_batch = -1
		check(is_equal_approx(mob.hp,old_hp*FLOW.HP[batch]*2.0), "all four batches retain the boost after relief")
		_two_hits(f,mob,mob.hp*.5,100.0)
	var unboosted: Dictionary = f.add_enemy_at(row,hero,1.0,true)
	check(not unboosted.has("_first_hit_cap") and is_equal_approx(unboosted.hp,old_hp), "authored spawns unchanged")
	f.damage_enemy(unboosted,unboosted.hp)
	enc.flow.sweep.pause_sampling(false)
	check(enc._launch_pursuit(key), "real pursuit after switch")
	check(enc.owned_enemies.size()==20, "whole boosted pursuit")
	for e in enc.owned_enemies.duplicate():
		check(e.has("_first_hit_cap") and e.body.pursuing and not e.has("ambient_batch"), "pursuit inherits pressure")
		check(is_equal_approx(e.body.sweep_attack_scale,1.20), "pursuit attack scale")
		_two_hits(f,e,e.max_hp*.5,100.0)
	f.run_time = 180.0
	enc._reap_owned()
	f._advance_timed_elite(.1)
	var elite: Dictionary = enc.owned_enemies[0]
	check(elite.elite and elite.has("timed_elite_period") and elite.hp == 150.0 and elite.max_hp == 150.0, "timed calf 100 + 50")
	check(not elite.has("_first_hit_cap") and elite.body.sweep_attack_scale == 1.0, "no common boost for calf")
	var group: Dictionary = enc._groups[enc._chunk_groups[key][0]]
	var before: Dictionary = enc._spawn(group,hero,ENEMY.Kind.SKELETON,true,false,0)
	enc.flow.sweep.locked = false
	var base: Dictionary = enc._spawn(group,hero,ENEMY.Kind.SKELETON,true,false,1)
	check(is_equal_approx(before.max_hp,base.max_hp + 50.0) and before.hp == before.max_hp and not before.has("_first_hit_cap"),"authored elite 50 extra HP")
	check(is_equal_approx(before.body.attack_damage_multiplier(),base.body.attack_damage_multiplier()), "no extra elite attack")


func _two_hits(f, mob: Dictionary, normal: float, overkill: float) -> void:
	var start: int = f.kills
	check(f.damage_enemy(mob,0.0) == 0.0 and mob.has("_first_hit_cap"), "no cost on zero damage")
	var first: float = f.damage_enemy(mob,normal*overkill,true)
	check(is_equal_approx(first,normal) and f.enemies.has(mob) and is_equal_approx(mob.hp,normal), "survives one lethal critical")
	check(f.kills == start and not mob.has("_first_hit_cap"), "no premature rewards or second guard")
	mob._qr_side = true
	var second: float = f.damage_enemy(mob,normal)
	check(is_equal_approx(second,normal) and not f.enemies.has(mob) and f.kills == start+1, "same-frame rune followup kills exactly once")


func _perspective(f) -> void:
	var enc = f.encounter
	_remove_all(enc)
	var view := VIEW.new()
	var world := VIEW.WORLD.new()
	# This camera-only fixture skips the full view setup. Own its prebuilt FX root.
	world.add_child(world.attack_effects)
	view.world_view = world
	world.field = f
	world.camera = Camera3D.new()
	world.add_child(world.camera)
	root.add_child(world)
	world.set_process(false)
	f.hd_view = view
	var hero: Vector2 = f.player.position
	var focus: Vector3 = world.surface_at(hero) + Vector3.UP * .39
	var occupied: Array[Vector2] = []
	var screen: Rect2 = f.get_viewport_rect().grow(96)
	for angle in [0.0,.5,1.0]:
		for zoom in [-1.0,0.0,1.0]:
			world.world_zoom.amount = zoom
			world.camera.position = focus + world.pose_with_world_zoom(world.STREET_OFFSET.lerp(world.OVERVIEW_OFFSET,angle))
			world.camera.fov = lerpf(47.0,43.0,angle)
			world.camera.look_at(focus)
			check(SITES.on_screen(f,hero), "hero visible")
			var sight := SITES.Sight.new(f)
			sight.prepare_center(hero)
			for i in range(-6, 7):
				for j in range(-4, 5):
					var pt := hero + Vector2(i * 108, j * 75)
					var feet: Vector3 = world.surface_at(pt)
					var expected: bool = not world.camera.is_position_behind(feet) and f.get_viewport_rect().has_point(world.camera.unproject_position(feet))
					check(sight.contains(pt) == expected, "batch matches direct camera projection")
			# Independent fresh-road fixture for each camera. Cycling lenses
			# during a long stay is covered by the exhausted case below.
			enc.flow = FLOW.new()
			enc.flow.phase = 16.0
			enc.flow.pursuit.remaining = 25.0
			for tick in 24:
				enc.advance(.1)
			var seen: int = enc._cull_outside_view(f.chunk_at(hero))
			check(seen == 30, "3D refill at pitch %s zoom %s got %d" % [angle,zoom,seen])
			if not enc.owned_enemies.is_empty():
				var actor: Dictionary = enc.owned_enemies[0]
				actor.body.position = hero + Vector2.RIGHT * 2000
				enc._cull_outside_view(f.chunk_at(hero))
				check(not f.enemies.has(actor), "3D exit culls immediately")
			_remove_all(enc)
			enc.flow.advance_ground(FLOW.CLEAR_AFTER)
			enc.flow.phase = 6.0
			for tick in 5:
				enc.advance(.1)
			check(enc.owned_enemies.is_empty(), "same camera cannot refill a cleared patch")
			var plan := SITES.new().choose(f,f.chunk_at(hero),occupied)
			if plan.is_empty():
				check(false, "enough ground for all camera positions in this fixture")
				continue
			check(plan.points.size()==20, "perspective pack size")
			for p: Vector2 in plan.points:
				var foot: Vector3 = world.surface_at(p)
				check(world.camera.is_position_behind(foot) or not screen.has_point(world.camera.unproject_position(foot)), "3D offscreen")
				check((p-hero).dot(plan.exit-hero)<0.0, "3D escape route")
	f.hd_view = null
	view.free()
	world.free()


func run() -> void:
	_clock()
	_exits()
	var f = (load(STAGE) as PackedScene).instantiate()
	f.field_seed = 26
	f.stage_active = false
	f.save_path = "user://test_pursuit_%d.cfg" % OS.get_process_id()
	root.add_child(f)
	current_scene = f
	f.set_physics_process(false)
	f.player.set_physics_process(false)
	f.stage_active = true
	f.update_camera(0.0)
	f.camera.force_update_scroll()
	await process_frame
	_ownership(f)
	_field(f)
	_perspective(f)
	f.queue_free()
	await process_frame
	print("V5 PURSUIT ", checks-failed, "/", checks)
	quit(int(failed > 0))
