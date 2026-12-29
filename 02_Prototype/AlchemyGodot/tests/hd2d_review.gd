extends SceneTree
## Capture actual menu → prologue → village → field → return. Use an absolute
## HD_FRAMES output folder, --fixed-fps 60 and -- --migration-test. The book
## is skipped. The in-memory route includes V01, V02 and the first starter pick.
var dest: String
var shots := 0
var failures := 0
var route_profile := ""


func _initialize() -> void:
	run.call_deferred()


func frame(label: String, n := 4) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null or img.is_empty() or img.save_png(dest.path_join(label + ".png")) != OK:
		push_error("Screenshot failed at " + label)
		failures += 1
		return
	shots += 1
	print("SAVE ", label, " ", img.get_size(), " draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))


func at(feet: Vector2, label: String) -> void:
	var v = current_scene
	var r = v.village_view.world_view
	v.player.position = feet
	if v.player.test_move(v.player.global_transform,Vector2.ZERO,null,0.08,true):
		push_error("Review position overlaps scenery at " + label)
		failures += 1
	v.update_town(0.10)
	r.update_view(0.0)
	await frame(label, 6)


func key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)
	await process_frame


func _fix_seed(node: Node) -> void:
	if node.scene_file_path == "res://scenes/levels/greyford_01.tscn":
		node.set("field_seed", 8831)
	elif node.scene_file_path != "res://scenes/levels/village_greyford.tscn":
		return
	# --migration-test disables disk handoff. Carry the real isolated snapshot across
	# each scene boundary before _ready checks inventory and quest progress.
	if not route_profile.is_empty() and node.get("save").parse(route_profile) != OK:
		push_error("Could not transfer isolated route profile")
		failures += 1


func run() -> void:
	dest = OS.get_environment("HD_FRAMES").replace("\\","/")
	if not dest.is_absolute_path() or "--migration-test" not in OS.get_cmdline_user_args() \
			or DisplayServer.get_name() == "headless" or DirAccess.make_dir_recursive_absolute(dest) != OK:
		push_error("Requires a renderer, absolute HD_FRAMES and -- --migration-test")
		quit(2)
		return
	if "--full-hd" in OS.get_cmdline_user_args():
		root.size = Vector2i(1920,1080)
		await process_frame
	seed(8831)
	node_added.connect(_fix_seed)
	var menu = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await process_frame
	menu.get_node("Actions/Start").grab_focus()
	await frame("00-title", 28)
	menu.get_node("Actions/Workshop").grab_focus()
	await frame("00-workshop-help", 6)
	menu.get_node("Actions/Start").grab_focus()
	print("EDITOR ", OS.has_feature("editor"), " ", menu.scene_file_path)
	menu.get_node("Actions/Settings").pressed.emit()
	await frame("00-settings")
	root.get_node("GameSettings")._panel.close()
	await process_frame
	menu.get_node("Actions/Start").pressed.emit()
	await frame("01-opening", 98)
	menu.prologue.pause_playback()
	await frame("01-pause",18)
	menu.prologue.resume_playback()
	await frame("01-resume",16)
	menu.prologue.get_node("Controls/Skip").pressed.emit()
	await frame("01-skip",19)
	menu.prologue.get_node("Modal/Confirm/Accept").pressed.emit()
	route_profile = menu.pending_prologue.encode_to_text()
	var deadline := Time.get_ticks_msec() + 18000
	while Time.get_ticks_msec() < deadline:
		if not is_instance_valid(menu) or current_scene != menu:
			break
		OS.delay_msec(8)
		await process_frame
	var v = current_scene
	if not is_instance_valid(v) or not v.name.begins_with("Village") and not "village_greyford" in v.scene_file_path:
		push_error("menu transition failed")
		quit(1)
		return
	if root.get_node_or_null("StoryBookHandoff/Black"):
		await frame("01-handoff", 1)
	if v.has_node("StoryQueueOverlay"):
		v.get_node("StoryQueueOverlay/Skip").pressed.emit()
	await frame("02-start", 53)
	v._ask_return_to_menu()
	await frame("02-confirm")
	v.menu_confirm_dialog.hide()
	await process_frame
	var r = v.village_view.world_view
	# The cutaway room lives in gameplay pixels. Exterior landmarks follow the current layout.
	var map = v.village_layout
	var door: Vector2 = v.cottage.DOOR
	var porch := door + Vector2.DOWN * 76.0
	var well: Vector2 = map.to_pixel(map.vec(map.layout.markers["03"]))
	var wheel: Vector2 = map.to_pixel(map.vec(map.layout.markers["08"]))
	var beds: Array = map.layout.farm
	var farm: Vector2 = map.to_pixel((map.vec(beds[0][3]) + map.vec(beds[1][0])) * 0.5)
	var crossing: Dictionary = map.layout.bridges.front()
	var bridge: Vector2 = map.to_pixel((map.vec(crossing.a) + map.vec(crossing.b)) * 0.5)
	var gate: Vector2 = v.GATE.lerp(map.fog_gate_return_spawn(), 0.50)
	r.weather.rng.seed = 135
	r.cycle_time = 1.0
	await at(porch, "02-apothecary")
	await at(door, "02-door")
	await at(door + Vector2.UP * 30.0, "02-inside")
	await frame("02-inside-full",42)
	var npc = v.town_dialogue_at(&"V01")
	v.player.position = npc.location - Vector2(50,-19)
	v.update_town(.12)
	r.update_view(0)
	await frame("02-overbench",8)
	await key(KEY_F)
	await frame("02-dialogue",96)
	await key(KEY_F)
	await frame("02-lilita",8)
	if v.active_dialogue:
		v.finish_town_dialogue(false)
	await frame("02-after",96)
	await at(door + Vector2.DOWN * 26.0, "02-out")
	for i in 96:
		await process_frame
	await at(well, "03-well")
	await at(wheel, "04-mill")
	await at(farm, "05-farm")
	await at(bridge, "06-bridge")
	r.street_view = not r.street_view
	await at(bridge, "07-bridge-over")
	r.street_view = not r.street_view
	r.cycle_time = 21.5
	await at(well, "08-dusk")
	r.cycle_time = 35.0
	await at(well, "09-night")
	await at(wheel, "09-river-night")
	await at(porch, "09-apothecary-night")
	await at(well, "09-well-night")
	r.cycle_time = 2.0
	for k in [r.WEATHER.Kind.RAIN,r.WEATHER.Kind.THUNDER,r.WEATHER.Kind.STORM,r.WEATHER.Kind.SNOW,r.WEATHER.Kind.CLEAR]:
		r.weather.upcoming.clear()
		r.weather.upcoming.append(k)
		r.preview_next_weather()
		r.weather.elapsed = 0.0
		r.weather.advance(1.9, r.walker_card.position)
		r.weather.flash = 0.0
		r.weather.flash_timer = 2.8
		r.weather.snow_cover = 1.0 if k == r.WEATHER.Kind.SNOW else 0.0
		r.cycle_time = 3.0
		await frame("09-weather-%d" % k, 92 if k == r.WEATHER.Kind.SNOW else 56)
		if k == r.WEATHER.Kind.THUNDER:
			r.weather.flash_timer = 0.0
			await frame("09-flash",2)
		if k == r.WEATHER.Kind.STORM:
			r.cycle_time = 37.0
			await at(wheel, "09-river-rain")
			await at(well, "09-night-rain")
		if k == r.WEATHER.Kind.SNOW:
			await at(wheel, "09-river-snow")
			await at(well, "09-well-snow")
	r.cycle_time = 0.0
	await at(gate, "10-gate")
	await key(KEY_Q)
	await frame("11-forge",10)
	await key(KEY_ESCAPE)
	await key(KEY_G)
	await frame("12-talents")
	await key(KEY_ESCAPE)
	if not v.town_done(&"V01"):
		push_error("Medicine house dialogue did not complete")
		quit(1)
		return
	await at(v.town_dialogue_at(&"V02").location, "12-villager")
	await key(KEY_F)
	await frame("12-dialogue", 16)
	await key(KEY_ESCAPE)
	await frame("12-starter", 22)
	if not paused or not v.has_node("StarterChoice"):
		push_error("V02 did not open the starter choice")
		quit(1)
		return
	await key(KEY_1)
	await key(KEY_ENTER)
	await create_timer(0.36).timeout
	if paused or v.profile_store.quality_loadout() != ["sk_fireball"]:
		push_error("Starter selection did not equip the chosen fireball")
		quit(1)
		return
	await at(gate, "12-departure")
	v.update_town(0.12)
	var interact := InputEventAction.new()
	interact.action = &"interact"
	interact.pressed = true
	v._unhandled_input(interact)
	await frame("13-select")
	if not v.entry_select_ui.visible:
		push_error("Fog gate did not open destination selection")
		quit(1)
		return
	v.entry_select_ui.select_level(&"greyford_01")
	v.entry_select_ui.confirm_button.pressed.emit()
	await frame("13-skills")
	if not v.entry_select_ui.skill_page.visible or v.entry_select_ui.skill_page.draft != ["sk_fireball"]:
		push_error("Departure did not carry the selected starter")
		quit(1)
		return
	seed(8831)
	route_profile = v.save.encode_to_text()
	v.entry_select_ui.confirm_button.pressed.emit()
	await frame("14-field",12)
	var battle = current_scene
	if not battle or battle.field_seed != 8831 or not battle.startup_complete or not battle.quality_battle or battle.quality_battle.active != ["sk_fireball"]:
		push_error("Unexpected departure")
		quit(1)
		return
	var hud = battle.get_node("Interface/CombatHUD")
	await key(KEY_B)
	await frame("15-bag",5)
	if not hud.panel.is_empty():
		hud.close_panel()
	await key(KEY_ESCAPE)
	await frame("16-pause")
	if not hud.panel.is_empty():
		hud.close_panel()
	battle.finish(false)
	await frame("17-run", 10)
	route_profile = battle.save.encode_to_text()
	await key(KEY_F)
	for i in 180:
		if current_scene and not is_instance_valid(battle):
			break
		await process_frame
	if not current_scene or not "village_greyford" in current_scene.scene_file_path:
		push_error("Couldn't return to village")
		quit(1)
		return
	await frame("18-return",21)
	if not current_scene.town_done(&"V02") or current_scene.save.get_value("trial", "starter", "") != "sk_fireball":
		push_error("Village lost departure progress after the run")
		failures += 1
	print("REVIEW_END ", current_scene.scene_file_path, " shots=",shots," failures=",failures)
	unload_current_scene()
	var release := Time.get_ticks_msec() + 220
	while Time.get_ticks_msec() < release:
		OS.delay_msec(4)
		await process_frame
	quit(int(failures > 0))
