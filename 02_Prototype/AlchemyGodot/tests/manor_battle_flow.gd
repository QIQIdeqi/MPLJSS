extends SceneTree
## Use real campaign and expedition stages. Optional HD_FRAMES captures the live viewport.
const OUTSKIRTS := "res://scenes/levels/greyford_01_boss.tscn"
const WILDS := "res://scenes/expedition_rebuild/greyford_wilds.tscn"
const STEP := 1.0 / 60.0
var field
var boss
var room
var hits := []
var origins := {}
var seen := {}
var checks := 0
var failures := 0
var directory := ""
var steps_seen := {}

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, note: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(note)

func record(amount: float, _aim: Vector2) -> bool:
	hits.append(amount)
	if room.strike_source != null and room.strike_source != boss.body:
		origins[amount] = room.strike_source.role
	return true

func tick(count: int) -> void:
	for i in count:
		boss.advance(STEP,field.player,record,field.burst)
		for e: Dictionary in room.state.events:
			seen[e.action] = true
	field.hint.text = boss.attack_hint()

func sample_walk() -> PackedVector2Array:
	var trail := PackedVector2Array([boss.body.position])
	var sweep := func(from: Vector2, to: Vector2, radius: float) -> void:
		if from != trail[-1] or to != boss.body.position or radius != boss.RADIUS:
			check(false,"wall detection follows each actual step")
		trail.append(to)
	var ignore := func(_amount: float, _aim: Vector2) -> bool: return false
	for i in 110:
		boss.advance(STEP,field.player,ignore,field.burst,Callable(),sweep)
		if not boss.body.velocity.is_zero_approx() and boss.art.texture.resource_path.ends_with("/walk.png"):
			steps_seen[boss.art.frame] = true
	return trail

func frame(label: String) -> void:
	if directory.is_empty():
		return
	field.update_camera(0.0)
	for i in 7:
		await process_frame
	await RenderingServer.frame_post_draw
	var hd = field.hd_view.world_view
	check(hd.granary != null and hd.granary.bounds.has_point(boss.body.position),"granary: " + label)
	check(root.get_texture().get_image().save_png(directory.path_join(label + ".png")) == OK,label)

func stage(path: String, incoming := {}) -> Node:
	var node := (load(path) as PackedScene).instantiate()
	node.field_seed = 77
	node.incoming_run = incoming
	node.stage_active = false
	root.add_child(node)
	current_scene = node
	node.set_physics_process(false)
	node.player.set_physics_process(false)
	return node

func start() -> void:
	field.activate_stage()
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	boss = field.boss
	boss.preparation = 0.0
	room = boss.manor
	check(room != null and boss.display_name == "庄园主","production boss selection")
	hits.clear()

func check_actor_sizes() -> void:
	var player_height: float = field.player.STANDING_HEIGHT * field.player.art.scale.y
	check(boss.art.scale.is_equal_approx(Vector2.ONE * player_height * 1.60 / 180.0),
		"lord matches 160% of the live player height")
	var standing := {"hoe":88.0, "glean":93.0, "whip":98.0}
	for m in room.members:
		var expected: float = player_height * 1.10 / standing[m.manor_role]
		check(m.body.art.scale.is_equal_approx(Vector2.ONE * expected),
			"hand matches 110% of the live player height: " + m.manor_role)

func check_wave() -> void:
	var count := {"hoe":0,"glean":0,"whip":0}
	for m in room.members:
		count[m.manor_role] += 1
		check(not m.body.parked and m.body.collision_layer == 4 and m.body.visible, "active pooled hand")
	check(count == {"hoe":3,"glean":2,"whip":1} and field.enemies.size() == 7, "three farmers, two gleaners, one overseer")

func check_slot_restore(saved: Dictionary) -> void:
	# Old saves identified hands by role. The current round stays at three.
	var old := saved.duplicate(true)
	old.hands.resize(3)
	for h in old.hands:
		h.erase("slot")
	for event in old.events:
		event.erase("slot")
	room.restore(old)
	check(room.members.size() == 3 and room.members[2].body.cast.action == "rally", "legacy wave preserves three surviving roles")
	room.restore(saved)
	var second = room.members[4].body
	room._cast(second,"glean",field.player.position,false)
	room.restore(room.snapshot())
	check(room.members[1].body.cast.is_empty() and room.members[4].body.cast.get("action") == "glean", "restore the right gleaner's cast")
	check(room.members[4].body == second, "restoring reuses its own body")
	room.restore(saved)

func check_fx_atlas() -> void:
	var clips := preload("res://scripts/manor/harvest_frames.gd").CLIPS
	var atlas := load("res://art/manor/harvest_fx.png") as Texture2D
	var last_row := 0
	for clip in ["wheat","land","slam","sweep","claw","whip","snap","bless","ward","break","charge"]:
		var info: Array = clips[clip]
		var cell := Vector2(info[1],info[2])
		var bottom := int(info[0]) + ceili(float(info[4]) / info[3]) * int(info[2])
		check(info[0] >= last_row and cell.x * info[3] <= atlas.get_width() and bottom <= atlas.get_height()
			and Rect2(Vector2.ZERO,cell).has_point(info[6]) and info[5] > 0, "valid FX row and pivot: " + clip)
		last_row = bottom

func run() -> void:
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	check_fx_atlas()
	root.size = Vector2i(1280,720)
	if DisplayServer.get_name() != "headless":
		directory = OS.get_environment("HD_FRAMES")
		if directory.is_empty() or not directory.is_absolute_path() or DirAccess.make_dir_recursive_absolute(directory) != OK:
			quit(2)
			return
	var opening = stage("res://scenes/levels/greyford_01.tscn")
	opening.level = 10
	opening.quality_battle.planned.assign(["sk_fireball","sk_blast_flask","sk_ground_spike","sk_wave"])
	opening.quality_battle._activate_roster()
	opening._sync_quality_skills(10)
	var seed_state: Dictionary = opening.capture_run()
	opening.queue_free()
	await process_frame
	field = stage(OUTSKIRTS,seed_state)
	start()
	await physics_frame
	await physics_frame
	var opening_at: Vector2 = boss.body.position
	check(boss.max_hp == 2400.0 and room._slots.size() == 6, "campaign health and room prewarm")
	check(room._slots.all(func(s): return s.parked and not s.visible and s.collision_layer == 0), "no contacts before summons")
	tick(64)
	check(room.members.is_empty() and not boss.windup_snapshot().is_empty(),"first staff warning precedes all spawns")
	await frame("01-staff")
	tick(45)
	check(boss.body.position == opening_at,"the opening cast stays planted")
	check_wave()
	check_actor_sizes()
	var farm_body: CharacterBody2D = room.members[0].body
	var home := farm_body.position
	farm_body.position = opening_at + Vector2.RIGHT * 10.0
	for i in 12:
		field._enemy_contacts.solve(field, STEP)
	check(boss.body.position == opening_at and farm_body.position.distance_to(opening_at) >= 43.3, "summons yield without displacing the landlord")
	farm_body.position = home
	for m in room.members:
		check(m.summoned and field.enemies.has(m) and boss.travel_bounds.has_point(m.body.position),"bounded and targetable")
	await frame("02-summons")
	tick(43)
	check(absf(boss.body.position.x - opening_at.x) > 10.0 and boss.body.velocity.length() > 0.0,"sidesteps after summoning")
	await frame("03-rally")
	check(seen.has("rally"),"overseer has an opening rally")
	var save_state: Dictionary = field.quality_checkpoint_record(field.capture_run()).state
	# Exercise value serialization and cast rebinding rather than a shallow dictionary copy.
	var data: Dictionary = bytes_to_var(var_to_bytes(save_state.manor))
	check_slot_restore(data)
	var trail := sample_walk()
	var paused := false
	for i in range(1,trail.size()):
		if trail[i] == trail[i-1]:
			paused = true
	check(trail.size() == 111 and paused and trail[0] != trail[-1],"walking includes a pause between steps")
	check(steps_seen.size() == 12, "full 12-frame walk in motion")
	room.restore(data)
	check(trail == sample_walk(),"restoring mid-step preserves position, pauses and subsequent choices")
	room.restore(data)
	check(room.members.size() == 6 and field.enemies.size() == 7 and room.members[2].body.cast.action == "rally","restore active summon group and windup once")
	check_actor_sizes()
	tick(28)
	check(room.members[0].body.haste > 0.0,"restored rally applies to other hands")
	var rally := preload("res://ui/combat/battle_status.gd").effects_on(room.members[0]).filter(func(v): return v.kind=="haste")
	check(rally.size()==1 and rally[0].total==4.0 and rally[0].left==room.members[0].body.haste,"rally badge follows the restored summon and its real interval")
	var farm = room.members[0]
	var glean = room.members[1]
	var whip = room.members[2]
	var p: Vector2 = boss.body.position + Vector2(75,20)
	field.player.position = p
	farm.body.position = p - Vector2(55,0)
	glean.body.position = p + Vector2(240,-65)
	whip.body.position = p + Vector2(145,60)
	tick(120)
	await frame("04-hands")
	tick(82)
	check(room.action == "sweep" and not boss.windup_snapshot().is_empty() and not hits.has(36.0),"sweep warning does no damage")
	var sweep_at: Vector2 = boss.body.position
	check(boss.body.velocity == Vector2.ZERO and boss.art.position.y == 0.0,"sweep rests at the real foot position")
	await frame("05-sweep")
	tick(30)
	check(hits.count(36.0) == 1 and boss.body.position == sweep_at,"single sweep hit from the advertised position")
	check(hits.has(16.0) and hits.has(14.0) and hits.has(13.0),"hoe, whip and seed each hit at release")
	check(origins.get(16.0) == "hoe" and origins.get(14.0) == "whip" and origins.get(13.0) == "glean","defensive runes see the attacking hand")
	await frame("06-impact")
	glean.body.position = p + Vector2(50,0)
	tick(100)
	check(room.action == "seal","furrow starts on time")
	var line: Array = room._main.segments[0]
	var next: Array = room._main.segments[1]
	var midpoint: Vector2 = line[1].lerp(next[1],0.5)
	field.player.position = midpoint
	tick(121)
	check(not hits.has(23.0),"furrow safe passage")
	await frame("07-furrow")
	field.player.position = line[0].lerp(line[1],0.5)
	tick(4)
	check(hits.count(23.0) == 1,"one contact with wheat")
	field.player.position = p
	tick(44)
	var before: float = boss.entry.hp
	var xp: int = field.xp
	var coins: int = field.coins
	var drops: int = field.pickups.size()
	var recoil_at: Vector2 = boss.body.position
	for m in room.members.duplicate():
		field.damage_enemy(m,10000.0)
	check(room.members.is_empty() and field.enemies.size() == 1 and field.xp == xp and field.coins == coins and field.pickups.size() == drops,"clearing hands adds no farmable rewards")
	tick(13)
	check(boss.entry.hp == before,"recoil travels before damage")
	await frame("08-recoil")
	tick(23)
	check(boss.body.position == recoil_at,"backlash stops the lord until the grain hits")
	check(is_equal_approx(boss.entry.hp,before - 6.0 * 32.0),"six simultaneous backlashes retain their original damage")
	tick(210)
	check(room.shield == 0.0 and room.action != "rent","no rent after clearing the field")
	check(seen.has("claw") and hits.has(11.0),"gleaner changes to close attack")
	boss.spring_charge = true
	field.player.position = boss.body.position + Vector2(80,0)
	tick(477)
	check(room.action == "sweep","second cycle warns")
	sweep_at = boss.body.position
	var sweep_aim: Vector2 = boss.aim
	field.player.position += Vector2(260,0)
	var evaded := false
	for i in 50:
		tick(1)
		evaded = evaded or boss.manor.dodged_sweep
	check(evaded and hits.count(36.0) == 1,"locked aim allows dodging")
	check(boss.body.position == sweep_at and boss.aim == sweep_aim,"sweep cannot follow a dodging player")
	tick(179)
	check(not boss.spring_charge and room.action != "seal","spring stops next wall")
	preload("res://tests/support/manor_finish.gd").finish(field, 50000.0)
	check(boss.dying and field.enemies.is_empty() and room.state.events.is_empty(),"boss death cancels summons and attacks")
	field.queue_free()
	await process_frame
	field = stage(WILDS)
	field._enter_chamber({"id":"test","key":field.active_key,"style":0,"position":field.player.position,"label":"首领"})
	start()
	await physics_frame
	await physics_frame
	tick(115)
	var remote_at: Vector2 = boss.body.position
	check_wave()
	var original_wilds_hp: float = 360.0 + 45.0 * field.level
	check(boss.max_hp == original_wilds_hp * 1.5 and field._rift_arena.has_point(room.members[1].body.position),"remote chamber health and coordinates")
	var first_wave: Array = room.members.duplicate()
	var first_life: int = first_wave[0].body.life_id
	check_actor_sizes()
	await frame("09-wilds")
	tick(537)
	check(boss.travel_bounds.has_point(boss.body.position) and boss.body.position.distance_to(remote_at) > 60.0,"roams within the remote chamber")
	await frame("10-wilds-wall")
	tick(193)
	check(room.action == "rent" and room.shield == 0.0,"rent warning")
	await frame("11-rent")
	if not directory.is_empty():
		var hand: Sprite2D = room.members[1].body.art
		var card: Sprite3D = field.hd_view.world_view.actor_cards[hand.get_instance_id()]
		check(hand.modulate.a < 0.999 and card.alpha_cut == SpriteBase3D.ALPHA_CUT_DISCARD
			and card.material_override is ShaderMaterial and card.material_override.get_shader_parameter("grain_fade"),
			"recall dissolves without compiling the transparent sprite prepass")
	before = boss.entry.hp
	field.damage_enemy(room.members[0],10000.0)
	tick(35)
	check(is_equal_approx(boss.entry.hp, before - 0.02 * original_wilds_hp),"a last-second kill still reaches the palm after rent")
	check(room.members.is_empty() and is_equal_approx(room.shield,0.125 * original_wilds_hp),"rent rechecks survivors at release")
	check(first_wave[1].hp == 0 and first_wave[1].body.parked and not first_wave[1].body.visible, "recalled hands retire from play")
	await frame("12-ward")
	var ward_at: Vector2 = boss.body.position
	tick(65)
	check(boss.body.position != ward_at and room.state.boss == boss.body.position and room.shield > 0.0,"ward follows the walking lord")
	before = boss.entry.hp
	var ward: float = room.shield
	field.damage_enemy(boss.entry,ward * 0.5)
	check(boss.entry.hp == before and is_equal_approx(room.shield,ward * 0.5),"ward absorbs damage")
	field.damage_enemy(boss.entry,ward * 0.5 + 1.0)
	check(is_equal_approx(boss.entry.hp,before - 1.0) and room.shield == 0.0,"ward overflow goes to HP")
	tick(240)
	check_wave()
	check(room.members[0].body == first_wave[0].body and room.members[0].body.life_id > first_life, "second wave reuses bodies with fresh lives")
	check(field.damage_enemy(first_wave[0],9999) == 0.0 and room.members[0].hp == room.members[0].max_hp, "stale references cannot hurt the new wave")
	field._leave_chamber()
	check(room.state.events.is_empty() and room.members.is_empty() and not is_instance_valid(field.boss),"retreat clears actors and projectiles")
	await process_frame
	if not directory.is_empty():
		for i in 4:
			await process_frame
		check(field.hd_view.world_view.granary == null, "surface restored")
	check(seen.size() == 10,"all ten actions exercised " + str(seen.keys()))
	field.queue_free()
	await process_frame
	await process_frame
	print("MANOR checks=",checks," failures=",failures," actions=",seen.keys())
	quit(0 if failures == 0 else 1)
