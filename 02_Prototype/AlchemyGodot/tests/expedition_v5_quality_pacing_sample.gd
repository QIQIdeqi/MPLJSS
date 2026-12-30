extends SceneTree
## Real selected field, generated terrain, enemy attacks, bolt/rune effects, XP pickup and automatic Q.
## A deterministic movement policy is a comparison fixture, not a human playtest.
## --fixed-fps 60 --script res://tests/expedition_v5_quality_pacing_sample.gd -- --migration-test --style=starter --seed=26 --seconds=120
const PROFILE := preload("res://scripts/run/profile_store.gd")
const SCENE := "res://scenes/levels/greyford_wilds.tscn"
const KEYS := [&"move_right", &"move_left", &"move_down", &"move_up"]
const STARTER := ["sk_soul_needle"]
const AREA := ["sk_blast_flask", "sk_firewall", "sk_fire_hammer", "sk_ground_spike", "sk_wave"]
const BURST := ["sk_fireball", "sk_fire_hammer", "sk_furnace_lens", "sk_soul_orb", "sk_soul_needle"]
const GUARD := ["sk_ground_spike", "sk_wave", "sk_mica_armor", "sk_renewal_flask", "sk_feather_draught"]
var field
var mode := "starter"
var seed := 26
var duration := 120.0
var include_boss := false
var dodge_token := -1
var boss_side := 1.0
var first_kill := -1.0
var first_level := -1.0
var first_rune := -1.0
var first_damage_rune := -1.0
var first_skill_rune_proc := -1.0
var first_resonance := -1.0
var observ := []
var granted := []
var hits := 0
var until_dodge := 0.0

func _initialize() -> void:
	run.call_deferred()

func choose_direction(from: Vector2, direction: Vector2) -> Vector2:
	if direction.length() < 0.05:
		return Vector2.ZERO
	direction = direction.normalized()
	for a in [0., .4, -.4, .85, -.85, 1.4, -1.4, 2.0, -2.0, PI]:
		var attempt: Vector2 = direction.rotated(a)
		if field.lab_can_walk(from + attempt * 46.0, 13.0):
			return attempt
	return Vector2.ZERO

func hold(d: Vector2) -> void:
	var buttons := [maxf(0,d.x),maxf(0,-d.x),maxf(0,d.y),maxf(0,-d.y)]
	for i in 4:
		if buttons[i] > .15:
			Input.action_press(KEYS[i],buttons[i])
		else:
			Input.action_release(KEYS[i])

func walk(t: float) -> void:
	var p: Vector2 = field.player.position
	var near := {}
	var d := INF
	for e: Dictionary in field.enemies:
		if not is_instance_valid(e.body) or e.hp <= 0.0:
			continue
		var current: float = p.distance_to(e.body.position)
		if current < d:
			d = current
			near = e
	var loot := Vector2.INF
	var loot_d := 440.0
	for drop: Dictionary in field.pickups:
		if drop.kind != 1 or not is_instance_valid(drop.sprite):
			continue
		var current: float = p.distance_to(drop.sprite.position)
		if current < loot_d:
			loot = drop.sprite.position
			loot_d = current
	var dir := Vector2.RIGHT.rotated(sin(t * .12) * .9)
	if not near.is_empty():
		var toward: Vector2 = p.direction_to(near.body.position)
		if d < 52:
			dir = -toward.rotated(.18)
			if t >= until_dodge:
				Input.action_press(&"dodge")
				until_dodge = t + 1.55
		elif loot.is_finite() and loot_d > 38.0 and loot.distance_to(near.body.position) > 52.0:
			dir = p.direction_to(loot)
		elif d > 118.0:
			dir = toward
		elif mode != "bolt" and mode != "starter":
			dir = toward.orthogonal().rotated(.35)
		else:
			dir = Vector2.ZERO
	elif loot.is_finite():
		dir = p.direction_to(loot)
	hold(choose_direction(p,dir))

func choose_rune() -> void:
	if not field.skill_alchemy_open():
		return
	var runes = field.quality_battle.runes
	var priorities := ["damage_up","quick","split","pierce","gild","reserve_damage","cast_range","area_up","link","extract"]
	var choice := {}
	var name := ""
	var rank := 999
	for rune: String in runes.current_offers():
		var next := priorities.find(rune)
		if next < 0:
			next = 30
		for action: Dictionary in runes.reward_actions(rune):
			var score := next * 4 + (0 if action.host in ["magic_bolt","sk_soul_needle"] else 1)
			if score >= rank:
				continue
			rank = score
			choice = action
			name = rune
	if not choice.is_empty() and runes.claim(runes.queue[0].id,name,choice.host,choice.slot,choice.old):
		granted.append(name + ":" + choice.host)
		if first_rune < 0.0:
			first_rune = field.run_time
		if first_damage_rune < 0.0 and name in priorities.slice(0,6):
			first_damage_rune = field.run_time
	if field.skill_alchemy_open():
		field.toggle_skill_alchemy()

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--style="):
			mode = arg.trim_prefix("--style=")
		if arg.begins_with("--seed="):
			seed = int(arg.trim_prefix("--seed="))
		if arg.begins_with("--seconds="):
			duration = clampf(float(arg.trim_prefix("--seconds=")), 20.0, 180.0)
		if arg == "--boss":
			include_boss = true
	var roster: Array = {"starter":STARTER,"bolt":[],"area":AREA,"burst":BURST,"guard":GUARD}.get(mode,STARTER)
	field = (load(SCENE) as PackedScene).instantiate()
	field.field_seed = seed
	if mode != "starter":
		# The test fixture owns only the entry's skill selection, not combat stats,
		# talents, the rune offer, output, movement, pickups or XP.
		field.save.set_value("quality_skills","version",PROFILE.QUALITY_SAVE_VERSION)
		var owned := {}
		for id in roster:
			owned[id] = 1
		field.save.set_value("quality_skills","stock",owned)
		field.save.set_value("quality_skills","loadout",roster)
		field.incoming_run = {}
	root.add_child(field)
	current_scene = field
	if not field.startup_complete or field.quality_battle == null or field.quality_battle.active != roster:
		push_error("Fixture startup or the reference build does not match: " + mode)
		quit(1)
		return
	var runes = field.quality_battle.runes
	runes.random.seed = seed * 901 + 179
	var peak := 0
	var lowest: float = field.hp
	var previous_hp: float = field.hp
	var previous_kills := 0
	var previous_level := 1
	var checkpoint := 20.0
	for frame in roundi(duration * 60.0):
		if field.ended:
			break
		Input.action_release(&"dodge")
		if frame % 6 == 0:
			walk(field.run_time)
		choose_rune()
		await physics_frame
		if first_kill < 0.0 and field.kills > 0:
			first_kill = field.run_time
		if field.level > previous_level:
			observ.append([field.level,snappedf(field.run_time,.01),field.kills,int(field.xp)])
			if first_level < 0.0:
				first_level = field.run_time
			previous_level = field.level
		if first_skill_rune_proc < 0.0 and not runes.marks.is_empty():
			# The rune HUD only records successful non-basic hosts here.
			first_skill_rune_proc = field.run_time
		if first_resonance < 0.0 and field.quality_battle.beat > 0:
			first_resonance = field.run_time
		if field.hp < previous_hp:
			hits += 1
		previous_hp = field.hp
		lowest = minf(lowest,field.hp)
		peak = maxi(peak,field.enemies.size())
		if field.run_time + .001 >= checkpoint:
			print("WILDS_BALANCE_WINDOW ",JSON.stringify({"mode":mode,"seed":seed,"time":checkpoint,
				"level":field.level,"kills":field.kills,"kps":float(field.kills-previous_kills)/20.0,"hp":field.hp,"depth":field.active_key}))
			previous_kills = field.kills
			checkpoint += 20.0
	hold(Vector2.ZERO)
	Input.action_release(&"dodge")
	print("WILDS_BALANCE_FINAL ",JSON.stringify({"mode":mode,"seed":seed,"time":field.run_time,"level":field.level,
		"roster":field.quality_battle.active,"kills":field.kills,"min_hp":lowest,"hits":hits,"peak":peak,"first_kill":first_kill,
		"first_level":first_level,"first_rune":first_rune,"first_damage_rune":first_damage_rune,
		"first_skill_rune_proc":first_skill_rune_proc,"first_resonance":first_resonance,
		"level_pulses":observ,"runes":granted,"dead":field.ended}))
	if include_boss and not field.ended:
		quit(0 if await run_boss() else 1)
	else:
		quit(int(include_boss))

func run_boss() -> bool:
	# Keep the level, legal equipped runes and remaining HP from the actual
	# preceding run. Only use a fixture shortcut for the walk to a real door.
	if field.level < 10:
		push_error("Boss sample requires level 10. Increase --seconds or change loadout.")
		return false
	var gate: Dictionary = field._hunt.gate
	for x in range(6, 26):
		if not gate.is_empty():
			break
		var key := Vector2i(x, 0)
		field.player.position = field._load_chunk(key).start
		field._enter_wilds_chunk()
		gate = field._hunt.gate
	if gate.is_empty():
		push_error("Seed has no reachable eastward door for the Boss fixture.")
		return false
	field._load_chunk(gate.key)
	field.place_player_for_gate(gate.position)
	var press := InputEventAction.new()
	press.action = &"interact"
	press.pressed = true
	root.push_input(press)
	await physics_frame
	var boss = field.boss
	if not is_instance_valid(boss):
		push_error("Authentic F did not enter the Wilds Boss arena.")
		return false
	var starting_hp: float = field.hp
	var boss_hp: float = boss.entry.hp
	var strikes: int = 0
	var hp_before := starting_hp
	for frame in 4800:
		Input.action_release(&"dodge")
		if frame % 4 == 0 and not field.player.locked:
			boss_walk(boss)
		choose_rune()
		await physics_frame
		if field.hp < hp_before:
			strikes += 1
		hp_before = field.hp
		if field.ended or not is_instance_valid(boss):
			break
	hold(Vector2.ZERO)
	Input.action_release(&"dodge")
	var victory: bool = field.ended and field.run_victory and field.victory_return_gate
	print("WILDS_BALANCE_BOSS ",JSON.stringify({"mode":mode,"level":field.level,"seed":seed,
		"max_hp":boss_hp,"boss_hp_left":boss.entry.hp if is_instance_valid(boss) else 0.0,
		"start_hp":starting_hp,"end_hp":field.hp,"hits":strikes,"seconds":field.boss_fight_seconds,"victory":victory}))
	return victory

func boss_walk(boss) -> void:
	var p: Vector2 = field.player.position
	var offset: Vector2 = boss.body.position - p
	var toward := offset.normalized()
	var lateral := toward.orthogonal() * boss_side
	var gap := offset.length()
	var move := toward if gap > 126.0 else -toward if gap < 68.0 else lateral
	var sweep: bool = boss.manor != null and boss.manor.action == "sweep"
	if sweep and boss.locked:
		move = -toward
	elif boss.phase == boss.Phase.AIM_DASH and boss.locked:
		move = boss.aim.orthogonal() * boss_side
	for zone: Dictionary in boss.zones:
		var d: Vector2 = p - zone.position
		if d.length() < float(zone.radius) + 26.0:
			move = d.normalized() if d.length() > 1.0 else lateral
			break
	var step := choose_direction(p,move)
	if step.dot(move) < 0.35:
		boss_side *= -1.0
		step = choose_direction(p,toward.orthogonal() * boss_side)
	hold(step)
	var windup: Dictionary = boss.windup_snapshot()
	if (sweep or boss.phase == boss.Phase.AIM_DASH) and not windup.is_empty() and gap < 210.0 and \
			boss.attack_token != dodge_token and float(windup.remaining) < .16 and field.player.has_dash_charge():
		dodge_token = boss.attack_token
		Input.action_press(&"dodge")
