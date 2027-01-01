extends RefCounted
## For short project-side tests. The editor mixer can retain the last
## AudioStreamPlaybackWAV past quit() if a scene starts and exits in a tick.
## A fixed scene clock or a rapid headless loop does not advance this thread.

static func finish(tree: SceneTree) -> void:
	if is_instance_valid(tree.current_scene):
		tree.unload_current_scene()
	await tree.process_frame
	var deadline := Time.get_ticks_msec() + 320
	while Time.get_ticks_msec() < deadline:
		OS.delay_msec(4)
		await tree.process_frame


# Opening the village now hands off to an in-world cinematic. A locked
# player is correct until its Skip action has completed and the HUD returns.
static func finish_opening(tree: SceneTree, village: Node) -> bool:
	if not is_instance_valid(village) or not village.startup_complete:
		return false
	var skip := village.get_node_or_null("StoryQueueOverlay/Skip") as BaseButton
	if not skip or not skip.is_visible_in_tree() or not village.player.locked:
		return false
	skip.pressed.emit()
	for frame in 300:
		await tree.process_frame
		if not is_instance_valid(village):
			return false
		if not village.has_node("StoryQueueOverlay") and village.stage_active:
			return village.get_node("Interface").visible and is_instance_valid(village.player) and not village.player.locked
	return false
