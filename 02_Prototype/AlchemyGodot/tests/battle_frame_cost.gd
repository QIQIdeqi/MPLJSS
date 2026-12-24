extends "res://tests/expedition_v5_quality_pacing_sample.gd"
## Same route, build, clock and warmup across revisions. Reports CPU wall
## time between ticks (including UI and engine callbacks), never GPU fps.
const MOB := preload("res://scripts/field_enemy.gd")
var added := 0
var entered := 0
var native_ids := {}

func count_nodes(node: Node) -> void:
	added += 1
	if node is MOB:
		entered += 1
		native_ids[node.get_instance_id()] = true

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.has("--migration-test"):
		quit(2)
		return
	seed = 26
	duration = 46.0
	var area := "greyford_wilds"
	for arg in args:
		if arg.begins_with("--seconds="):
			duration = clampf(float(arg.trim_prefix("--seconds=")), 6.0, 120.0)
		if arg.begins_with("--area="):
			area = arg.trim_prefix("--area=")
	var roster: Array = [] if args.has("--empty") else AREA
	mode = "area"
	Engine.physics_ticks_per_second = 60
	seed(seed)
	if args.has("--raw-us"):
		# The resonance cycle has its own seed derived from the run ID.
		root.get_node("RunConfig").entry_id = "perf-%d-route" % seed
	field = load("res://scenes/levels/" + area + ".tscn").instantiate()
	field.field_seed = seed
	field.save_path = "user://cost_%d.cfg" % Time.get_ticks_usec()
	field.save.set_value("quality_skills", "version", PROFILE.QUALITY_SAVE_VERSION)
	var stock := {}
	for id in roster:
		stock[id] = 1
	field.save.set_value("quality_skills","stock",stock)
	field.save.set_value("quality_skills","loadout",roster)
	root.add_child(field)
	current_scene = field
	if not field.startup_complete or field.quality_battle.active != roster:
		quit(3)
		return
	field.encounter.flow.pursuit.set_seed(seed)
	var inv = field.quality_battle.runes
	inv.random.seed = 901 * seed + 179
	if args.has("--raw-us"):
		inv.trap_rng.seed = 84521
		field.quality_battle.catalyst_random.seed = seed
		field.alchemy_system.upgrades.rng.seed = seed
	for host in roster:
		var slot := 0
		for id in ["damage_up","crit_chance","crit_damage"]:
			if not inv.relocate(inv._create_item(id, 3),host,slot):
				quit(4)
				return
			slot += 1
	node_added.connect(count_nodes)
	var samples := PackedInt64Array()
	var us := 0
	var total := 0
	var slow := 0
	var previous := 0.0
	for frame in ceili(90.0 * duration):
		if field.ended or field.run_time >= duration - 0.0001:
			break
		Input.action_release(&"dodge")
		if not args.has("--idle") and frame % 6 == 0 and not field.world_controls_blocked():
			walk(field.run_time)
		if field.skill_alchemy_open():
			if not inv.queue.is_empty():
				inv.decline(inv.queue[0].id)
			if field.skill_alchemy_open():
				field.toggle_skill_alchemy()
		field.hp = field.max_health()
		var start := Time.get_ticks_usec()
		await physics_frame
		var cost := Time.get_ticks_usec() - start
		if field.run_time <= previous:
			continue
		previous = field.run_time
		if previous >= 3.0:
			samples.append(cost)
			us += cost
			slow += int(cost >= 16667)
			total += field.enemies.size()
	if previous < duration - 0.001 or samples.is_empty():
		quit(5)
		return
	if args.has("--raw-us"):
		# This interval includes the wait for the next physics frame.
		print("INTERVAL_US ", JSON.stringify(samples))
	samples.sort()
	var n := samples.size()
	var pool = field.combat_pool
	print("COST ", JSON.stringify({"map":area,"seed":seed,"n":n,"ms":snappedf(.001*us/n,.001),
		"mobs":pool.created,"reused":pool.reused,"shot_capacity":pool.shot_capacity,
		"shot_acquires":pool.shot_serial,"shot_returns":pool.shot_returns,
		"p95":samples[floori(.95*n)]*.001,"p99":samples[floori(.99*n)]*.001,"over16":slow,
		"active":snappedf(float(total)/n,.01),"kills":field.kills,"added":added,"mob_enter":entered,
		"mob_ids":native_ids.size(),"waves":field.encounter.flow.pursuit.sent,"hd":is_instance_valid(field.hd_view)}))
	quit(0)
