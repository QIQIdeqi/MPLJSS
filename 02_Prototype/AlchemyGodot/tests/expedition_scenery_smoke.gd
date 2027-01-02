extends SceneTree
## Tests the real Godot topology renderer without creating combat or modifying a profile.
const SCENERY := preload("res://scripts/expedition_lab/scenery.gd")
const TOPOLOGY := preload("res://scripts/expedition_lab/topology.gd")
const UNIT := 0.01
var _checks := 0
var _failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var before := {}
	for seed in [26, 27, 28, 26]:
		var layout := TOPOLOGY.generate(seed)
		SCENERY.build(world, layout, UNIT)
		var scenery := world.get_node("ExpeditionScenery") as Node3D
		_check(world.find_children("ExpeditionScenery", "Node3D", false, false).size() == 1, "replace previous visual layer")
		var p := scenery.find_children("Area_*", "MeshInstance3D", true, false)
		_check(p.size() == layout.areas.size(), "we render every real walkable area")
		var n := scenery.find_children("Road_*", "MeshInstance3D", true, false)
		_check(n.size() == layout.roads.size(), "we render one core per connection, including bridges")
		var d := scenery.find_children("Door_*", "Node3D", true, false)
		_check(d.size() == layout.gates.size() and scenery.find_children("*", "CollisionObject3D", true, false).is_empty(), "stable visual doors, no hidden movement rules")
		for gate: Dictionary in layout.gates:
			var scene_door := scenery.get_node("Door_" + gate.id) as Node3D
			_check(Vector2(scene_door.position.x, scene_door.position.z).is_equal_approx(gate.position * UNIT), "door visual agrees with navigation")
			_check(scene_door.get_child_count() >= 5, "visible gate has frame and seal")
		var banks := scenery.find_children("TrailBank*", "MeshInstance3D", true, false)
		var blocked_mouth := false
		for bank: MeshInstance3D in banks:
			var b := bank.get_aabb()
			var floor_collision := Rect2(Vector2(b.position.x, b.position.z) / UNIT, Vector2(b.size.x, b.size.z) / UNIT)
			for road: Dictionary in layout.roads:
				var route: Rect2 = road.rect
				blocked_mouth = blocked_mouth or route.intersects(floor_collision)
		_check(banks.size() >= 30 and not blocked_mouth, "low banks define walkable edges without blocking any road")
		_check(scenery.find_children("Gable*","MeshInstance3D",true,false).size() == 2
			and scenery.find_children("SplitSpire*","MeshInstance3D",true,false).size() == 2, "boss door silhouettes differ before colors")
		var rocks := scenery.find_children("InteriorCover*", "MeshInstance3D", true, false)
		_check(rocks.size() == layout.obstacles.size(), "cover shapes mirror blocking rectangles")
		_check(scenery.find_children("TrampledArena*", "MeshInstance3D", true, false).size() == layout.elites.size(), "elite grounds complete")
		_check(scenery.find_children("BridgeRail*", "MeshInstance3D", true, false).size() >= 2, "causeway is visibly a bridge")
		var model := {}
		for anchor: Node3D in scenery.find_children("Voxel_*", "Node3D", true, false):
			var piece := anchor.get_child(0) as MeshInstance3D
			_check(piece.mesh.has_meta(&"solid_cells"), "solid model " + str(anchor.name))
			model[anchor.name] = anchor.position
		_check(model.size() >= 34 and scenery.find_children("*", "Sprite3D", true, false).is_empty(),
				"expedition uses real, repeatable 3D props")
		if before.has(seed):
			_check(before[seed] == model, "same seed reproduces visual coordinates")
		before[seed] = model
		if "--scenery-capture" in OS.get_cmdline_user_args() and seed == 26:
			await _capture(world, layout)
	await process_frame
	print("EXPEDITION_SCENERY %d/%d PASS" % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)

func _capture(world: Node3D, layout: Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var camera := Camera3D.new()
	camera.fov = 38.0
	camera.current = true
	world.add_child(camera)
	var sunlight := DirectionalLight3D.new()
	sunlight.rotation_degrees = Vector3(-52, -32, 0)
	sunlight.light_color = Color("#fff0d0")
	sunlight.light_energy = 0.94
	sunlight.shadow_enabled = true
	world.add_child(sunlight)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#454f50")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#cad8d5")
	env.environment.ambient_light_energy = 0.45
	world.add_child(env)
	for item: Dictionary in layout.areas:
		if item.id not in ["camp", "marsh", "arena_hall"]:
			continue
		var p: Vector2 = item.center
		var anchor := Vector3(p.x, 0, p.y) * UNIT
		camera.position = anchor + Vector3(0.0, 7.3, 7.7)
		camera.look_at(anchor)
		await process_frame
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		_check(shot != null and shot.save_png("/tmp/expedition_scenery_" + item.id + ".png") == OK, "real render capture " + item.id)
	camera.queue_free()
	env.queue_free()
	sunlight.queue_free()

func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(message)
