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
