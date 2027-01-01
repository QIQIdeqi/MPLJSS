extends SceneTree
## Exercise the shipped field, actor, marker, screen projection and real terrain mesh.
const CHUNK := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const ART := preload("res://scripts/expedition_rebuild/scenery_v5.gd")
var failed := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var field = load("res://scenes/levels/greyford_wilds.tscn").instantiate()
	field.field_seed = 26
	root.add_child(field)
	current_scene = field
	await process_frame
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	field.world_events.view.set_process(false)
	if not is_instance_valid(field.hd_view):
		field.hd_view = field.HD_BATTLE.new()
		field.add_child(field.hd_view)
		field.hd_view.attach(field)
	field.hd_view.set_process(false)
	var world = field.hd_view.world_view
	var key := Vector2i(-3,1)
	while key.x > -96 and CHUNK.biome_at(field.terrain_seed,key) != "fishbone":
		key.x -= 1
	var chunk: Dictionary = field._load_chunk(key)
	if not field._chunk_art.has(key):
		field._chunk_art[key] = ART.build_chunk(world,chunk,world.UNITS_PER_PIXEL)
	var heights: PackedFloat32Array = chunk.grid.get("height_px",PackedFloat32Array())
	check(not heights.is_empty(),"production rolling terrain has heights")
	var point := Vector2.INF
	for i in heights.size():
		if heights[i] < 32.0 or heights[i] > 52.0 or not chunk.grid.open[i]:
			continue
		var cell := Vector2(i%chunk.grid.size.x,floori(float(i)/chunk.grid.size.x))
		var candidate: Vector2 = chunk.grid.origin + (cell+Vector2.ONE*.5)*chunk.grid.cell_size
		if field.lab_can_walk(candidate,92.0) and cell.distance_to(Vector2(chunk.grid.size)*.5) < 33.0:
			point = candidate
			break
	if not point.is_finite():
		push_error("no walkable sloping point")
		quit(1)
		return
	field.player.position = point
	var enemy = field.add_enemy_at(field.enemy_config.row_for_kind(0),point+Vector2.LEFT*55.0).body
	enemy.begin_windup(field.player.global_position)
	enemy.remaining = enemy.windup_length()*0.24
	enemy.update_art()
	enemy.queue_redraw()
	field.hd_view._process(0)
	var foot: Vector3 = world.world_at(point) + Vector3.UP*field.surface_height_px(point)*world.UNITS_PER_PIXEL
	var hero := world.actor_cards[field.player.art.get_instance_id()] as Sprite3D
	var foe := world.actor_cards[enemy.art.get_instance_id()] as Sprite3D
	check(foe.position.is_equal_approx(world.surface_at(enemy.position)) and not enemy.windup_snapshot().is_empty(),"enemy winds up on slope")
	check(hero.position.is_equal_approx(foot),"actor foot follows slope")
	var point_drop := field.spawn_material_drop(point, "dew", 1, false) as Dictionary
	var point_id: int = point_drop.sprite.get_instance_id()
	world.update_actor_cards()
	var drop_card = world.actor_cards[point_id]
	check(drop_card.sampled_at == point and is_equal_approx(drop_card.ground_y, foot.y),
		"stationary loot caches its actual terrain sample")
	point_drop.sprite.position = point + Vector2(33, 11)
	world.update_actor_cards()
	check(drop_card.sampled_at == point_drop.sprite.position and
		is_equal_approx(drop_card.ground_y, world.surface_at(point_drop.sprite.position).y),
		"moving loot resamples the slope")
	drop_card.ground_y = -70.0
	field.surface_revision += 1
	world.update_actor_cards()
	check(drop_card.revision == field.surface_revision and
		is_equal_approx(drop_card.ground_y, world.surface_at(point_drop.sprite.position).y),
		"a changed terrain revision invalidates a stale height at the same point")
	check(world.battle_focus.is_equal_approx(foot + Vector3.UP*.39),"camera target follows actor")
	check(world.screen_at(point).distance_to(world.camera.unproject_position(foot)) < .02,"HUD anchor matches elevated world")
	var ground = field._chunk_art[key].get_node("ContinuousWalkMaskGround")
	check(not world.ground_effect_overlay.visible and ground.has_node("SurfaceEffects") and
		ground.get_node("SurfaceEffects").mesh == ground.mesh,"effects reuse visible ground")
	var state := {"pos":point}
	world._track_projectile(state,Color.RED)
	state.pos = point+Vector2.RIGHT*50
	world._update_tracked_fx(.01)
	check(world.tracked_projectiles.back().node.position.is_equal_approx(world.surface_at(state.pos)+Vector3.UP*.34),"projectile tracks local ground")
	var rings: Array[Dictionary] = [{"center":point,"radius":116.0,"color":Color.GOLD,"fill_alpha":0.15}]
	if not world.event_ground_overlay:
		var ink := Node2D.new()
		field.add_child(ink)
		field.hd_view.set_event_ground_layer(ink,true)
	world.set_event_ground_visible(true)
	world.update_view(0.0)
	check(ground.has_node("SurfaceHints") and not world.event_ground_overlay.visible,"world event hints reuse terrain depth")
	world.set_event_ground_rings(rings)
	var aabb: AABB = world.event_ring_mesh.get_aabb()
	check(aabb.size.y>.02 and aabb.position.y<foot.y+.013 and aabb.end.y>foot.y,"range ring spans actual slope")
	if DisplayServer.get_name()!="headless":
		field.get_node("Interface").hide()
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		check(world.event_ring_geometry.is_visible_in_tree(),"ring remains visible on rendered frame")
		check(root.get_texture().get_image().save_png("res://.godot/wilds_surface_projection.png")==OK,"render capture")
	print("WILDS_SURFACE_PROJECTION ",checks-failed,"/",checks," key=",key," foot=",foot," range=",aabb)
	field.queue_free()
	await process_frame
	await process_frame
	quit(1 if failed else 0)
