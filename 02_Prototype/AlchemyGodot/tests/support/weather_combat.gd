extends Node
## Graphical comparison fixture. Run the same file against both exported PCKs.
## --fixed-fps fixes simulation steps, never the wall time recorded in this CSV.
## Every weather case runs unmodified boss AI and damage. Only the explicitly
## named stress cases inject mobs or drops. No player saves or editor GM tools.

const PROFILE := preload("res://scripts/run/profile_store.gd")
const WEATHER := preload("res://scripts/hd_village_weather.gd")
const QUALITY := preload("res://scripts/settings/quality_profile.gd")
const LOADOUT := ["sk_blast_flask", "sk_firewall", "sk_fire_hammer", "sk_ground_spike", "sk_wave"]
const KEYS := [&"move_right", &"move_left", &"move_down", &"move_up"]
const BOSS_ROOMS := {
	"mill": ["greyford_01_boss", "庄园主"],
	"web": ["trade_road_02_boss", "织网型首领"],
	"spore": ["manor_03_boss", "赤斑菇首领"],
}
const SKIES := {"rain": WEATHER.Kind.RAIN, "snow": WEATHER.Kind.SNOW, "dusk": WEATHER.Kind.CLEAR}
const OUTDOORS := {"field":"greyford_01", "road":"trade_road_02", "manor":"manor_03"}
const STRESS := ["crowd", "loot", "mixed"]
var field
var folder := OS.get_environment("HD_FRAMES")
var steps := 600
var failures := 0
var checks := 0
var dodge_token := -1
var pictures := false
var cast_tick := -1
var casts := 0
var concurrent := 0
var skills_this_tick: Dictionary[String, bool] = {}


# An effect may spawn many cards. Count distinct skills that the actual
# skill manager starts in the same physics tick, even on a slow render.
func record_cast(id: String) -> void:
	var tick := Engine.get_physics_frames()
	if tick != cast_tick:
		cast_tick = tick
		skills_this_tick.clear()
	skills_this_tick[id] = true
	casts += 1
	concurrent = maxi(concurrent, skills_this_tick.size())


func _ready() -> void:
	run.call_deferred()


func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("COMBAT " + detail)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.has("--migration-test") or not folder.is_absolute_path() or DisplayServer.get_name() == "headless":
		printerr("Require --migration-test, a graphical renderer and an isolated HD_FRAMES directory")
		get_tree().quit(2)
		return
	var cases := PackedStringArray(["rain", "dusk", "snow", "crowd", "loot", "mixed",
		"mill_rain", "mill_dusk", "mill_snow", "web_rain", "web_dusk", "web_snow"])
	for arg in args:
		if arg.begins_with("--cases="):
			cases = arg.trim_prefix("--cases=").split(",", false)
		if arg.begins_with("--steps="):
			steps = clampi(int(arg.trim_prefix("--steps=")), 360, 3600)
	pictures = args.has("--shots")
	if args.has("--uncapped"):
		# The settings autoload can restore VSync after CLI processing.
		# Change only the isolated diagnostic process, never player settings.
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	check(not cases.is_empty() and DirAccess.make_dir_recursive_absolute(folder) == OK, "output directory or case list")
	print("COMBAT_DEVICE ", RenderingServer.get_video_adapter_name(), " ", get_tree().root.size,
		" renderer=", RenderingServer.get_current_rendering_method(), " vsync=", DisplayServer.window_get_vsync_mode(),
		" fps_limit=", Engine.max_fps, " screenshots=", pictures,
		" physics_hz=", Engine.physics_ticks_per_second, " max_steps=", Engine.max_physics_steps_per_frame)
	print("COMBAT_QUALITY ", JSON.stringify(QUALITY.current()))
	for scenario in cases:
		if failures:
			break
		var room := scenario.get_slice("_", 0) if "_" in scenario else "spore"
		var light := scenario.get_slice("_", 1) if "_" in scenario else scenario
		check((BOSS_ROOMS.has(room) and SKIES.has(light) and scenario.count("_") <= 1) or
			scenario in STRESS or OUTDOORS.has(scenario), "unknown case " + scenario)
		if not failures:
			await play(scenario, room, light)
		move(Vector2.ZERO)
		Input.action_release("dodge")
		if is_instance_valid(field):
			field.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	# All CSV samples and screenshots are complete. The audio thread drains
	# stopped footsteps and the last kill on a wall clock even under --fixed-fps.
	var drain_until := Time.get_ticks_msec() + 320
	while Time.get_ticks_msec() < drain_until:
		await get_tree().process_frame
	print("COMBAT_RESULT checks=", checks, " failures=", failures)
	get_tree().quit(int(failures > 0))


func move(direction: Vector2) -> void:
	var strengths := [direction.x, -direction.x, direction.y, -direction.y]
	for i in 4:
		if strengths[i] > .15:
			Input.action_press(KEYS[i], strengths[i])
		else:
			Input.action_release(KEYS[i])


func fight(boss) -> void:
	var at: Vector2 = field.player.position
	var offset: Vector2 = boss.body.position - at
	var forward := offset.normalized()
	var gap := offset.length()
	var direction := forward if gap > 126.0 else -forward if gap < 68.0 else forward.orthogonal()
	var sweep: bool = boss.manor != null and boss.manor.action == "sweep"
	if sweep and boss.locked:
		direction = -forward
	elif boss.phase == boss.Phase.AIM_DASH and boss.locked:
		direction = boss.aim.orthogonal()
	for zone: Dictionary in boss.zones:
		var d: Vector2 = at - zone.position
		if d.length() < float(zone.radius) + 26.0:
			direction = d.normalized() if d.length() > 1.0 else forward.orthogonal()
			break
	move(direction.normalized())
	var windup: Dictionary = boss.windup_snapshot()
	# Dodge a locked attack once. The first fan or scarecrow volley can
	# arrive well before the first dash or sweep.
	if not windup.is_empty() and gap < 210.0 \
			and boss.attack_token != dodge_token and float(windup.remaining) < .16 and field.player.has_dash_charge():
		dodge_token = boss.attack_token
		Input.action_press("dodge")


var placed_enemies := 0
var placed_loot := 0
var rerouted := 0

# Honor the actual terrain and keep the same spawn distance. Rotate only
# a blocked sample, without consuming the random stream used by combat.
func sample_ring(origin: Vector2, angle: float, radius: float, feet: float) -> Vector2:
	for turn in 24:
		var at := origin + Vector2.from_angle(angle + turn * (TAU * 5.0 / 24.0)) * radius
		if field.lab_can_walk(at, feet):
			if turn > 0:
				rerouted += 1
			return at
	check(false, "no passable sample on the stress ring")
	return Vector2.INF


func stress(scenario: String, step: int, center: Vector2) -> void:
	if step == 40 and scenario in ["loot", "mixed"]:
		for j in 400:
			var at := sample_ring(center, j * 2.4, 150 + j % 260, 1.0)
			if not at.is_finite():
				return
			if j % 2:
				field.add_pickup(at, 1)
			else:
				field.spawn_material_drop(at, "dew", 1, false)
			placed_loot += 1
	if step % 120 == 40 and scenario in ["crowd", "mixed"]:
		for j in 65:
			var at := sample_ring(field.player.position, j * 2.4, 190 + j * 2, 10.0)
			if not at.is_finite():
				return
			var entry: Dictionary = field.add_enemy_at(field.enemy_config.row_for_kind(j % 6), at)
			if entry.is_empty() or entry.body.footprint_radius() > 10.0:
				check(false, "stress enemy footprint or spawn")
				return
			placed_enemies += 1


func play(scenario: String, room: String, light: String) -> void:
	placed_enemies = 0
	placed_loot = 0
	rerouted = 0
	var start := Time.get_ticks_usec()
	var arena := SKIES.has(light)
	var area: String = BOSS_ROOMS[room][0] if arena else OUTDOORS.get(scenario, "manor_03")
	seed(26)
	get_tree().root.get_node("RunConfig").entry_id = "perf-26-route"
	field = load("res://scenes/levels/" + area + ".tscn").instantiate()
	field.field_seed = 26
	field.save_path = "user://weather_" + scenario + ".cfg"
	field.save.set_value("quality_skills", "version", PROFILE.QUALITY_SAVE_VERSION)
	var stock := {}
	for id in LOADOUT:
		stock[id] = 1
	field.save.set_value("quality_skills", "stock", stock)
	field.save.set_value("quality_skills", "loadout", LOADOUT)
	get_tree().root.add_child(field)
	get_tree().current_scene = field
	check(field.startup_complete and is_instance_valid(field.hd_view) and field.quality_battle.active == LOADOUT, scenario + " opening loadout")
	if failures:
		return
	if not arena:
		field.encounter.flow.pursuit.set_seed(26)
	var inv = field.quality_battle.runes
	inv.random.seed = 23426
	inv.trap_rng.seed = 84521
	field.quality_battle.catalyst_random.seed = 26
	cast_tick = -1
	field.alchemy_system.skills.quality_skill_started.connect(record_cast)
	var rig = field.hd_view.world_view
	var vp: RID = rig.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var sky: int = SKIES.get(light, WEATHER.Kind.CLEAR)
	rig.weather.rng.seed = 135
	rig.weather.upcoming.assign([sky])
	rig.preview_next_weather()
	rig.weather.elapsed = 0.0
	rig.weather.advance(10.0, rig.surface_at(field.player.position))
	var clock: float = rig.DUSK_AT_SECONDS if light == "dusk" else (37.0 if arena else 2.0)
	rig.cycle_time = clock
	rig.update_time_of_day(0.0)
	rig.lighting.update(rig, 9.0)
	check(rig.weather.current == sky and (light != "snow" or rig.weather.snow_cover > .95), scenario + " weather")
	check(not arena or (rig.dusk_amount > .99 if light == "dusk" else rig.night_amount > .99), scenario + " light")
	check(not arena or (is_instance_valid(field.boss) and field.boss.display_name == BOSS_ROOMS[room][1]
		and (field.boss.manor != null) == (room == "mill")), scenario + " boss identity")
	if failures:
		return
	var path := folder.path_join(scenario + ".csv")
	var file := FileAccess.open(path, FileAccess.WRITE)
	check(file != null, "cannot write " + path)
	if failures:
		return
	file.store_line("step,ms,gpu,draws,primitives,foes,loot,vfx,kills,dash,attack,hp,boss_hp,weather,snow,nodes,memory,resources,surface,draw,specialization,casts,concurrent,physics_ticks")
	var rows := []
	var center: Vector2 = field.player.position
	var boss_hp: float = field.boss.entry.hp if arena else 0.0
	var minimum_hp := boss_hp
	var attacked := false
	var peak_foes := 0
	var peak_loot := 0
	var peak_vfx := 0
	var peak_skills := 0
	var total_casts := 0
	var captured := false
	dodge_token = -1
	var step := 0
	print("COMBAT_LOAD ", scenario, " ms=", (Time.get_ticks_usec() - start) * .001,
		" area=", area, " boss=", field.boss.display_name if arena else "-", " viewport=", rig.get_viewport().size)
	var previous := Time.get_ticks_usec()
	for i in steps * 2 + 50:
		if field.ended or (arena and (not is_instance_valid(field.boss) or field.boss_death
				or is_instance_valid(field.boss_victory))):
			break
		if field.skill_alchemy_open():
			if not inv.queue.is_empty():
				inv.decline(inv.queue[0].id)
			if field.skill_alchemy_open():
				field.toggle_skill_alchemy()
		if field.world_controls_blocked():
			await get_tree().process_frame
			previous = Time.get_ticks_usec()
			continue
		rig.cycle_time = clock
		rig.weather.elapsed = 0.0
		concurrent = 0
		casts = 0
		if scenario in STRESS:
			stress(scenario, step, center)
		if step % 4 == 0:
			if arena:
				fight(field.boss)
			else:
				move(Vector2.from_angle(step * .034))
		if not arena and step % 90 == 55:
			Input.action_press("dodge")
		var physics_start := Engine.get_physics_frames()
		await get_tree().process_frame
		Input.action_release("dodge")
		var now := Time.get_ticks_usec()
		var boss_alive := arena and is_instance_valid(field.boss)
		var token: int = field.boss.attack_token if boss_alive else -1
		var remaining: float = field.boss.entry.hp if boss_alive else 0.0
		var foes: int = field.enemies.size()
		var loot: int = field.pickups.size() + field.material_drops.size()
		var vfx: int = rig.attack_effects.get_child_count()
		attacked = attacked or token > 0
		minimum_hp = minf(minimum_hp, remaining)
		peak_foes = maxi(peak_foes, foes)
		peak_loot = maxi(peak_loot, loot)
		peak_vfx = maxi(peak_vfx, vfx)
		peak_skills = maxi(peak_skills, concurrent)
		total_casts += casts
		rows.append([step, (now - previous) * .001, RenderingServer.viewport_get_measured_render_time_gpu(vp),
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			foes, loot, vfx, field.kills, field.player.dash_use_id, token, field.hp, remaining,
			rig.weather.current, rig.weather.snow_cover, get_tree().get_node_count(), OS.get_static_memory_usage(),
			Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
			Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE),
			Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW),
			Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION), casts, concurrent,
			Engine.get_physics_frames() - physics_start])
		previous = now
		if pictures and not captured and ((boss_alive and token > 0 and field.boss.locked
				and float(field.boss.windup_snapshot().get("remaining", INF)) <= .40) or step == (329 if arena else 96)):
			await RenderingServer.frame_post_draw
			check(get_tree().root.get_texture().get_image().save_png(folder.path_join(scenario + ".png")) == OK, scenario + " screenshot")
			captured = true
			previous = Time.get_ticks_usec()
		step += 1
		if step >= steps:
			break
	for row in rows:
		file.store_csv_line(row)
	file.close()
	check(step >= mini(360, steps), scenario + " insufficient active frames")
	check(not arena or (attacked and minimum_hp < boss_hp), scenario + " exchange of attacks")
	check(peak_vfx > 0, scenario + " missing live combat effects")
	check(total_casts > 0, scenario + " no actual skill casts")
	check(scenario not in ["crowd", "mixed"] or peak_foes >= 60, scenario + " crowd")
	check(scenario not in ["loot", "mixed"] or peak_loot >= 390, scenario + " pile")
	check(not pictures or captured, scenario + " missing screenshot")
	if scenario in STRESS:
		print("COMBAT_PLACEMENT ", scenario, " enemies=", placed_enemies, " loot=", placed_loot, " adjusted=", rerouted)
	print("COMBAT_POOL ", scenario, " mobs=", field.combat_pool.created,
		" reused=", field.combat_pool.reused, " shots=", field.combat_pool.shot_capacity,
		" waves=", 0 if arena else field.encounter.flow.pursuit.sent)
	print("COMBAT_CASE ", scenario, " steps=", step, " kills=", field.kills, " foes=", peak_foes,
		" loot=", peak_loot, " effects=", peak_vfx, " boss_min=", minimum_hp,
		" casts=", total_casts, " simultaneous=", peak_skills)
