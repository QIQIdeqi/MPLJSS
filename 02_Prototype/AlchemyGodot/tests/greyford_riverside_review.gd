extends SceneTree
## Use outside a fresh PCK or against the source. High Gate camera stations in survey metres.
## HD_FRAMES=<absolute> godot --fixed-fps 15 --script res://tests/greyford_riverside_review.gd -- --migration-test

const STOPS := {
	"01-arrival": Vector2(-14.9878, 9.8529),
	"02-pharmacy": Vector2(-14.2336, -1.66),
	"03-west": Vector2(-10.38, -1.348),
	"04-mill": Vector2(-8.75, 8.2),
	"05-dock": Vector2(-8.9, 5.52),
	"06-south": Vector2(-16.25, 3.65),
	"07-farm": Vector2(2.48, 9.26),
	"08-square": Vector2(-4.94, -0.81),
	"09-gate": Vector2(-5.25, -8.75),
	"10-east": Vector2(8.17, -1.13),
	"11-yard": Vector2(11.168, -5.54),
	"12-market": Vector2(-8.63, -1.42),
	"13-orchard": Vector2(-15.43, 6.54),
	"14-street": Vector2(-13.14, -2.07),
	"15-forge": Vector2(4.25, -3.6),
	"16-granary": Vector2(-0.12, 3.31),
	"17-inn": Vector2(-6.44, -1.538),
	"18-houses": Vector2(2.92, 3.15),
	"19-garden": Vector2(10.219, 1.1765),
	"20-overlook": Vector2(7.5, 1.87),
	"21-sign": Vector2(9.92, -3.25),
	"22-stair": Vector2(-4.157, -5.50),
	"23-patrol": Vector2(-5.14, -9.28),
	"24-quiet": Vector2(7.015, 9.678),
	"25-lane": Vector2(14.62, -0.83),
	"26-hill": Vector2(-0.6322, -8.18),
	"27-lower": Vector2(-2.23, 4.65),
}

var village
var rig
var dest := OS.get_environment("HD_FRAMES").replace("\\", "/")
var failures := 0
var shots := 0


func _initialize() -> void:
	run.call_deferred()


func capture(label: String, frames := 2, clean := true) -> void:
	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	var view: Viewport = rig.get_viewport() if clean else root
	var frame := view.get_texture().get_image()
	if frame == null or frame.is_empty() or frame.save_png(dest.path_join(label + ".png")) != OK:
		failures += 1
		push_error("Could not save " + label)
		return
	shots += 1
	print("FRAME ", label, " size=", frame.get_size(), " draws=", Performance.get_monitor(
			Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " primitives=", Performance.get_monitor(
			Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))


func stop_at(label: String, spot: Vector2, time := 1.0, street := true, clean := true) -> void:
	village.player.position = village.village_layout.to_pixel(Vector3(spot.x, 0, spot.y))
	if village.player.test_move(village.player.global_transform, Vector2.ZERO, null, 0.08, true):
		failures += 1
		push_error("Footprint blocked at " + label)
	rig.street_view = street
	rig.cycle_time = time
	village.update_town(0.2)
	rig.update_view(0.0)
	rig.update_foreground(1.0)
	await capture(label, 2, clean)


func run() -> void:
	if not dest.is_absolute_path() or "--migration-test" not in OS.get_cmdline_user_args() \
			or DisplayServer.get_name() == "headless" or DirAccess.make_dir_recursive_absolute(dest) != OK:
		push_error("Requires HD_FRAMES, a renderer and -- --migration-test.")
		quit(2)
		return
	seed(8831)
	var menu = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(menu)
	current_scene = menu
	await process_frame
	menu.get_node("Actions/Start").pressed.emit()
	await process_frame
	menu.prologue.get_node("QuickSkip").pressed.emit()
	menu.prologue.get_node("Modal/Confirm/Accept").pressed.emit()
	var deadline := Time.get_ticks_msec() + 120000
	while Time.get_ticks_msec() < deadline:
		if not is_instance_valid(menu) or current_scene != menu:
			break
		OS.delay_msec(6)
		await process_frame
	village = current_scene
	if not is_instance_valid(village) or village.scene_file_path != "res://scenes/levels/village_greyford.tscn":
		push_error("Failed to enter the campaign village.")
		quit(1)
		return
	if village.has_node("StoryQueueOverlay"):
		village.get_node("StoryQueueOverlay/Skip").pressed.emit()
		for i in 120:
			await process_frame
			if not village.has_node("StoryQueueOverlay"):
				break
	if village.has_node("StoryQueueOverlay") or village.player.locked or not village.stage_active:
		push_error("The live opening did not return control to the player")
		quit(1)
		return
	rig = village.village_view.world_view
	rig.weather.rng.seed = 135
	await capture("00-entrance-hud", 9, false)
	if "--practice-review" in OS.get_cmdline_user_args():
		await practice()
	else:
		await landscape()
	print("GREYFORD_RIVER_REVIEW frames=", shots, " failures=", failures)
	unload_current_scene()
	await process_frame
	quit(int(failures > 0))


func landscape() -> void:
	for id: String in STOPS:
		await stop_at(id, STOPS[id])
	for id in ["03-west", "05-dock", "06-south", "08-square", "11-yard", "14-street", "23-patrol", "25-lane"]:
		await stop_at(id + "-high", STOPS[id], 2.0, false)
	for id in ["02-pharmacy", "03-west", "05-dock", "08-square", "09-gate", "11-yard"]:
		await stop_at(id + "-dusk", STOPS[id], 21.5)
	for id in ["02-pharmacy", "03-west", "06-south", "08-square", "11-yard", "19-garden"]:
		await stop_at(id + "-night", STOPS[id], 35.0)
	rig.weather.upcoming.assign([rig.WEATHER.Kind.SNOW, rig.WEATHER.Kind.STORM])
	for weather in ["snow", "storm"]:
		rig.preview_next_weather()
		rig.weather.advance(1.9, rig.walker_card.position)
		rig.weather.snow_cover = 1.0 if weather == "snow" else 0.0
		rig.weather.flash = 0.0
		rig.weather.flash_timer = 3.0
		for id in ["02-pharmacy", "06-south", "08-square", "11-yard", "14-street", "22-stair"]:
			await stop_at(id + "-" + weather, STOPS[id], 2.0)


func key(code: Key) -> void:
	for state in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = state
		root.push_input(event, true)


func scroll(steps: int) -> void:
	for i in absi(steps):
		var event := InputEventMouseButton.new()
		event.position = root.get_visible_rect().size * Vector2(0.48, 0.32)
		event.button_index = MOUSE_BUTTON_WHEEL_UP if steps > 0 else MOUSE_BUTTON_WHEEL_DOWN
		event.pressed = true
		event.factor = 1
		root.push_input(event, true)
	# Finish the camera easing without waiting for ten more software-rendered frames.
	rig.update_world_zoom(1.0, true)
	rig.update_view(0.0)


## Optional --practice-review. Exercise the real F, wheel and V bindings.
## Capture the root so HUD, projected prompt and damage can be reviewed together.
func practice() -> void:
	await stop_at("15-entrance", STOPS["21-sign"], 1, true, false)
	await stop_at("16-prompt", STOPS["11-yard"], 1, true, false)
	key(KEY_F)
	var flying := false
	var hit := false
	for i in 36:
		await process_frame
		var stage = village.practice_yard.stage
		if not stage:
			break
		if not flying and not stage.basic_projectiles.is_empty() and stage.basic_projectiles[0].pos.distance_to(village.player.position) > 34.0:
			await capture("17-bolt", 0, false)
			flying = true
		if not hit and stage.straw_fx.numbers[1].visible:
			await capture("18-hit", 1, false)
			hit = true
		if flying and hit:
			break
	if not (hit and flying):
		failures += 1
		push_error("Couldn't capture the live projectile and hit.")
	scroll(5)
	await capture("19-training-close", 3, false)
	key(KEY_F)
	await stop_at("20-water-close", STOPS["03-west"], 21.5, true, false)
	scroll(-10)
	await capture("21-water-wide", 3, false)
	key(KEY_V)
	rig.update_view(0.0)
	await capture("22-water-overhead", 3, false)
	key(KEY_V)
	await stop_at("23-square-wide", STOPS["08-square"], 1.0, true, false)
	scroll(5)
	await stop_at("24-sign-west", STOPS["20-overlook"], 1, true, false)
	await stop_at("25-sign-east", STOPS["21-sign"], 1, true, false)
