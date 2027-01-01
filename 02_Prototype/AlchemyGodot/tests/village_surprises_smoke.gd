extends SceneTree
## Real input routing, without a save file. Run with -- --migration-test.
const FIXTURE := preload("res://tests/support/release_fixture.gd")
var town: Node2D
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error(detail)
	return ok


func _key(down: bool, repeat := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_F
	event.keycode = KEY_F
	event.pressed = down
	event.echo = repeat
	root.push_input(event, true)


func _at(point: Vector2) -> void:
	town.player.position = point
	town.update_town(.2)
	for i in 6:
		town.village_view.world_view.update_view(.15)
	town.refresh_town_interaction_prompt()


func _run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var menu = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(menu)
	current_scene = menu
	menu.get_node("Actions/Start").pressed.emit()
	menu.prologue.finish_prologue()
	for i in 300:
		if current_scene != menu:
			break
		await process_frame
	town = current_scene
	if not _check(town != menu and await FIXTURE.finish_opening(self, town), "Opening hands over the village"):
		quit(1)
		return
	town.set_physics_process(false)
	town.player.set_physics_process(false)
	var view = town.village_view.world_view
	var events = view.surprises
	var shadow = view.scenery.projected_scenery
	var profile: Dictionary = town.profile_store.snapshot()
	# Real approach positions, not the anchors inside the tower, post and forge.
	var route := [Vector3(-6.034,0,-2.49), Vector3(7.02,0,.686), Vector3(4.06,0,-4.21)]
	for id in route.size():
		var at: Vector2 = town.village_layout.to_pixel(route[id])
		_at(at)
		_check(not town.player.test_move(town.player.global_transform, Vector2(0,-.05),null,.08,true), "Open footing %d" % id)
		if not _check(town.town_prop.get("kind") == "surprise" and town.town_prop.id == id, "Nearest set-piece %d" % id):
			continue
		var site: Dictionary = events.sites[id]
		var children: int = site.host.get_child_count()
		_check(town.town_prompt.visible and town.town_prompt.key_view.text == "F" and
			town.town_prompt.action_text.is_empty(), "No spoiler in F prompt %d" % id)
		if id == 1:
			town.town_prompt.pressed.emit()
		else:
			_key(true)
			_key(true,true)
			_key(false)
		_check(site.busy and site.host.get_child_count() == children+1 and not town.town_prompt.visible,
			"Single animation %d, no repeated press" % id)
		_check(shadow.interaction_focus.size() == int(id == 2), "Only the forge adds a sight ray %d" % id)
		await create_timer(2.04).timeout
		await process_frame
		_at(at)
		_check(not site.busy and town.town_prompt.visible and site.host.get_child_count() == children and
			shadow.interaction_focus.is_empty(), "Restores after playing %d" % id)
		_check(town.profile_store.snapshot() == profile and not town.player.locked,
			"No reward, profile change or lock %d" % id)
	await FIXTURE.finish(self)
	print("VILLAGE_SURPRISES checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))
