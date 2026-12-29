extends SceneTree
## Reproducible pacing probe, not a balance gate or a human playtest.
## --fixed-fps 60 --script res://tests/greyford_pacing_sample.gd -- --migration-test --style=area --seed=77
## Normal scene, real damage / XP pickup / Q drafts; does not opt into optional world events.

const CATALOG := preload("res://levels/catalog.tres")
const KEYS := [&"move_right", &"move_left", &"move_down", &"move_up"]
const AREA := ["sk_blast_flask","sk_firewall","sk_ground_spike","sk_corrosive_flask","sk_iceland_prism"]
const SINGLE := ["sk_fireball","sk_rolling_stone","sk_fire_hammer","sk_soul_needle","sk_soul_orb"]
const CONTROL := ["sk_ground_spike","sk_bubble","sk_mist_flask","sk_wave","sk_quartz_reed"]
var field: Node2D
var mode := "area"
var region := &"greyford_01"
var seed := 77
var picked: Array[String] = []
var first_kill := -1.0
var first_point := -1.0
var hits := 0
var first_event := -1.0
var first_skill := -1.0
var peak_alive := 0
var low_hp := 76.0
var until_dodge := 0.0
var first_gate := -1.0

func _initialize() -> void:
	run.call_deferred()

func set_move(d: Vector2) -> void:
	var buttons := [maxf(0, d.x), maxf(0, -d.x), maxf(0, d.y), maxf(0, -d.y)]
	for i in 4:
		if buttons[i] > 0.15:
			Input.action_press(KEYS[i], buttons[i])
		else:
			Input.action_release(KEYS[i])

func choose_direction(preferred: Vector2) -> Vector2:
	if preferred.length() < 0.15:
		return Vector2.ZERO
	var direction := preferred.normalized()
	for angle in [0.0, 0.50, -0.50, 0.95, -0.95, 1.47, -1.47, 2.19, -2.19]:
		var attempt := direction.rotated(angle)
		if not field.player.test_move(field.player.global_transform, attempt * 46.0):
			return attempt
	return Vector2.ZERO

func combat_move(frame: int) -> void:
	var p: Vector2 = field.player.position
	var target := Vector2.INF
	var loot := Vector2.INF
	var gap := INF
	var loot_gap := 280.0
	for enemy: Dictionary in field.enemies:
		if is_instance_valid(enemy.body):
			var point: Vector2 = enemy.body.position
			var distance := p.distance_to(point)
			if distance < gap:
				gap = distance
				target = point
	for pickup: Dictionary in field.pickups:
		if pickup.kind == 1 and is_instance_valid(pickup.sprite):
			var point: Vector2 = pickup.sprite.position
			var distance := p.distance_to(point)
			if distance < loot_gap:
				loot_gap = distance
				loot = point
	if gap < 55.0 and field.run_time >= until_dodge:
		until_dodge = field.run_time + 1.4
		Input.action_press(&"dodge")
	elif frame % 2 == 0:
		Input.action_release(&"dodge")
	var d := Vector2.RIGHT.rotated(sin(field.run_time * 0.18) * 1.2)
	if target.is_finite():
		var toward := p.direction_to(target)
		if gap < 70:
			d = -toward.rotated(0.22)
		elif loot.is_finite() and loot_gap > 83 and (loot.distance_to(target) > 91 or loot_gap < 137):
			d = p.direction_to(loot)
		elif gap > 120:
			d = toward
		elif not picked.is_empty():
			d = toward.orthogonal().rotated(0.22)
		else:
			d = Vector2.ZERO
	elif loot.is_finite():
		d = p.direction_to(loot)
	var held := choose_direction(d)
	set_move(held)

func spend() -> void:
	if field.ended or not field.skill_alchemy_open():
		return
	var panel = field.quality_rune_panel
	if first_point < 0.0:
		first_point = field.run_time
	if panel.finishing:
		return
	if panel.mode != "reward":
		panel.close()
	elif preload("res://tests/support/rune_draft_fixture.gd").equip(panel):
		picked.append(panel.hit.rune)
		if first_skill < 0.0:
			first_skill = field.run_time
	else:
		panel.activate({"kind":"decline"})

func sample(label: String, killed: int) -> void:
	print("GREYFORD_TRIAL ", JSON.stringify({"mode":mode,"region":region,"seed":seed,"label":label,"time":field.run_time,
		"level":field.level,"kills":field.kills,"interval_kills":field.kills-killed,"alive":field.enemies.size(),"hp":field.hp,"picks":picked}))

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--style="):
			mode = arg.trim_prefix("--style=")
		if arg.begins_with("--seed="):
			seed = int(arg.trim_prefix("--seed="))
		if arg.begins_with("--region="):
			region = StringName(arg.trim_prefix("--region="))
	var definition = CATALOG.find_level(region)
	if definition == null or definition.kind != 1:
		printerr("Unknown ordinary region: ", region)
		quit(2)
		return
	field = (load(definition.scene_path) as PackedScene).instantiate()
	field.field_seed = seed
	root.add_child(field)
	current_scene = field
	field.quality_battle.planned.assign(AREA if mode == "area" else SINGLE if mode == "single" else CONTROL)
	field.quality_battle._activate_roster()
	field.quality_battle.runes.random.seed = seed * 901 + 179
	field._sync_quality_skills(field.level)
	var previous_hp: float = field.hp
	var band := 20
	var previous_kills := 0
	for frame in 10800:
		if field.ended:
			break
		if frame % 6 == 0:
			combat_move(frame)
		elif frame % 2 == 0:
			Input.action_release(&"dodge")
		spend()
		await physics_frame
		if field.kills > 0 and first_kill < 0.0:
			first_kill = field.run_time
		if field.world_events.state != field.world_events.State.NONE and first_event < 0.0:
			first_event = field.run_time
		if field.portal_ready and first_gate < 0.0:
			first_gate = field.run_time
		if field.hp < previous_hp:
			hits += 1
		previous_hp = field.hp
		peak_alive = maxi(peak_alive, field.enemies.size())
		low_hp = minf(low_hp, field.hp)
		if field.run_time >= band:
			sample("20s_window", previous_kills)
			previous_kills = field.kills
			band += 20
	set_move(Vector2.ZERO)
	Input.action_release(&"dodge")
	print("GREYFORD_FINAL ", JSON.stringify({"mode":mode,"region":region,"seed":seed,"end_time":field.run_time,"level":field.level,"kills":field.kills,
		"dead":field.ended,"hits":hits,"minimum_hp":low_hp,"max_alive":peak_alive,"first_kill":first_kill,"first_point":first_point,
		"first_skill":first_skill,"first_event":first_event,"first_gate":first_gate,"picked":picked}))
	quit(0)
