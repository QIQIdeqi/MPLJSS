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
	var garden = town.village_view.world_view.scenery.voxel_village.garden
	var profile: Dictionary = town.profile_store.snapshot()
	if not _check(garden.crops.size() == 35, "All five rows are registered"):
		quit(1)
		return
	var first: Vector2 = town.village_layout.to_pixel(garden.crops[0].origin)
	_at(first + Vector2(-22, 0))
	_check(town.town_prompt.visible and town.town_prompt.key_view.text == "F" and
		town.town_prop.id == 0 and town.town_prompt.action_text.is_empty() and
		not town.town_prompt.action_view.visible and not town.town_prompt.icon_view.visible, "Unlabelled F on the nearest crop")
	town.open_town_workbench()
	_key(true)
	_key(false)
	_check(town.workbench_ui.visible and not garden.crops[0].picked, "No F through open workshop")
	town.workbench_ui.close()
	_at(first)
	town.player.position = town.GATE
	town._click_town_interaction_prompt()
	_check(not garden.crops[0].picked and town.town_prop.is_empty(), "Click after walking away cannot pull the previous crop")
	# Start by the scarecrow. Only its own little cluster should matter.
	var watch = garden.watch
	var order: Array = range(garden.crops.size())
	var nearby := order.filter(func(i): return watch.near(garden.crops[i].origin))
	_check(nearby.size() == 3 and not watch.reacted, "The three plants beside the scarecrow are in place")
	order = nearby + order.filter(func(i): return not nearby.has(i))
	var picked := 0
	for i: int in order:
		var plant = garden.crops[i]
		_at(town.village_layout.to_pixel(plant.origin))
		_check(town.town_prop.get("kind") == "crop" and town.town_prop.id == i, "Nearest crop %d" % i)
		if i == 1:
			town.town_prompt.pressed.emit()
		else:
			_key(true)
			_key(true, true)
			_key(false)
		picked += 1
		_check(watch.reacted == (picked >= 3), "Only the last nearby plant triggers the reaction")
		if picked == 3:
			var rest: Transform3D = watch.body.transform
			await create_timer(1.05).timeout
			var face: Vector3 = watch.head.basis * Vector3.BACK
			var brim: Vector3 = watch.hat.basis * Vector3.RIGHT
			_check(face.y < -.30 and absf(brim.y) > .15 and watch.body.transform == rest,
				"Head looks down, brim tilts and the stake stays rooted")
		_check(plant.picked and garden.crops.filter(func(c): return c.picked).size() == picked, "One pull per press %d" % i)
	# A separate trough is in reach at the last planting slot. Verify no crop,
	# then walk back to an empty bed away from all other interaction points.
	_check(garden.nearest_crop(town.player.position, town.village_layout).is_empty(), "No second pull by the trough")
	_at(first)
	_check(town.town_prop.is_empty() and not town.town_prompt.visible, "Empty bed is not actionable")
	_check(town.profile_store.snapshot() == profile and not town.player.locked, "No reward, dialogue, player lock or profile change")
	_at(town.GATE)
	_check(town.town_candidate == town.town_fog_gate_handle and town.town_prop.is_empty(), "Gate keeps priority")
	await FIXTURE.finish(self)
	print("VILLAGE_GARDEN checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))
