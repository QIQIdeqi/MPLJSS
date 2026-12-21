extends "res://tests/greyford_pacing_sample.gd"

## Input-driven balance sample, not a pass/fail or human playtest.
## --fixed-fps 60 --script res://tests/boss_lv10_pacing_sample.gd -- --migration-test --boss=greyford_01_boss --build=attack
const BUILDS := {
	"attack": [&"sk_thunder_salt", &"sk_blast_flask", &"sk_crystal_growth", &"sk_mercury_ring"],
	"mixed": [&"sk_fire_oil", &"sk_frost_powder", &"sk_mica_armor", &"sk_mercury_ring"],
	"control": [&"sk_frost_powder", &"sk_mist_flask", &"sk_wind_flask", &"sk_dew_tonic"],
}

var battle_clock := 0.0
var seen_attack := -1
var forced_dodge_at := -1.0
var step_side := 1.0

func drive() -> void:
	var boss = field.boss
	var p: Vector2 = field.player.position
	var p_to_boss: Vector2 = boss.body.position - p
	var gap := p_to_boss.length()
	var toward := p_to_boss.normalized()
	var lateral := toward.orthogonal() * step_side
	var move: Vector2 = toward if gap > 135 else -toward if gap < 65 else lateral
	if boss.locked and boss.attack_token != seen_attack:
		seen_attack = boss.attack_token
		forced_dodge_at = battle_clock + 0.20
	if boss.manor != null and boss.manor.action == "sweep" and boss.locked:
		move = -toward
	elif boss.phase == boss.Phase.AIM_DASH and boss.locked:
		move = boss.aim.orthogonal() * step_side
	for zone: Dictionary in boss.zones:
		var dz: Vector2 = p - zone.position
		if dz.length() < float(zone.radius) + 23.0:
			move = dz.normalized() if dz.length() > 5.0 else lateral
			forced_dodge_at = minf(forced_dodge_at, battle_clock) if forced_dodge_at >= 0.0 else battle_clock
			break
	var held := choose_direction(move)
	if held.is_zero_approx():
		step_side *= -1.0
		held = choose_direction(lateral * -1)
	set_move(held)
	if forced_dodge_at >= 0.0 and forced_dodge_at <= battle_clock and field.player.has_dash_charge():
		Input.action_press(&"dodge")
		forced_dodge_at = -1.0

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var fixture := "user://boss_lv10_pacing_%d.cfg" % OS.get_process_id()
	var boss_id := &"greyford_01_boss"
	var loadout := "mixed"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--boss="):
			boss_id = StringName(arg.trim_prefix("--boss="))
		if arg.begins_with("--build="):
			loadout = arg.trim_prefix("--build=")
	var normal := (load(CATALOG.find_level(region).scene_path) as PackedScene).instantiate()
	normal.stage_active = false
	normal.save_path = fixture
	normal.field_seed = 77
	root.add_child(normal)
	normal.set_physics_process(false)
	normal.player.set_physics_process(false)
	normal.level = 10
	normal.hp = normal.MAX_HP
	# Use the active roster and real level rewards. Obsolete skill ranks
	# left all nine picks open and silently paused the entire sample.
	var battle = normal.quality_battle
	battle.planned.assign(BUILDS[loadout])
	battle._activate_roster()
	normal._sync_quality_skills(normal.level)
	var runes = battle.runes
	while runes.has_pending():
		var settled := false
		for rune in runes.current_offers():
			var choices: Array = runes.reward_actions(rune)
			if choices.is_empty():
				continue
			var target: Dictionary = choices.front()
			if runes.claim(runes.queue[0].id,rune,target.host,target.slot,target.old):
				settled = true
				break
		if not settled:
			push_error("Unable to settle a level reward for " + loadout)
			quit(1)
			return
	var incoming: Dictionary = normal.capture_run()
	var boss_scene := load(CATALOG.find_level(boss_id).scene_path) as PackedScene
	field = boss_scene.instantiate()
	field.incoming_run = incoming
	field.save_path = fixture
	field.field_seed = 77
	root.add_child(field)
	current_scene = field
	normal.queue_free()
	var hp_min: float = field.hp
	var previous_hp: float = field.hp
	var previous_boss: float = field.boss.entry.hp
	var installed: float = previous_boss
	var active_time := 0.0
	var won_time := -1.0
	var death_time := -1.0
	var damage_actions := 0
	for i in 5400:
		if field.ended:
			break
		battle_clock = i / 60.0
		Input.action_release(&"dodge")
		if i % 4 == 0 and not field.player.locked:
			drive()
		await physics_frame
		if field.boss.preparation <= 0.0 and won_time < 0.0 and death_time < 0.0:
			active_time += 1.0 / 60.0
		if field.hp < previous_hp - 0.01:
			hits += 1
		if field.boss.entry.hp < previous_boss:
			damage_actions += 1
		previous_hp = field.hp
		previous_boss = field.boss.entry.hp
		hp_min = minf(hp_min, field.hp)
		if won_time < 0.0 and field.boss.dying:
			won_time = active_time
		if death_time < 0.0 and field.hp <= 0:
			death_time = active_time
	set_move(Vector2.ZERO)
	Input.action_release(&"dodge")
	print("LV10_BOSS ", JSON.stringify({"boss":boss_id,"build":loadout,"hp_start":installed,
		"hp_left":maxf(0.0, previous_boss),"player_hp":field.hp,"min_hp":hp_min,"hits":hits,
		"active_seconds":snappedf(active_time, 0.01),"won_time":snappedf(won_time, 0.01),
		"death_time":snappedf(death_time, 0.01),"boss_damage_actions":damage_actions}))
	quit(1 if damage_actions == 0 and hits == 0 else 0)
