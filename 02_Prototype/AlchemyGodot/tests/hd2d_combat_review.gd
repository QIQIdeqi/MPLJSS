extends SceneTree
## Production skill stage and battle scenes. No save, all skills/parents/runes
## at level one. Set HD_FRAMES to an absolute directory for real 3D captures.
const VIEW := preload("res://scripts/hd_battle_view.gd")
const WORLD := preload("res://scripts/hd_battle_world.gd")
const ATLAS := preload("res://scripts/hd2d/combat/atlas.gd")
const SHEET := preload("res://art/vfx/eleven/sheets/aether_dose.png")
const WEATHER := preload("res://scripts/hd_village_weather.gd")
const ENEMY := preload("res://scripts/field_enemy.gd")
const BOSS := preload("res://scripts/boss_arena.gd")
const STAGE := "res://scenes/skill_test_stage.tscn"
const STEP := 1.0 / 60.0
var field
var world: WORLD
var path := ""
var failures := 0
var checks := 0
var shots := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if "--migration-test" not in OS.get_cmdline_user_args():
		quit(2)
		return
	if DisplayServer.get_name() != "headless":
		path = OS.get_environment("HD_FRAMES").replace("\\","/")
		if not path.is_empty() and (not path.is_absolute_path() or DirAccess.make_dir_recursive_absolute(path) != OK):
			quit(2)
			return
	_quality(2)
	await _load(STAGE)
	await _single("sk_magnesium_ribbon", 13, "01-star")
	await _single("sk_wash_bottle", 7, "02-tide")
	await _single("sk_crystal_spring", 12, "03-crystal")
	await _single("sk_wraith_whale", 32, "04-aether")
	await _single("sk_thunder_salt", 8, "05-salt")
	await _single("sk_crystal_growth", 15, "06-growth")
	await _single("sk_soul_needle", 2, "07-link", "link")
	await _moving_cards()
	await _budget()
	if world.battle_accents:
		_pressure()
		_cache()
	await _release()
	await _load(STAGE, true)
	await _combo(false)
	await _combo(true)
	await _release()
	await _load("res://scenes/levels/greyford_01.tscn")
	await _warnings()
	await _release()
	await _load("res://scenes/levels/greyford_01_boss.tscn")
	await _granary()
	await _release()
	await _load("res://scenes/levels/capital_05_boss.tscn")
	await _boss_dash()
	await _release()
	await _load("res://scenes/levels/trade_road_02_boss.tscn")
	await _boss()
	await _release()
	# The audio device consumes real seconds even with --fixed-fps. Allow
	# its final stopped voices to drain after all sound nodes leave the tree.
	var drain_until := Time.get_ticks_msec() + 320
	while Time.get_ticks_msec() < drain_until:
		await process_frame
	print("HD2D COMBAT review hd=", ATLAS.ART.enabled()," shots=",shots," checks=",checks," failures=",failures)
	quit(int(failures > 0 or shots < 16))


func _quality(index: int) -> void:
	ATLAS.QUALITY.set_profile(ATLAS.QUALITY.PRESETS.values()[index])


func _load(scene: String, legacy := false) -> void:
	seed(226)
	field = (load(scene) as PackedScene).instantiate()
	field.field_seed = 120
	if scene == STAGE:
		field.start_in_legacy_demo = legacy
	root.add_child(field)
	current_scene = field
	if not is_instance_valid(field.hd_view):
		field.hd_view = VIEW.new()
		field.add_child(field.hd_view)
		field.hd_view.attach(field)
	if scene == STAGE:
		field._build_panel.hide()
		field._panel.hide()
		field.test_basic_attack = false
	# Disabling a whole subtree removes its bodies from the physics space.
	# Keep them attached for the original warning test_move() queries.
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	field.set_process(false)
	field.hd_view.set_process(false)
	world = field.hd_view.world_view
	world.preview_environment_paused = true
	_check(is_instance_valid(world.battle_accents) == ATLAS.ART.enabled(), "art switch")
	_sky(2.0,WEATHER.Kind.CLEAR)
	field.update_camera(0.0)
	for i in 22:
		field.hd_view._process(STEP)
	await process_frame


func _release() -> void:
	world.clear_skill_fx()
	if world.battle_accents:
		_check(not world.battle_accents.visible, "reset hides the whole batch")
	current_scene = null
	field.queue_free()
	world = null
	field = null
	await process_frame
	await process_frame
	_check(ATLAS._keys.is_empty() and ATLAS._bank.is_empty(), "release sheet cache")


func _sky(hour: float, kind: WEATHER.Kind) -> void:
	world.cycle_time = hour
	world.weather.current = kind
	world.weather.cloud_cover = 0.4 if kind != WEATHER.Kind.CLEAR else 0.0
	world.weather.snow_cover = 0.88 if kind == WEATHER.Kind.SNOW else 0.0
	world.weather.rain.emitting = kind == WEATHER.Kind.RAIN
	world.weather.snow.emitting = kind == WEATHER.Kind.SNOW
	world.update_time_of_day(0.0)


func _tick() -> void:
	# Advance gameplay and its actual effect players at the same fixed rate.
	# The viewport itself is frozen, so the GPU cannot alter the sampled phase.
	field._physics_process(STEP)
	world.combo_effects._process(STEP)
	for action in world.attack_effects.get_children():
		if action.get_script() and not action.is_queued_for_deletion() and action.has_method("_process"):
			action.call("_process", STEP)
	if world.battle_accents:
		world.battle_accents.begin_view(world.camera.global_basis, STEP)


func _card(skill: String, event := "") -> Sprite3D:
	for action in world.attack_effects.get_children():
		if action.is_queued_for_deletion() or action.get_meta("skill_id","") != skill:
			continue
		if not event.is_empty() and event != action.get_meta("event",""):
			continue
		for card: Sprite3D in action.find_children("*","Sprite3D",true,false):
			if card.is_visible_in_tree() and card.texture and card.modulate.a > 0.14:
				return card
	return null


func _single(id: String, tick: int, name: String, rune := "") -> void:
	var bindings := [] if rune.is_empty() else [{"host":id,"rune":rune,"level":1,"slot":0}]
	_check(field.configure_quality_test([id],bindings), "equip " + name)
	var skills: SkillManager = field.test_skills()
	_check(skills.runtime_for(StringName(id)).level == 1, "rank " + name)
	await process_frame
	var card: Sprite3D
	for i in 120:
		_tick()
		if i < tick:
			continue
		card = _card(id) if rune.is_empty() else _card("quality_rune_fx","link_hit")
		if card:
			break
	if _check(is_instance_valid(card), "live effect " + name):
		var atlas := card.material_override as ShaderMaterial
		_check((atlas != null and atlas.shader == ATLAS.INK) == ATLAS.ART.enabled(), "atlas " + name)
		if atlas and atlas.shader == ATLAS.INK:
			_check(atlas.get_shader_parameter("sheet") == card.texture, "same PixelFX source " + name)
	await _shot(name)


func _moving_cards() -> void:
	# Flight sprites sit under a rotating parent. Bubbles show a cropped
	# part of each sheet cell, so deriving the grid from the crop is unsafe.
	for id: String in ["sk_gravity_stone","sk_mithril_drop","sk_spirit_gel","sk_soul_needle","sk_corrosive_flask"]:
		_check(field.configure_quality_test([id],[]), "equip flight " + id)
		_check(field.test_skills().runtime_for(StringName(id)).level == 1, "flight rank " + id)
		await process_frame
		var kind := "zone_start" if id == "sk_corrosive_flask" else "flight"
		var card: Sprite3D
		for i in 120:
			_tick()
			card = _card(id,kind)
			if card:
				break
		if not _check(is_instance_valid(card), "moving card " + id):
			continue
		var atlas := card.material_override as ShaderMaterial
		_check((atlas != null and atlas.shader == ATLAS.INK) == ATLAS.ART.enabled(), "flight atlas " + id)
		if atlas and atlas.shader == ATLAS.INK:
			_check(atlas.get_shader_parameter("cells") == Vector2i(8,3), "flight grid " + id)
			_check(atlas.get_shader_parameter("facing") == card.billboard, "flight facing " + id)


func _combo(split: bool) -> void:
	field.set_test_dummy_count(3)
	field.set_test_split(split)
	field.equip_test_combo(&"combo_crystal_wall")
	var skills: SkillManager = field.test_skills()
	_check(skills.runtimes.size() == 2 and skills.unlocked_chains().size() == 1, "two parents")
	for runtime in skills.runtimes:
		_check(runtime.level == 1, "parent rank")
		runtime.cooldown_left = 100.0
	await process_frame
	for i in 20:
		_tick()
	_check(not world.combo_effects._fx._live.is_empty(), "live combo")
	var drawn := false
	for sprite in world.combo_effects._cards:
		if sprite.visible:
			drawn = true
			_check((sprite.material_override != null) == ATLAS.ART.enabled(), "combo uses the selected art")
	_check(drawn, "combo PixelFX cards")
	await _shot("09-wall-split" if split else "08-wall")


func _warnings() -> void:
	var at: Vector2 = field.player.position
	var offsets := [Vector2(-57,-20),Vector2(150,95),Vector2(-176,-126),
			Vector2(-102,-97),Vector2(83,-31),Vector2(184,-86),Vector2(-179,109)]
	for kinds in [[0,1,2],[3,4,5,6]]:
		var bodies: Array[ENEMY] = []
		for k in kinds:
			var entry: Dictionary = field.add_enemy_at(field.enemy_config.row_for_kind(k),at+offsets[k])
			var enemy: ENEMY = entry.body
			if k == kinds[0]:
				entry.elite = true
				enemy.configure_event_elite(1.22,1.0)
			enemy.begin_windup(field.player.global_position)
			enemy.remaining = enemy.windup_length() * 0.24
			enemy.update_art()
			enemy.queue_redraw()
			bodies.append(enemy)
		var snapshot := bodies[0].windup_snapshot()
		await _shot("10-elite" if kinds[0] == 0 else "11-snow")
		_check(not snapshot.is_empty() and snapshot == bodies[0].windup_snapshot(), "warning preserves wind-up")
		if world.battle_accents:
			_check(world.battle_accents.visible, "elite marker")
		for enemy in bodies:
			enemy.interrupt_windup(enemy.attack_token,0.5)
			enemy.visible = false
			enemy.art.modulate.a = 0.0
		_sky(4.0,WEATHER.Kind.SNOW)


func _granary() -> void:
	var boss: BOSS = field.boss
	boss.preparation = 0.0
	for i in 55:
		boss.advance(STEP, field.player, field.hurt.bind(boss.body), field.burst)
	var before := boss.windup_snapshot()
	await _shot("11-granary")
	_check(world.granary != null and world.granary.bounds == field.player.movement_bounds, "granary framing")
	_check(boss.manor != null and boss.manor.action == "lord" and not before.is_empty()
		and before == boss.windup_snapshot(), "manor summon telegraph survives a visual refresh")


func _boss_dash() -> void:
	var boss: BOSS = field.boss
	boss.preparation = 0.0
	boss.aim = Vector2.DOWN
	boss.phase = BOSS.Phase.AIM_DASH
	boss.elapsed = 0.86
	boss.locked = true
	boss.queue_redraw()
	var before := boss.windup_snapshot()
	await _shot("12-dash")
	_check(not before.is_empty() and before == boss.windup_snapshot(),"original dash countdown")


func _boss() -> void:
	var boss: BOSS = field.boss
	boss.preparation = 0.0
	boss.aim = Vector2.DOWN
	boss.locked = true
	_sky(38.0, WEATHER.Kind.RAIN)
	boss.phase = BOSS.Phase.AIM_FAN
	boss.elapsed = 1.03
	boss.add_zone(boss.body.position+Vector2(-177,200),63,1.2,2.0)
	boss.zones[0].remaining = 2.35
	boss.queue_redraw()
	await _shot("13-fan")
	_quality(0)
	boss.fire()
	boss.recover()
	for shot in boss.shots:
		shot.point += shot.direction*102.0
	boss.queue_redraw()
	_check(boss.shots.size() == 5, "five actual fan shots")
	await _shot("14-live-low")
	_sky(2.0, WEATHER.Kind.CLEAR)
	var at: Vector2 = boss.body.position
	for i in 8:
		world.show_damage_feedback(at + Vector2.from_angle(i*TAU/8.0)*85.0, 8.0, 3.0)
	world.show_damage_feedback(at, 24.0, 3.0)
	boss.art.modulate.r = 2.0
	await _shot("15-hit-low")
	_check(world._hit_bursts == 2, "low detail hit admission")
	if world.battle_accents:
		_check(world.battle_accents._bursts.size() <= 2, "low budget")
		_check(world.attack_effects.find_children("*","CPUParticles3D",true,false).is_empty(),"no per-hit emitter")
		_check(world.battle_accents.multimesh.visible_instance_count >= 6, "boss and fan always visible")
	_quality(2)
	boss.sound.stop()
	boss.sound.stream = null


func _budget() -> void:
	if not world.battle_accents:
		return
	var bank := world.battle_accents
	var origin: Vector2 = field.player.position
	# Compare the exact previous implementation and the new batch in the
	# same viewport. Includes transform upload to the new batch, excludes HUD.
	world.clear_skill_fx()
	await process_frame
	for mode in [0,2]:
		_quality(mode)
		var count := 2 if mode == 0 else 8
		var density: float = ATLAS.QUALITY.current().decorative_density
		var old := PackedInt64Array()
		var new_cost := PackedInt64Array()
		for sample in 13:
			var start := Time.get_ticks_usec()
			for i in count:
				world._skill_burst(origin+Vector2(i*21,0),Color("#e9e3c2"),maxi(2,roundi(7.0*density)),0.48,0.14)
			old.append(Time.get_ticks_usec()-start)
			world.clear_skill_fx()
			start = Time.get_ticks_usec()
			for i in count:
				bank.burst(world.surface_at(origin+Vector2(i*21,0)),roundi(6*density))
			bank.begin_view(world.camera.global_basis,STEP)
			bank.end_view()
			new_cost.append(Time.get_ticks_usec()-start)
			_check(bank.multimesh.visible_instance_count == (4 if mode == 0 else 48), "bounded contact batch")
			bank.clear()
			await process_frame
		old.sort()
		new_cost.sort()
		print("CONTACT_CPU_US hits=",count," classic_median=",old[6]," hd_median=",new_cost[6],
				" emitter_nodes=",count," -> 0, pooled draws=1")


func _pressure() -> void:
	var bank := world.battle_accents
	var eye := world.camera.global_basis
	var origin: Vector2 = field.player.position
	var base := world.surface_at(origin)
	var event := {"skill_id":"sk_wash_bottle", "event":"cast", "from":origin}
	_quality(0)
	bank.cast(world,event)
	_check(bank._lights.is_empty(), "low detail omits reflections")
	bank.burst(base, 2)
	bank.burst(base + Vector3.RIGHT, 2)
	bank.cast(world, {"skill_id":"quality_contact_fx", "event":"touch", "target":origin,
			"state":{"attribute":"潮汐"}})
	_check(bank._bursts.size() == 2 and bank._bursts[0].colour == bank.PALETTE.main_color("潮汐")
			and bank._bursts[1].colour == bank.OCHRE and bank._lights.is_empty(),
			"only the damaged target inherits the skill colour without another emitter")
	bank.clear()
	_quality(2)
	seed(101)
	var expected := randi()
	seed(101)
	for i in 60:
		bank.burst(base, 6)
		bank.cast(world,event)
	_check(bank._bursts.size() == 1 and bank._lights.size() == 1, "same contact merges")
	_check(randi() == expected, "cosmetic fragments never advance gameplay randomness")
	bank.begin_view(eye,0.0)
	bank.end_view()
	_check(bank._bursts[0].age == 0.0 and bank._lights[0].age == 0.0, "pause retains phase")
	for i in 64:
		bank.burst(base+Vector3.RIGHT*i*0.32, 30)
		event.from = origin+Vector2.RIGHT*i*32
		bank.cast(world,event)
	_check(bank._bursts.size() == bank.MAX_BURSTS and bank._lights.size() == bank.MAX_LIGHTS, "bounded event lists")
	bank.begin_view(eye,STEP)
	for i in 64:
		bank.missile(base+Vector3.RIGHT*i*0.24, Vector2.DOWN,1.0)
	bank.end_view()
	_check(bank.multimesh.visible_instance_count == bank.MAX_QUADS, "saturated batch cap")
	if DisplayServer.get_name() != "headless":
		_check(bank.multimesh.get_instance_custom_data(63).r == bank.BOLT, "missile capacity takes priority")
	bank.begin_view(eye,0.2)
	bank.end_view()
	_check(not bank.visible and bank._lights.is_empty() and bank._bursts.is_empty(), "expired contacts released")


func _cache() -> void:
	ATLAS.clear()
	var grid := Vector2i(6,4)
	var held := ATLAS.sheet(SHEET,grid,0,0)
	_check(held == ATLAS.sheet(SHEET,grid,0,0), "same sheet, same material")
	_quality(0)
	var reduced := ATLAS.sheet(SHEET,grid,0,0)
	_check(held != reduced and not reduced.get_shader_parameter("detail"), "quality-specific material")
	_quality(2)
	for i in ATLAS.MAX_MATERIALS + 20:
		ATLAS.sheet(SHEET,grid,floori(i / 128.0),i % 128)
	_check(ATLAS._keys.size() == ATLAS.MAX_MATERIALS and ATLAS._bank[SHEET].size() == ATLAS.MAX_MATERIALS, "bounded atlas cache")
	_check(held != ATLAS.sheet(SHEET,grid,0,0) and held.get_shader_parameter("sheet") == SHEET, "eviction preserves visible cards")
	var sprite := Sprite3D.new()
	sprite.shaded = false
	sprite.texture = SHEET
	ATLAS.dress(sprite)
	sprite.region_enabled = true
	sprite.region_rect = Rect2(11, 7, 20, 23)
	ATLAS.dress(sprite, grid)
	_check(sprite.material_override.get_shader_parameter("cells") == grid, "partial shard retains full cell bounds")
	ATLAS.dress(sprite, Vector2i.ONE)
	_check(sprite.material_override.get_shader_parameter("cells") == Vector2i.ONE, "reuse resets single texture grid")
	var crop := AtlasTexture.new()
	crop.atlas = SHEET
	sprite.texture = crop
	ATLAS.dress(sprite)
	_check(sprite.material_override == null, "native crop after reuse")
	var authored := StandardMaterial3D.new()
	sprite.material_override = authored
	sprite.texture = SHEET
	ATLAS.dress(sprite)
	_check(sprite.material_override == authored, "authored materials preserved")
	sprite.free()


func _shot(label: String) -> void:
	field.update_camera(0.0)
	field.hd_view._process(0.0)
	world.attack_effects.process_mode = Node.PROCESS_MODE_DISABLED
	world.combo_effects.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	await process_frame
	shots += 1
	if not path.is_empty():
		await RenderingServer.frame_post_draw
		var image := world.get_viewport().get_texture().get_image()
		_check(image.save_png(path.path_join(label+".png")) == OK, "save " + label)


func _check(ok: bool, note: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error("HD2D COMBAT " + note)
	return ok
