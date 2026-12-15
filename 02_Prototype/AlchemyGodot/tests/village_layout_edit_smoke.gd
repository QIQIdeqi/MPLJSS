extends SceneTree

const STAGE := "res://scenes/levels/village_greyford.tscn"
const MOVES := {
	"Buildings/Alchemy": Vector3(0.65, 0, -0.17),
	"Buildings/Well": Vector3(1.28, 0, 0.22),
	"Buildings/Runegate": Vector3(1.55, 0, 0.10),
	"Bridges/SouthBridge": Vector3(0.63, 0, 0.24),
	"Trees/Tree01": Vector3(-0.82, 0, 0.17),
	"FarmProps/SouthTrough": Vector3(1.2, 0, 0.3),
}

var original: Dictionary[String, Vector3] = {}
var saved_path := ""
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		push_error("Use -- --migration-test to isolate village progress.")
		quit(2)
		return
	var stage := (load(STAGE) as PackedScene).instantiate() as Node2D
	var source := stage.get_node_or_null("VillageLayout") as Node3D
	if not check(source != null and not source.scene_file_path.is_empty(), "formal stage instances an editable layout"):
		stage.free()
		finish()
		return
	var source_scene := load(source.scene_file_path) as PackedScene
	var edited := source_scene.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	for path: String in MOVES:
		var handle := edited.get_node_or_null(path) as Node3D
		if not check(handle != null, "layout exposes " + path):
			edited.free()
			stage.free()
			finish()
			return
		original[path] = handle.position
		handle.position += MOVES[path]
	var copy := PackedScene.new()
	saved_path = "user://greyford_layout_edit_%d_%d.tscn" % [OS.get_process_id(), Time.get_ticks_usec()]
	var saved := copy.pack(edited) == OK and ResourceSaver.save(copy, saved_path) == OK
	edited.free()
	if not check(saved, "edited transforms save to a separate scene"):
		stage.free()
		finish()
		return
	var reopened := ResourceLoader.load(saved_path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if not check(reopened != null, "saved layout reloads from disk"):
		stage.free()
		finish()
		return
	var layout := reopened.instantiate() as Node3D
	for path: String in MOVES:
		var handle := layout.get_node_or_null(path) as Node3D
		check(handle != null and handle.position.is_equal_approx(moved(path)), "reopened position of " + path)
		check((source.get_node(path) as Node3D).position.is_equal_approx(original[path]), "production resource unchanged at " + path)
	layout.name = source.name
	stage.remove_child(source)
	source.free()
	stage.add_child(layout)
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	await physics_frame
	if check(stage.startup_complete and stage.village_view != null, "formal village starts with the reopened layout"):
		check_gameplay(stage)
	await check_layout_entry(source_scene)
	finish()


func moved(path: String) -> Vector3:
	return original[path] + MOVES[path]


func check_layout_entry(layout_scene: PackedScene) -> void:
	if not check(change_scene_to_packed(layout_scene) == OK, "standalone layout can be run as the current scene"):
		return
	for frame in 60:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == STAGE:
			break
	if check(current_scene != null and current_scene.scene_file_path == STAGE and current_scene.startup_complete,
			"running the layout directly enters the playable village"):
		var well: Vector3 = current_scene.village_layout.anchors["Well"]
		check(well.is_equal_approx(original["Buildings/Well"]), "standalone entry uses production placement after the isolated edit")


func check_gameplay(stage: Node2D) -> void:
	var mapping = stage.village_layout
	var full: Node3D = stage.village_view.world_view.scenery.full_layout
	var body := stage.get_node("WalkBoundaries/V2Collision") as StaticBody2D
	var reference = mapping.get_script().new()
	var spawn: Vector2 = stage.level_catalog.find_level(&"village_greyford").spawn_position
	var expected_spawn: Vector3 = reference.world_at(spawn)
	var actual_spawn: Vector3 = mapping.world_at(stage.get_node("EntrySpawn").position)
	check(Vector2(expected_spawn.x, expected_spawn.z).is_equal_approx(Vector2(actual_spawn.x, actual_spawn.z)),
			"moving the cottage keeps the outdoor spawn at the same world location")
	for pair: Array in [["npc_villager_01", "Buildings/Well"], ["npc_guard_stay", "Buildings/Runegate"]]:
		var from: Vector2 = mapping.reference_story_plan.find_npc(pair[0]).position
		var before: Vector3 = reference.world_at(from)
		var after: Vector3 = mapping.world_at(stage.story_plan.find_npc(pair[0]).position)
		var offset: Vector3 = MOVES[pair[1]]
		check(Vector2(after.x - before.x, after.z - before.z).is_equal_approx(Vector2(offset.x, offset.z)),
				"NPC station follows its moved landmark: " + str(pair[0]))
	var well := moved("Buildings/Well")
	var model := full.get_node("Well/Well3D") as Node3D
	check(model.is_visible_in_tree() and (model.get_parent() as Node3D).global_position.is_equal_approx(well),
			"visible well occupies its edited position")
	check(physics_shape_at(body, mapping.to_pixel(well), "WellRim")
			and not physics_shape_at(body, mapping.to_pixel(original["Buildings/Well"]), "WellRim"),
			"well rim blocks the new location and clears the old one")
	var gate := moved("Buildings/Runegate")
	var gate_art := full.get_node("Runegate/Card") as Sprite3D
	check(gate_art.texture != null and gate_art.global_position.is_equal_approx(gate), "fog gate art moves")
	var target: Vector2 = mapping.to_pixel(gate + Vector3(0, 0, 0.20))
	check(stage.GATE.is_equal_approx(target), "entrance stays registered to the moved fog gate")
	stage.player.position = mapping.to_pixel(original["Buildings/Runegate"] + Vector3(0, 0, 0.20))
	stage.update_town_candidate(0.2)
	check(stage.town_candidate != stage.town_fog_gate_handle, "old gate location no longer offers entry")
	stage.player.position = target
	stage.update_town_candidate(0.2)
	check(stage.town_candidate == stage.town_fog_gate_handle, "approaching the moved gate selects its interaction")
	var interact := InputEventAction.new()
	interact.action = &"interact"
	interact.pressed = true
	stage.town_input(interact)
	check(stage.town_notice_time > 0.0 or stage.entry_select_ui.visible, "interact at the moved gate triggers the story or departure")

	var tree := moved("Trees/Tree01")
	var pine := full.get_node("PineFoot/Pine") as Sprite3D
	check(pine.texture != null and pine.global_position.is_equal_approx(tree), "pine art moves to its new footpoint")
	check(physics_shape_at(body, mapping.to_pixel(tree), "PineTrunk"), "moved pine has a blocking trunk")
	var trough := moved("FarmProps/SouthTrough")
	var trough_art := full.get_node("FarmProps/SouthTrough") as Node3D
	check(trough_art.global_position.is_equal_approx(trough), "stone trough follows the saved farm prop position")
	check(physics_shape_at(body, mapping.to_pixel(trough), "SouthTroughBody")
			and not physics_shape_at(body, mapping.to_pixel(original["FarmProps/SouthTrough"]), "SouthTroughBody"),
			"the stone trough blocks its new position and clears the old one")

	var bridge := moved("Bridges/SouthBridge")
	var deck := full.get_node("SouthBridge") as MeshInstance3D
	var bounds := deck.global_transform * deck.get_aabb()
	var center := bounds.get_center()
	check(Vector2(center.x, center.z).distance_to(Vector2(bridge.x, bridge.z)) < 0.01, "bridge deck mesh shifts to saved center")
	var foot: Vector3 = mapping.world_at(mapping.to_pixel(bridge))
	check(absf(foot.y - bounds.end.y) < 0.02, "walkable height follows the moved bridge crest")


func physics_shape_at(body: StaticBody2D, at: Vector2, prefix: String) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = at
	for hit in body.get_world_2d().direct_space_state.intersect_point(query):
		if hit.collider == body:
			var owner_node := body.shape_owner_get_owner(body.shape_find_owner(hit.shape)) as Node
			if owner_node != null and String(owner_node.name).begins_with(prefix):
				return true
	return false


func check(ok: bool, description: String) -> bool:
	if not ok:
		push_error(description)
		failures += 1
	return ok


func finish() -> void:
	if not saved_path.is_empty() and FileAccess.file_exists(saved_path):
		check(DirAccess.remove_absolute(ProjectSettings.globalize_path(saved_path)) == OK, "temporary layout cleaned up")
	print("VILLAGE_LAYOUT_EDIT failures=", failures)
	quit(int(failures > 0))
