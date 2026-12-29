extends RefCounted
## Release switch. Turning this back on restores the original mode preference.
const ENABLED := false

static func allowed(tree: SceneTree) -> bool:
	if ENABLED:
		return true
	# Dedicated source-only QA runners enforce their own isolated save paths.
	# Neither editor play, player arguments nor an exported build qualify.
	if not OS.has_feature("editor") or tree == null:
		return false
	var runner := tree.get_script() as Script
	return runner != null and runner.resource_path.begins_with("res://tests/ai_alchemy/")

static func block_scene(scene: CanvasItem) -> bool:
	var tree := scene.get_tree()
	if allowed(tree):
		return false
	# Handle a scene path supplied directly to the engine, before setup or I/O.
	scene.hide()
	scene.process_mode = Node.PROCESS_MODE_DISABLED
	if scene.get_parent() == tree.root:
		tree.change_scene_to_file.call_deferred("res://scenes/menu.tscn")
	else:
		scene.queue_free()
	return true
