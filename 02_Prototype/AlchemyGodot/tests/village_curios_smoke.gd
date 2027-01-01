extends SceneTree
## Real menu, isolated profile and input. Check an active vignette, then its
## cleanup, including a second press before the first animation settles.
const FIXTURE := preload("res://tests/support/release_fixture.gd")
const STOPS := {
	"fruit_cart": Vector3(-11.67, 0, -2.10),
	"village/trough": Vector3(1.14, 0, 9.86),
	"fishing": Vector3(-9.738, 0, 4.896),
}
var failures := 0
var checks := 0


func _initialize() -> void:
	run.call_deferred()


func check(passed: bool, label: String) -> void:
	checks += 1
	if not passed:
		failures += 1
		push_error(label)


func tap() -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_F
		event.physical_keycode = KEY_F
		event.pressed = down
		root.push_input(event, true)


func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var menu = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(menu)
	current_scene = menu
	menu.get_node("Actions/Start").pressed.emit()
	menu.prologue.finish_prologue()
	var end := Time.get_ticks_msec() + 90000
	while is_instance_valid(menu) and current_scene == menu and Time.get_ticks_msec() < end:
		await process_frame
	var town = current_scene
	if not is_instance_valid(town) or town == menu or not await FIXTURE.finish_opening(self, town):
		push_error("Failed to enter the campaign village")
		quit(1)
		return
	town.set_physics_process(false)
	town.player.set_physics_process(false)
	var rig = town.village_view.world_view
	var curios = rig.curios
	var profile: Dictionary = town.profile_store.snapshot()
	for name: String in STOPS:
		var foot: Vector2 = rig.mapping.to_pixel(STOPS[name])
		town.player.position = foot
		town.update_town(0.2)
		rig.update_view(0.0)
		town.refresh_town_interaction_prompt()
		check(town.town_prop.get("kind") == "curio" and town.town_prompt.visible
				and town.town_prompt.action_text.is_empty(), name + " offers a key, not a spoiler")
		if town.town_prop.get("kind") != "curio":
			continue
		var spot: Dictionary = curios.spots[town.town_prop.id]
		check(spot.type == name, "the selected model matches " + name)
		var rest: Transform3D = spot.model.transform if spot.model else Transform3D.IDENTITY
		if name == "fishing":
			town.town_prompt.pressed.emit()
		else:
			tap()
		tap()
		check(is_instance_valid(spot.active) and curios.get_child_count() == 1, name + " has no duplicate on spam")
		if not is_instance_valid(spot.active):
			continue
		var show = spot.active
		show._beat.pause()
		show._beat.custom_step(0.72)
		var visible := 0
		for part in show.get_children():
			if part is MultiMeshInstance3D and part.is_visible_in_tree() and part.multimesh.instance_count > 0:
				visible += 1
		check(visible > 0, name + " has a visible mid-action pose")
		check(town.player.position == foot and not town.player.locked, name + " leaves movement alone")
		show._beat.custom_step(2.0)
		await process_frame
		await process_frame
		check(curios.get_child_count() == 0 and not curios.nearest(foot).is_empty(), name + " resets for another press")
		check(not spot.model or spot.model.transform == rest, name + " settles without pose drift")
	check(town.profile_store.snapshot() == profile, "no resources, save flags or quests change")
	await FIXTURE.finish(self)
	print("VILLAGE_CURIOS checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))
