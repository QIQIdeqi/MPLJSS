extends SceneTree
## Exercise actual task rows at logical viewport sizes. Run with -- --migration-test.
const Compass := preload("res://ui/story_ui/quest_compass.gd")
const STEP := 1.0 / 60.0
var checks := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error("QUEST_COMPASS " + message)

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		push_error("Requires -- --migration-test")
		quit(2)
		return
	check_motion()
	for id in ["village_greyford", "greyford_01"]:
		var field = load("res://scenes/levels/%s.tscn" % id).instantiate()
		field.save_path = "user://compass_%s_%d_%d.cfg" % [id, OS.get_process_id(), Time.get_ticks_usec()]
		if id == "greyford_01":
			field.field_seed = 27711
			field.save.set_value("trial", "starter", "mist")
		root.add_child(field)
		current_scene = field
		if id == "greyford_01":
			check_gathering(field)
		else:
			check_town(field)
		current_scene = null
		field.free()
		await process_frame
	print("QUEST_COMPASS %d/%d passed" % [checks - failed, checks])
	quit(int(failed > 0))

func check_motion() -> void:
	var compass := Compass.new()
	root.add_child(compass)
	compass.present(Vector2.from_angle(deg_to_rad(179)), 3.03)
	check(compass.distance.text == "3 m", "whole meters omit trailing zero")
	var start := compass.arrow.rotation
	compass.present(Vector2.from_angle(deg_to_rad(-179)), 3.6)
	compass._process(STEP)
	var turn := angle_difference(start, compass.arrow.rotation)
	check(compass.is_processing() and turn > 0 and turn < deg_to_rad(2), "first frame takes a partial shortest turn across ±π")
	check(compass.distance.text == "3.6 m" and is_zero_approx(compass.distance.get_global_transform().get_rotation()),
		"distance updates immediately without rotating with the needle")
	var tracks := true
	for i in 60:
		var next := deg_to_rad(-179 + i)
		compass.present(Vector2.from_angle(next), 0.01)
		compass._process(STEP)
		tracks = tracks and absf(angle_difference(compass.arrow.rotation, next)) < deg_to_rad(6)
	check(tracks and compass.distance.text == "0.1 m", "continuous tracking without fake 0 m")
	compass.present(Vector2.INF, 1.0)
	check(not compass.visible and not compass.is_processing(), "invalid projection retires previous bearing")
	compass.present(Vector2.UP, 1.0)
	check(compass.visible and is_equal_approx(compass.arrow.rotation, -PI / 2), "new target starts on its own bearing")
	compass.present(Vector2.RIGHT, 0.0)
	check(not compass.visible, "arrival never shows zero meters")
	compass.free()

func check_town(field) -> void:
	field.player.position = field.COTTAGE.DOORSTEP
	field.update_town(STEP)
	var world = field.village_view.world_view
	world.update_view(0.0)
	field.refresh_town_quest_direction()
	var hud: Control = field.quest_hud_view
	var compass := hud.get_node_or_null("TaskCompass") as Compass
	check(compass != null and not field.has_node("Interface/VillageQuestDirection"), "only the village task row owns guidance")
	if compass == null:
		return
	var description: Label = hud.get_node("TaskDescription")
	var heading: Label = hud.get_node("TaskTitle")
	check(compass.is_visible_in_tree() and compass.distance.text == "0.8 m" and "队长" in description.text,
		"outdoors uses the local doorway and preserves the story goal")
	for viewport in [Vector2i(960, 540), Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.content_scale_size = viewport
		var anchor := compass.global_position
		check(hud.size == Vector2(viewport) and roundi(anchor.x-heading.get_global_rect().end.x) in range(7,11)
			and absf(compass.get_global_rect().get_center().y-heading.get_global_rect().get_center().y) < 3
			and compass.distance.get_global_rect().end.x < viewport.x
			and description.global_position.y >= heading.get_global_rect().end.y
			and not description.clip_text and description.get_line_count() == description.get_visible_line_count(),
			"distance follows title and full text wraps beneath at %s" % viewport)
	var camera: Camera3D = world.camera
	var initial := camera.transform
	var fixed := compass.global_position
	camera.rotate_object_local(Vector3.FORWARD, deg_to_rad(50))
	field.refresh_town_quest_direction()
	for i in 35:
		compass._process(STEP)
	var projected: Vector2 = world.project_story_guide_target(field._town_guide_render.point).point - world.project_story_player_feet()
	check(absf(angle_difference(projected.angle(), compass.arrow.rotation)) < 0.01
		and absf(projected.angle_to(Vector2.UP)) > 0.5 and compass.global_position == fixed
		and compass.distance.text == "0.8 m", "camera moves the bearing alone, not the anchor or world distance")
	camera.transform = initial
	for at in [Vector2(341, 231), Vector2(390, 180)]:
		field.player.position = at
		field.update_town(0.18)
		field.update_town(0.18)
	world.update_view(0.0)
	field.refresh_town_interaction_prompt()
	check(field.town_prompt.is_visible_in_tree() and field.town_candidate == &"V01" and not compass.visible
		and is_equal_approx(description.position.x, 89.0), "captain prompt replaces the arrow and releases the text inset")

func check_gathering(field) -> void:
	var g = field.quality_gathering
	var here: Vector2 = field.player.position
	g.sites[0].position = here + Vector2.LEFT * 303
	g._physics_process(STEP)
	var compass := g.route.get_node_or_null("TaskCompass") as Compass
	check(compass != null and compass.is_visible_in_tree() and "湿地雾苔" in g.route.text
		and "步" not in g.route.text and "往左" not in g.route.text, "first herb keeps title without duplicate directions")
	if compass == null:
		return
	var heading: Label = g.route.get_node("TaskTitle")
	var copy: Label = g.route.get_node("TaskDescription")
	check(compass.distance.text == "3 m" and "3 m" in g.route.text
		and roundi(compass.global_position.x-heading.get_global_rect().end.x) in range(7,11)
		and copy.global_position.y >= heading.get_global_rect().end.y
		and absf(compass.get_global_rect().get_center().y-heading.get_global_rect().get_center().y)<3,
		"gathering uses the village heading, bearing and body layout")
	g.sites[0].position = here + Vector2.LEFT * g.REACH
	g._physics_process(STEP)
	var plate = g.labels[0]
	check(not compass.visible and plate.is_visible_in_tree() and plate.key_view.is_visible_in_tree()
		and plate.key_view.text == g.BINDINGS.label("interact") and plate.text.begins_with("采集")
		and "湿地雾苔" in g.route.text and "按 " not in g.route.text,
		"at the exact interaction boundary, only the site plate shows the bound harvest action")
	g.sites[0].position = here + Vector2.RIGHT * 360
	g._physics_process(STEP)
	check(compass.is_visible_in_tree() and not plate.key_view.visible and compass.distance.text == "3.6 m" and cos(compass.arrow.rotation) > 0.9,
		"moving away restores the current target without stale distance or angle")

	# Event text can supersede an earlier bearing or prepend a second one.
	var route = g.route
	route.begin()
	route.bearing(Vector2.DOWN * 900)
	route.text = route.bearing(Vector2.LEFT * 240) + "\n" + route.bearing(Vector2.UP * 120)
	route.finish(field)
	var second := route.get_node_or_null("AdditionalTask2/TaskCompass") as Compass
	check(second != null and second.visible and second.distance.text == "1.2 m"
		and compass.distance.text == "2.4 m" and second.position.y > compass.position.y
		and "{" not in route.text, "only surviving rows render, in final display order")
	route.begin()
	route.text = "自由探索"
	route.finish(field)
	check(not compass.visible and second != null and not second.is_visible_in_tree(), "no stale arrows without a destination")
