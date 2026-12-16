extends SceneTree
## Run with --fixed-fps 30. Sample actual stage playbacks at matching combat times.
const CAT := preload("res://scripts/skills/quality_skill_catalog.gd")
const FLOAT_TEXT := preload("res://scripts/fx/combat_float_text.gd")
const V2 := preload("res://scripts/v2_skill_fx.gd")
const EXPANSION := preload("res://scripts/skill_expansion_fx.gd")
const STEP := 1.0 / 30.0
var stage
var folder := ""
var only := PackedStringArray()
var samples := 0
var errors := 0
var layer
var seen := {}
var painted := false
var actors: Array[WeakRef] = []
var host := ""
var strip_count := 0
var hit_frames := false
var dense_frames := false
var damage_labels: Array[Node] = []
var verified := 0
var attacking := 0
var growth_impacts := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	hit_frames = OS.get_cmdline_user_args().has("--verify-hits")
	dense_frames = OS.get_cmdline_user_args().has("--every-frame")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			folder = arg.trim_prefix("--capture-dir=")
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
	if not OS.get_cmdline_user_args().has("--migration-test") or (not folder.is_empty() and (DisplayServer.get_name() == "headless" or DirAccess.make_dir_recursive_absolute(folder) != OK)):
		quit(2)
		return
	seed(12014)
	change_scene_to_file("res://scenes/menu.tscn")
	await scene_changed
	current_scene.get_node("Actions/SkillTest").pressed.emit()
	await scene_changed
	stage = current_scene
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage._panel.hide()
	stage._build_panel.hide()
	layer = stage.hd_view.world_view.attack_effects if is_instance_valid(stage.hd_view) else stage.effects
	layer.child_entered_tree.connect(record)
	var ids := CAT.ids()
	ids.append("magic_bolt")
	for id in ids:
		if only.is_empty() or id in only:
			await shoot(id)
	if samples == 0:
		errors += 1
	if hit_frames and (only.is_empty() or "sk_sandcrystal_die" in only):
		await check_die_reversal()
	print("SKILL_ART cases=", samples, " failures=", errors, " damage_skills=", attacking, " verified_labels=", verified)
	quit(1 if errors else 0)

func record(node: Node) -> void:
	if (node is Label3D or node is Label) \
			and node.get_meta(&"combat_text_tier", FLOAT_TEXT.Tier.STATUS) != FLOAT_TEXT.Tier.STATUS:
		damage_labels.append(node)
		return
	var id := str(node.get_meta("skill_id",""))
	var event := str(node.get_meta("event",""))
	# A supplemental canvas layer is not a second native impact or cast.
	if node is V2.CanvasMotion:
		id = node.art.id
		event = node.art.event_name
	elif node is EXPANSION.FallbackEffect:
		id = node.info.skill_id
		event = node.info.get("event", "cast")
	if id == host or (host == "magic_bolt" and id == "quality_contact_fx"):
		if id == "sk_fire_oil" and event == "zone_start":
			strip_count += 1
		if id == "sk_crystal_growth" and event == "impact":
			growth_impacts += 1
		seen[event] = true
		actors.append(weakref(node))

# Launching an empty host is not a visual pass. Check for a live frame of
# textured art in the host subtree, independent of generic hit feedback.
func textured(node: Node) -> bool:
	if node is Sprite3D or node is Sprite2D:
		if node.is_visible_in_tree() and node.texture != null and node.modulate.a > 0.01:
			return true
	for child in node.get_children():
		if textured(child):
			return true
	return false

func shoot(id: String) -> void:
	host = id
	strip_count = 0
	seed(4276 + CAT.recipe_index(id))
	seen.clear()
	actors.clear()
	painted = false
	growth_impacts = 0
	var bolt := id == "magic_bolt"
	stage.test_dummy_count = 3
	if not stage.configure_quality_test([] if bolt else [id], []):
		errors += 1
		return
	stage.test_basic_attack = bolt
	stage.until_attack = 0.0
	stage.player.direction = Vector2.RIGHT
	stage.hp = 25.0 if CAT.family(id) == "aether" else stage.max_health()
	var start: Vector2 = stage.player.position
	var loc := [Vector2(114,0),Vector2(168,-48),Vector2(181,43)]
	match id:
		"sk_fire_oil": loc = [Vector2(37,0), Vector2(123,39), Vector2(207,23)]
		"sk_roasting_sieve": loc = [Vector2(92,48),Vector2(176,-58),Vector2(262,26)]
		"sk_flow_baffle", "sk_ember_flail", "sk_wind_flask", "sk_tuning_fork", "sk_mercury_ring":
			loc = [Vector2(56,0), Vector2(91,38), Vector2(94,-41)]
		"sk_rift_wedge": loc = [Vector2(92,0), Vector2(104,-42), Vector2(168,0)]
		"sk_furnace_lens", "sk_sandcrystal_die", "sk_carbon_paper":
			loc = [Vector2(92,0), Vector2(148,0), Vector2(208,0)]
		"sk_siphon_tube": loc = [Vector2(115,58),Vector2(120,-65),Vector2(222,-25)]
		"sk_dual_chamber_needle": loc = [Vector2(76,18),Vector2(151,-29),Vector2(227,0)]
	for i in 3:
		var e: Dictionary = stage.enemies[i]
		e.body.position = start + loc[i]
		e.anchored = false
		e.hp = 1200.0
		e.max_hp = 1200.0
	await process_frame
	var moving := id in ["sk_feather_draught","sk_dew_tonic","sk_fire_oil"]
	var duration := 36
	if moving or id in ["sk_pulse_bandage","sk_renewal_flask","sk_thunder_salt","sk_corrosive_flask","sk_mist_flask"]:
		duration = 81 if id != "sk_thunder_salt" else 108
	elif id in ["sk_geode_jaws","sk_gravity_stone","sk_frost_powder","sk_dual_chamber_needle","sk_ember_flail","sk_cinder_moths","sk_mica_armor","sk_vital_scales","sk_wraith_whale"]:
		duration = 54
	var dash := id in ["sk_return_wind_powder","sk_wind_boots"]
	if hit_frames:
		# Include the second salt cast, the complete three-needle sequence and
		# late pool ticks. Never infer damage from a projectile touching a dummy.
		duration = 150 if id == "sk_soul_needle" else maxi(duration, 90)
	var hits_at: Array[int] = []
	var offset := 0.0
	for frame in range(1, duration + 1):
		var hits_before: int = stage.build_hits
		damage_labels.clear()
		stage.player.walk_from = stage.player.position
		stage.player.walked_this_frame = moving
		if id == "sk_fire_oil":
			var step := minf(frame,58.0)
			stage.player.position = start + Vector2(step * 5.0, sin(step * .064) * 38.0)
		elif moving:
			stage.player.position.x += 1.8
		if dash and frame <= 14:
			var wind := id == "sk_return_wind_powder"
			var begin := start + Vector2.RIGHT * 64.0 if wind else start
			if frame == 1 and wind:
				stage.skill_mobility.choose_dodge(start,Vector2.RIGHT,true,64.0)
				stage.skill_mobility._on_dodge_motion(start,begin,false)
				stage.skill_mobility.on_dodge_finished(begin,Vector2.RIGHT)
			if frame == 1 + (6 if wind else 0):
				offset = 64.0 * stage.skill_mobility.choose_dodge(begin,Vector2.RIGHT,not wind,64.0)
			var run := frame - (6 if wind else 0)
			if run > 0 and run <= 8:
				stage.player.position = begin + Vector2.RIGHT * offset * run / 8.0
				stage.skill_mobility._on_dodge_motion(begin,stage.player.position,false)
				if run == 8:
					stage.skill_mobility.on_dodge_finished(stage.player.position,Vector2.RIGHT)
		if id == "sk_mica_armor" and frame in [16,28,40]:
			stage.test_skills().absorb_mica(12.0, stage.player.position)
		stage._physics_process(STEP)
		# Check before the next draw or tween. Damage can be split across targets
		# or tick repeatedly on the same actor, so count each receipt individually.
		var hits: int = stage.build_hits - hits_before
		if hits != damage_labels.size():
			printerr("HIT_SYNC_FAIL ", id, " frame=", frame, " hits=", hits, " labels=", damage_labels.size())
			errors += 1
		for label in damage_labels:
			if not label.is_visible_in_tree() or label.modulate.a < 0.99 or label.scale.x <= 0.0:
				printerr("HIT_SYNC_FAIL invisible ", id, " frame=", frame)
				errors += 1
			hits_at.append(frame)
			verified += 1
		await process_frame
		if not painted:
			for ref in actors:
				var item = ref.get_ref()
				if is_instance_valid(item) and textured(item):
					painted = true
					break
		if not folder.is_empty() and (dense_frames or (frame % 2 == 1 if frame <= 36 else frame % 3 == 1)):
			await RenderingServer.frame_post_draw
			var pic := root.get_texture().get_image()
			var area := Rect2i(pic.get_width()/2 - 260, pic.get_height()/2 - 207, 728, 384)
			if pic.get_region(area).save_jpg(folder.path_join("%s-%03d.jpg" % [id, frame]),0.94) != OK:
				errors += 1
	if id == "sk_fire_oil" and strip_count != 1:
		printerr("OIL_STRIP_FAIL expected one continuous shadow, found ",strip_count)
		errors += 1
	if id == "sk_crystal_growth" and growth_impacts != int(CAT.TUNING[id].count):
		printerr("GROWTH_IMPACTS_FAIL ", growth_impacts)
		errors += 1
	if id == "sk_dual_chamber_needle" and (hits_at.size() != 4 or float(stage.hp) < 35.0):
		printerr("NEEDLE_RETURN_FAIL expected one direct hit, three return labels and healing, got ", hits_at, " hp=", stage.hp)
		errors += 1
	var damaging := bolt or float(CAT.TUNING[id].get("base_damage", 0.0)) > 0.0
	if hit_frames and damaging != (not hits_at.is_empty()):
		printerr("HIT_SYNC_FAIL unexpected damage state ", id)
		errors += 1
	if seen.is_empty() or not painted:
		printerr("NO_HOST_VISUAL ",id)
		errors += 1
	if not hits_at.is_empty():
		attacking += 1
	print("ART ",id," ",seen.keys()," hits=",stage.build_hits," labels_at=",hits_at)
	samples += 1

# One dummy per tile, including a repeated landing on the far tile at the
# start of the return. Check the sampled face centre against the victim,
# independently of the forward edge used by the movement simulation.
func check_die_reversal() -> void:
	host = "sk_sandcrystal_die"
	if not stage.configure_quality_test([host], [{"host":host,"rune":"reversal","level":1,"slot":0}]):
		errors += 1
		return
	stage.test_basic_attack = false
	var start: Vector2 = stage.player.position
	for i in 3:
		var enemy: Dictionary = stage.enemies[i]
		enemy.body.position = start + Vector2.RIGHT * (32.0 + i * 64.0)
		enemy.hp = 1200.0
		enemy.max_hp = 1200.0
	await process_frame
	var sequence := [0, 1, 2, 2, 1, 0]
	var frames: Array[int] = []
	for frame in range(1, 85):
		var previous: int = stage.build_hits
		damage_labels.clear()
		stage._physics_process(STEP * 0.5)
		var contacts: int = stage.build_hits - previous
		if contacts > 0:
			var roll := {}
			for state: Dictionary in stage.test_skills().active:
				if state.get("id") == host:
					roll = state.get("roll", {})
					break
			if (contacts != 1 or damage_labels.size() != 1 or frames.size() >= sequence.size()
					or roll.is_empty() or roll.landed != frames.size() + 1
					or not roll.last.is_equal_approx(stage.enemies[sequence[frames.size()]].body.position)):
				printerr("DIE_CONTACT_FAIL frame=", frame, " contacts=", contacts, " roll=", roll)
				errors += 1
			frames.append(frame)
		await process_frame
	if frames.size() != sequence.size():
		errors += 1
		printerr("DIE_CONTACT_FAIL missing contacts ", frames)
	print("DIE_REVERSAL frames_at_60Hz=", frames)
