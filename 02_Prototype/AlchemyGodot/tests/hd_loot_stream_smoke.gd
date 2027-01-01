extends SceneTree
## Exercises the actual 3D loot synchronizer at the production camera scale.
## Camera culling / card lifetime is tested independently of a graphics driver.
const WORLD := preload("res://scripts/hd_battle_world.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, cue: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("HD_LOOT_STREAM_FAIL ", cue)

func aim(camera: Camera3D, target: Vector2) -> void:
	var world_target := WORLD.world_at(target)
	camera.position = world_target + Vector3(0, 6.65, 3.84)
	camera.look_at(world_target)
	camera.force_update_transform()

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(1)
		return
	var field := (load("res://scenes/levels/greyford_01.tscn") as PackedScene).instantiate()
	field.field_seed = 77
	field.stage_active = false
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	await physics_frame
	var hero: Vector2 = field.player.position
	var far := hero + Vector2(1500.0, 0.0)
	# Avoid baking the ground renderer: only the real card synchronizer is required.
	var world := WORLD.new()
	world.landscape = WORLD.LANDSCAPE.new()
	world.add_child(world.landscape)
	world.add_child(world.attack_effects)
	world.field = field
	root.add_child(world)
	if DisplayServer.get_name() != "headless":
		WORLD._warmed_combat = false
		seed(1523)
		var expected := randi()
		seed(1523)
		world._prepare_combat_materials()
		expect(randi() == expected, "warming the loot and hit shaders must not advance gameplay RNG")
		var staging := world.get_node("CombatMaterialWarmup")
		for part in staging.get_children():
			expect(part is VisualInstance3D and part.layers == 0, "warmup is invisible to all cameras")
		await RenderingServer.frame_post_draw
		await process_frame
		world._prepare_combat_materials()
		expect(not world.has_node("CombatMaterialWarmup"), "one-shot warmup releases all temporary nodes")
	# Exercise the production HD magnet / bob split even with a dummy renderer.
	var original_view = field.hd_view
	var view := preload("res://scripts/hd_battle_view.gd").new()
	view.world_view = world
	field.hd_view = view
	var camera := Camera3D.new()
	camera.fov = 43.0
	camera.far = 60.0
	world.add_child(camera)
	world.camera = camera
	camera.current = true
	aim(camera, hero)
	await process_frame
	var edge_at_world := WORLD.world_at(hero) + Vector3.UP * 0.12
	for i in 1200:
		if not camera.is_position_in_frustum(edge_at_world):
			break
		edge_at_world.x += 0.02
	var edge := Vector2(edge_at_world.x, edge_at_world.z) / WORLD.UNITS_PER_PIXEL
	field.add_pickup(hero + Vector2(120.0, 0.0), 1)
	var xp: Dictionary = field.pickups[0]
	var far_drop: Dictionary = field.spawn_material_drop(far, "dew", 3, false)
	var edge_drop: Dictionary = field.spawn_material_drop(edge, "fire_powder", 1, false)
	world.update_actor_cards()
	var xp_id: int = xp.sprite.get_instance_id()
	var far_id: int = far_drop.sprite.get_instance_id()
	var edge_id: int = edge_drop.sprite.get_instance_id()
	expect(world.actor_cards.has(xp_id) and not world.actor_cards.has(far_id), "near XP is rendered but a distant drop has no 3D instance")
	expect(not camera.is_position_in_frustum(Vector3(edge_at_world.x, 0.12, edge_at_world.z))
		and world.actor_cards.has(edge_id), "an aura whose center just crosses the frame is conservatively retained")
	expect(far_drop.sprite.visible and far_drop.sprite.visibility_layer == WORLD.SOURCE_HIDDEN_LAYER
		and field.material_drops.size() == 2 and field.run_manager.ledger.total() == 0, "presentation culls without touching the actual item or reward ledger")
	if not world.actor_cards.has(xp_id):
		field.hd_view = original_view
		view.free()
		field.queue_free()
		world.queue_free()
		quit(1)
		return
	var xp_card: MeshInstance3D = world.actor_cards[xp_id]
	var xp_quad := xp_card.mesh as QuadMesh
	var motes: CPUParticles3D = xp_card.get_meta(&"loot_motes")
	expect(xp_quad and xp_quad.material.albedo_texture == xp.sprite.texture and is_instance_valid(motes) and motes.emitting
		and not xp.motes.emitting, "on-camera XP retains its glow and only the projected motes emit")
	expect(xp_quad.size.is_equal_approx(xp.sprite.texture.get_size() * xp.sprite.global_scale.abs() * WORLD.UNITS_PER_PIXEL)
		and xp_quad.material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
		and xp_quad.material.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
		and xp_quad.material.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR,
		"XP preserves projected diameter, alpha, shading and sampling")
	expect(xp_quad == world._loot_mesh(xp.sprite) and xp_quad != world._loot_mesh(far_drop.sprite),
		"equal artwork shares a mesh, materials never borrow the XP icon")
	var large := far_drop.sprite.duplicate() as Sprite2D
	large.scale *= 1.8
	var base_size: Vector2 = world._loot_mesh(far_drop.sprite).size
	var big := world._loot_mesh(large)
	expect(big.size.is_equal_approx(base_size * 1.8) and world._loot_mesh(far_drop.sprite).size == base_size,
		"large victory rewards do not resize ordinary drops")
	large.free()
	field._update_loot(.11)
	world.update_actor_cards()
	var ground_y := world.surface_at(xp.sprite.position).y
	expect(world.actor_cards[xp_id] == xp_card and is_equal_approx(xp_card.position.y,
		ground_y + 0.07 + (5.0 + 2.5 * sin(field.run_time * 7.0) + float(xp.get("height", 0.0))) * WORLD.UNITS_PER_PIXEL),
		"glow card is stable and its height still follows the authored bob")

	aim(camera, far)
	world.update_actor_cards()
	expect(world.actor_cards.has(far_id) and not world.actor_cards.has(xp_id) and not motes.emitting
		and not xp_card.visible and world._loot_card_pool.has(xp_card), "leaving frame sleeps old motes and exposes the distant item immediately")
	aim(camera, hero)
	world.update_actor_cards()
	expect(world.actor_cards.has(xp_id) and not world.actor_cards.has(far_id)
		and world._loot_card_pool.size() <= WORLD.LOOT_CARD_POOL_LIMIT, "camera return reuses cards without growing the cache")
	expect(xp.sprite.position == hero + Vector2(120.0, 0.0) and far_drop.sprite.position == far
		and field.xp == 0, "camera changes never initiate gameplay pickup")

	# Empty collection radius avoids geometry-dependent scene collisions and confirms
	# that a presentation cull cannot prevent the original direct claim.
	xp["magnet_speed"] = 245.0
	xp.height = 19.0
	edge_drop["magnet_speed"] = 245.0
	edge_drop.height = 19.0
	field.player.position = far
	field._update_loot(1.0 / 60.0)
	world.update_actor_cards()
	for released: Dictionary in [xp, edge_drop]:
		expect(not released.has("magnet_speed") and released.height == 0.0,
			"out-of-range moving drops release instead of remaining suspended")
	expect(field.run_manager.ledger.count("dew") == 3 and not field.material_drops.has(far_drop)
		and not world.actor_cards.has(far_id), "even a culled drop grants its exact reward when reached")

	aim(camera, hero)
	var origin := hero + Vector2(-165.0, 0.0)
	field.player.position = hero
	field.spawn_event_reward(origin, origin + Vector2(20.0, 0.0), "magic_shard", 0.18, 0.50, 58.0)
	var flight: Dictionary = field.material_drops.back()
	var flight_id: int = flight.sprite.get_instance_id()
	world.update_actor_cards()
	expect(not world.actor_cards.has(flight_id) and not flight.sprite.visible, "fountain's original pending delay creates no premature card")
	field._update_loot(0.30)
	world.update_actor_cards()
	expect(world.actor_cards.has(flight_id) and flight.height > 0 and flight.has("landing"), "fountain is mounted in-flight with its original height")
	field._update_loot(.45)
	world.update_actor_cards()
	expect(world.actor_cards.has(flight_id) and not flight.has("landing") and field.run_manager.ledger.count("magic_shard") == 0,
		"fountain landing stays visible and does not silently claim")

	# Large piles exercise the padded search as well as the rendering split.
	var initial_coins: int = field.coins
	for i in 80:
		field.add_pickup(far, 0)
		field.spawn_material_drop(far, "dew", 1, false)
	# Validate both paths against the original six-plane test, including
	# a camera cut away from the player while all loot stays in place.
	for focus: Vector2 in [hero, far, hero]:
		aim(camera, focus)
		world.update_actor_cards()
		var planes := camera.get_frustum()
		var exact := true
		for i in field.pickups.size():
			var item: Dictionary = field.pickups[i]
			var at := world.surface_at(item.sprite.position)
			at.y += (5.0 + 2.5 * sin(field.run_time * 7.0 + i) + float(item.get("height", 0.0))) * WORLD.UNITS_PER_PIXEL + 0.07
			var visible := true
			for plane in planes:
				if plane.distance_to(at) > WORLD.LOOT_FRUSTUM_MARGIN:
					visible = false
					break
			if world.actor_cards.has(item.sprite.get_instance_id()) != visible:
				exact = false
		expect(exact, "large pile agrees with the full frustum after moving the camera")
	var remote_drop: Dictionary = field.pickups.back()
	remote_drop.magnet_speed = 245.0
	remote_drop.height = 19.0
	field.spawn_event_reward(far, hero, "magic_shard", 0.1, 0.3, 48.0)
	var inbound: Dictionary = field.material_drops.back()
	field._update_loot(.2)
	expect(not remote_drop.has("magnet_speed") and remote_drop.height == 0.0,
		"piles still release distant magnets")
	expect(inbound.height > 0.0 and inbound.has("landing"), "a distant flight keeps moving")
	field._update_loot(.3)
	expect(not inbound.has("landing") and field.run_manager.ledger.count("magic_shard") == 0,
		"a returning flight cannot be claimed on landing")
	# Mimic suspension and restoration in one tick, keeping the list size.
	field.pickups.pop_front().sprite.queue_free()
	field.add_pickup(hero, 0)
	field._update_loot(.016)
	expect(field.coins == initial_coins + 1 and field.run_manager.ledger.count("magic_shard") == 1,
		"same-size replacement and a previous landing are both claimed immediately")
	field._update_loot(.016)
	field.add_pickup(hero, 0)
	field._update_loot(.016)
	expect(field.coins == initial_coins + 2, "new appends receive an immediate magnet check")
	field.player.position = far
	field._update_loot(.016)
	expect(field.coins == initial_coins + 82 and field.run_manager.ledger.count("dew") == 83,
		"a sudden change of position wakes every reachable item once")
	field.hd_view = original_view
	view.free()
	field.queue_free()
	world.queue_free()
	await process_frame
	print("HD_LOOT_STREAM checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))
