extends SceneTree
## Run with --fixed-fps 30. Sample actual stage playbacks at matching combat times.
const CAT := preload("res://scripts/skills/quality_skill_catalog.gd")
const FLOAT_TEXT := preload("res://scripts/fx/combat_float_text.gd")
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
var hit_frames := false
var dense_frames := false
var damage_labels: Array[Node] = []
var verified := 0
var attacking := 0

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
	change_scene_to_file("res://scenes/skill_test_stage.tscn")
	await scene_changed
	stage = current_scene
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage._build_panel.hide()
	layer = stage.hd_view.world_view.attack_effects if is_instance_valid(stage.hd_view) else stage.effects
	_check_ring_reuse(Node2D.new())
	_check_ring_reuse(Node3D.new())
	layer.child_entered_tree.connect(record)
	var ids := CAT.ids()
	ids.append("magic_bolt")
	for id in ids:
		if only.is_empty() or id in only:
			await shoot(id)
	if samples == 0:
		errors += 1
	print("SKILL_ART cases=", samples, " failures=", errors, " damage_skills=", attacking, " verified_labels=", verified)
	stage.queue_free()
	await process_frame
	await process_frame
	quit(1 if errors else 0)

func _check_ring_reuse(parent: Node) -> void:
	const PAINTER := preload("res://scripts/fx/distillery_paint.gd")
	root.add_child(parent)
	var cast := {"age":.16,"progress":.25,"number":2,"form":"ring","pos":Vector2.ZERO,"radius":44.0}
	var info := {"event":"distill","state":cast}
	if parent is Node3D: PAINTER.start_world(parent,info)
	else: PAINTER.start_canvas(parent,info)
	var host_node = parent.get_child(0)
	var ring = host_node.get_node_or_null("FireRibbon")
	if ring==null or not ring.visible or ring.mesh.get_surface_count()!=1:
		printerr("MISSING_RING ",parent.get_class())
		errors += 1
	cast.finished = true
	host_node.paint.sample(STEP)
	info = {"event":"distill_hit","number":1}
	if parent is Node3D: PAINTER.start_world(parent,info)
	else: PAINTER.start_canvas(parent,info)
	if parent.get_child_count()!=1 or not host_node.visible or (ring!=null and ring.visible):
		printerr("STALE_RING ",parent.get_class())
		errors += 1
	parent.free()


func record(node: Node) -> void:
	var id := str(node.get_meta("skill_id",""))
	var event := str(node.get_meta("event",""))
	if id == host or (host == "magic_bolt" and id == "quality_contact_fx" and event == "bolt_flight"):
		seen[event] = true
		actors.append(weakref(node))

# Launching an empty host is not a visual pass. Check for a live frame of
# textured art in the host subtree, independent of generic hit feedback.
func textured(node: Node) -> bool:
	if node is MeshInstance3D or node is MeshInstance2D:
		if node.is_visible_in_tree() and node.mesh != null and node.mesh.get_surface_count() > 0:
			return true
	if node is Sprite3D or node is Sprite2D:
		if node.is_visible_in_tree() and node.texture != null and node.modulate.a > 0.01:
			return true
	for child in node.get_children():
		if textured(child):
			return true
	return false

func shoot(id: String) -> void:
	# Keep the comparison captures under identical skies. Leave weather
	# transitions enabled during the ordinary full-suite rendering pass.
	if not folder.is_empty() and is_instance_valid(stage.hd_view):
		stage.hd_view.world_view.weather.elapsed = 0.0
	host = id
	seed(4276 + CAT.recipe_index(id))
	seen.clear()
	actors.clear()
	painted = false
	var bolt := id == "magic_bolt"
	stage.test_dummy_count = 3
	if not stage.configure_quality_test([] if bolt else [id], []):
		errors += 1
		return
	stage.test_basic_attack = bolt
	stage.until_attack = 0.0
	stage.player.hurt_time = 0.0
	stage.player.hurt_expression_time = 0.0
	stage.player.art.modulate = Color.WHITE
	stage.player.direction = Vector2.RIGHT
	stage.hp = 25.0 if CAT.family(id) == "aether" else stage.max_health()
	var start: Vector2 = stage.player.position
	var number := CAT.number(id)
	var armor := number >= 141 and number <= 150
	if number==186:
		stage.enemies[0].body.position = start + Vector2(50,0)
	if armor:
		# Shards use real guard contacts. Keep the enemies near the player
		# and account for the reflected labels on the actual damage frame.
		stage._pressure_demo_left = 0.0
		if number == 148: stage.hp = 19.0
		for i in 3:
			stage.enemies[i].body.position = start + [Vector2(51,0),Vector2(5,-48),Vector2(112,32)][i]
	# A target aiming down the middle of a hollow ring or a split lane
	# should miss. Place a second dummy in the damaging part of the shape.
	if number in [44,54,63,84]:
		var gap: float = {44:33,54:60,63:68,84:78}[number]
		stage.enemies[0].body.position = start + Vector2(95,0)
		stage.enemies[1].body.position = start + Vector2(95,gap)
		stage.enemies[2].body.position = start + Vector2(95,-gap)
	for e in stage.enemies:
		e.hp = 1200.0
		e.max_hp = 1200.0
	await process_frame
	var moving := number in [26, 35, 67, 86, 96, 109, 118, 125, 139, 155, 159, 166, 170, 179] or number >= 191
	var duration := 90 if hit_frames else 45
	var hits_at: Array[int] = []
	for frame in range(1, duration + 1):
		var hits_before: int = stage.build_hits
		var labels: Array = stage.hd_view.world_view.damage_numbers if is_instance_valid(stage.hd_view) else stage._combat_popups
		var count_before := labels.size()
		damage_labels.clear()
		stage.player.walk_from = stage.player.position
		stage.player.walked_this_frame = moving and frame < 20
		if stage.player.walked_this_frame:
			stage.player.position = start + Vector2(frame * 2.1, sin(frame * 0.3) * 19.0)
		if number in [26, 139]:
			stage.player.position = start + Vector2(mini(frame, 19) * 5.0, 0)
		if number == 39:
			stage.player.walked_this_frame = frame > 23 and frame <= 39
			stage.player.position = start + Vector2(clampi(frame-23,0,16)*5.0,0)
		if number == 80 and frame == 10:
			# Prime the existing attack ledger without adding a second skill.
			for e in stage.enemies:
				e._hit_counter = int(e.get("_hit_counter", 0)) + 1
		# Player physics is disabled during captures. Restore the 0.1 s flash
		# here instead of leaving the hero red for all subsequent frames.
		if stage.player.hurt_time>0.0:
			stage.player.hurt_time = maxf(0.0,stage.player.hurt_time-STEP)
			stage.player.hurt_expression_time = maxf(0.0,stage.player.hurt_expression_time-STEP)
			if stage.player.hurt_time<=0.0:
				stage.player.art.modulate = Color.WHITE
				stage.player.hurt_expression_time = 0.0
				stage.player._update_art()
		stage._physics_process(STEP)
		if armor and (frame == 30 or (frame == 51 and number in [143,145,149,150])):
			stage.hurt(8.0 if number == 145 and frame == 30 else 18.0,Vector2.ZERO,stage.enemies[0].body)
		# Check before the next draw or tween. Damage can be split across targets
		# or tick repeatedly on the same actor, so count each receipt individually.
		var hits: int = stage.build_hits - hits_before
		# Label nodes are prewarmed. Acquisition appends to the live list.
		for i in range(count_before, labels.size()):
			if labels[i].get_meta(&"combat_text_tier", FLOAT_TEXT.Tier.STATUS) != FLOAT_TEXT.Tier.STATUS:
				damage_labels.append(labels[i])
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
		if folder.is_empty() and painted and frame >= (52 if armor and hit_frames else 10) and (not hit_frames or not hits_at.is_empty() or (not bolt and CAT.TABLE.by_id[id].primary != "damage")):
			break
		if not folder.is_empty() and (dense_frames or (frame % 2 == 1 if frame <= 36 else frame % 3 == 1)):
			await RenderingServer.frame_post_draw
			var pic := root.get_texture().get_image()
			var up := 254 if number==40 else 207
			var area := Rect2i(pic.get_width()/2 - 260, pic.get_height()/2 - up, 728, 384)
			if pic.get_region(area).save_jpg(folder.path_join("%s-%03d.jpg" % [id, frame]),0.94) != OK:
				errors += 1
	var damaging: bool = number==186 or armor or bolt or CAT.TABLE.by_id[id].primary == "damage"
	if hit_frames and damaging == hits_at.is_empty():
		printerr("HIT_SYNC_FAIL unexpected damage state ", id)
		errors += 1
	if seen.is_empty() or not painted:
		printerr("NO_HOST_VISUAL ",id)
		errors += 1
	if not hits_at.is_empty():
		attacking += 1
	print("ART ",id," ",seen.keys()," hits=",stage.build_hits," labels_at=",hits_at)
	samples += 1
