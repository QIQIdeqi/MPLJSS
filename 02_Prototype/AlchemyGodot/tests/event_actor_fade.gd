extends "res://tests/world_event_enemy_arrival_smoke.gd"
## --fixed-fps 60 --script res://tests/event_actor_fade.gd -- --migration-test
## Set HD_FRAMES to an existing directory for optional renderer evidence.

func capture(tag: String) -> void:
	var dir := OS.get_environment("HD_FRAMES")
	if dir.is_empty() or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(dir.path_join(tag+".png")) == OK,tag)

func run() -> void:
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	root.size = Vector2i(1280,720)
	var field = load(FIELD).instantiate()
	field.field_seed = 194532
	field.stage_active = false
	field.save_path = "user://fade_probe.cfg"
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	field.stage_active = true
	var ev = field.world_events
	if not begin_defense(field,ev):
		push_error("No defense")
		quit(1)
		return
	if DisplayServer.get_name() != "headless" and not is_instance_valid(field.hd_view):
		field.hd_view = preload("res://scripts/hd_battle_view.gd").new()
		field.add_child(field.hd_view)
		field.hd_view.attach(field)
	var batch: Array = ev.mobs()
	for i in batch.size():
		batch[i].body.position = field.player.position + Vector2(125,0).rotated(i*TAU/batch.size())
	field.update_camera(0.0)
	if is_instance_valid(field.hd_view):
		for i in 15: field.hd_view._process(DT)
	await physics_frame
	for i in 5: await process_frame
	await capture("01-enter")
	for entry in batch: Arrival.hold(entry,1.1)
	await process_frame
	await capture("02-present")
	var alive: int = field.defeated_art.size()
	var kills: int = field.kills
	ev.finish(true)
	ev.finish(true)
	check(ev.state == ev.State.RESULT and ev.mobs().is_empty() and field.kills == kills,"immediate result without kills")
	check(batch.all(func(e): return e.hp == 0 and e.body.parked and e.body.collision_layer == 0 and e.body.collision_mask == 0), "pool returned immediately")
	check(field.defeated_art.size() == alive+batch.size(), "one visual per survivor")
	await process_frame
	await capture("03-result")
	for i in 8: await process_frame
	for art in field.defeated_art.values():
		check(art.modulate.a > 0 and art.modulate.a < 1, "partial opacity")
	await capture("04-mid")
	for i in 25: await process_frame
	check(field.defeated_art.size() == alive,"cleared")
	await capture("05-end")
	var witness = preload("res://scripts/world_events/patrol_witness.gd").new()
	field.add_child(witness)
	witness.setup(field)
	witness.set_process(false)
	witness._reveal(true)
	for i in 6: await process_frame
	check(witness.sprite.modulate.a > 0 and witness.sprite.modulate.a < 1,"witness appears")
	witness._reveal(false)
	await process_frame
	witness._reveal(true)
	for i in 24: await process_frame
	check(witness.sprite.visible and is_equal_approx(witness.sprite.modulate.a,1.0),"reentry cancels hide")
	witness._reveal(false)
	field.queue_free()
	await process_frame
	await process_frame
	check(not is_instance_valid(witness),"scene change releases witness during exit")
	print("EVENT FADE checks=",checks," failures=",failures)
	quit(int(failures>0))
