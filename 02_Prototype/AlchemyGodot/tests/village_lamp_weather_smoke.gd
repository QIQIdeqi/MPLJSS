extends SceneTree
## Use an isolated save and the production Greyford rig and input route.
const FIXTURE := preload("res://tests/support/release_fixture.gd")
const WEATHER := preload("res://scripts/hd_village_weather.gd")
const QUALITY := preload("res://scripts/settings/quality_profile.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()


func check(passed: bool, label: String) -> void:
	checks += 1
	if not passed:
		failures += 1
		push_error(label)


func press_f() -> void:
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
	for i in 300:
		if current_scene != menu:
			break
		await process_frame
	var village = current_scene
	if village == menu or not await FIXTURE.finish_opening(self, village):
		push_error("The opening did not hand over the village")
		quit(1)
		return
	village.set_physics_process(false)
	village.player.set_physics_process(false)
	var rig = village.village_view.world_view
	var lights = rig.road_lamps
	check(lights.posts.size() == 12, "all and only the street posts are interactive")
	rig.cycle_time = 0.0
	rig.update_time_of_day(0.0)
	var left = lights.nearest_lamp(Vector2(296, 367))
	var right = lights.nearest_lamp(Vector2(400, 367))
	check(not left.is_empty() and not right.is_empty() and left.id != right.id, "two separate posts flank the pharmacy")
	if failures:
		quit(1)
		return
	check(lights.nearest_lamp(village.COTTAGE.DOORSTEP).is_empty(), "doorstep has no lamp action")
	for post in lights.posts:
		check(not post.lit and not post.light.visible and post.light.light_energy == 0.0,
				"an untouched lamp is dim during the day")
		check(lights.nearest_lamp(post.foot).anchor == post.light.global_position,
				"the live hook, not a duplicate marker, anchors each prompt")
	village.player.position = Vector2(296, 367)
	village.update_town(0.2)
	rig.update_view(0.0)
	village.refresh_town_interaction_prompt()
	var lamp = lights.posts[left.id]
	var neighbour = lights.posts[right.id]
	check(village.town_prompt.visible and village.town_prompt.key_view.text == "F" and village.town_prompt.action_text.is_empty()
		and village.town_prop.id == left.id, "daytime lamp has only a keycap")
	press_f()
	check(lamp.lit and lamp.light.visible and lamp.light.light_energy > 0 and not neighbour.lit
		and village.town_prompt.visible and village.town_prop.id == left.id and village.town_prompt.action_text.is_empty(), "F lights only the post that owns the prompt")
	var group = rig.scenery.projected_scenery.mesh_groups.filter(func(g): return g.anchor == lamp.model.get_parent()).front()
	group.group_fade.update_sightline(true, 0.15)
	lights.sync(rig.night_amount)
	press_f()
	check(not lamp.lit and not lamp.light.visible and lamp.surface.get_shader_parameter("road_glass") == -1.0,
			"switch off while the lamp is faded")
	group.group_fade.update_sightline(false, 0.4)
	lights.sync(rig.night_amount)
	check(lamp.model.material_override.get_shader_parameter("road_glass") == -1.0,
			"returning to opaque glass does not restore its flame")
	press_f()
	group.group_fade.update_sightline(true, 0.15)
	lights.sync(rig.night_amount)
	check(lamp.model.material_override.get_shader_parameter("road_glass") == 1.0,
			"the cached fade material tracks the new daylight override")
	group.group_fade.update_sightline(false, 0.4)
	rig.preview_next_time()
	check(lamp.lit and not neighbour.lit, "dusk does not cancel a daylight override")
	rig.preview_next_time()
	check(lights.posts.all(func(post): return post.lit), "night switches all posts on")
	press_f()
	check(not lamp.lit and neighbour.lit and not lamp.light.visible, "nighttime F only extinguishes the selected lamp")
	QUALITY.set_profile(QUALITY.PRESETS["流畅"])
	rig.update_time_of_day(0.5)
	QUALITY.set_profile(QUALITY.PRESETS["标准（原画质）"])
	rig.update_time_of_day(0.5)
	check(not lamp.light.visible and lamp.light.light_energy == 0.0 and neighbour.light.visible,
			"light-density changes cannot relight an extinguished lamp")
	rig.preview_next_time()
	check(lights.posts.all(func(post): return not post.lit), "morning turns off all lamps")
	rig.update_time_of_day(35.0)
	check(lamp.lit and neighbour.lit, "manual override expires before the following night")
	rig.update_time_of_day(25.0)
	check(not lamp.lit and not neighbour.lit, "the original 60 second daylight cycle remains intact")
	check_weather(rig.weather)
	print("VILLAGE_LAMP_WEATHER checks=%d failures=%d" % [checks, failures])
	await FIXTURE.finish(self)
	quit(int(failures > 0))


func check_weather(sky: WEATHER) -> void:
	sky.elapsed = 0.0
	sky.current = WEATHER.Kind.CLEAR
	sky.upcoming.assign([WEATHER.Kind.RAIN, WEATHER.Kind.SNOW, WEATHER.Kind.CLEAR])
	sky.advance(299.875, Vector3.ZERO)
	check(sky.current == WEATHER.Kind.CLEAR, "no automatic weather change before 300 seconds")
	sky.advance(0.125, Vector3.ZERO)
	check(sky.current == WEATHER.Kind.RAIN and sky.rain.emitting, "rain begins exactly at five minutes")
	sky.advance(600.25, Vector3.ZERO)
	check(sky.current == WEATHER.Kind.CLEAR and sky.elapsed == 0.25 and not sky.snow.emitting,
			"two more periods carry their remainder")
	var other := WEATHER.new()
	root.add_child(other)
	other.upcoming.assign([WEATHER.Kind.RAIN])
	other.advance(12.0, Vector3.ZERO)
	check(other.current == WEATHER.Kind.RAIN, "non-village weather keeps the original cadence")
	other.free()
