extends SceneTree
## --script res://tests/hd2d_talents_smoke.gd -- --migration-test --hd2d-art
## Optional HD_FRAMES is an absolute screenshot directory in rendered runs.
## All balances and purchases use a transient ConfigFile with no backing path.
const UI := preload("res://scenes/talent_tree_ui.tscn")
const CHART := preload("res://data/talents/star_chart.gd")
const SERVICE := preload("res://scripts/talents/talent_service.gd")
const DIAL := preload("res://scripts/hd2d/talents/astrolabe.gd")
const ART := preload("res://scripts/hd2d/art_direction.gd")
var viewport := SubViewport.new()
var panel
var graph
var failures := 0
var checks := 0
var frames_dir := ""


func _initialize() -> void:
	_run.call_deferred()


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("TALENT_UI " + message)


func _run() -> void:
	if "--migration-test" not in OS.get_cmdline_user_args():
		printerr("Missing --migration-test")
		quit(2)
		return
	if DisplayServer.get_name() != "headless":
		frames_dir = OS.get_environment("HD_FRAMES").replace("\\", "/")
	if not frames_dir.is_empty() and (not frames_dir.is_absolute_path() or
			DirAccess.make_dir_recursive_absolute(frames_dir) != OK):
		push_error("Invalid HD_FRAMES")
		quit(2)
		return
	var save := ConfigFile.new()
	save.set_value("village", "coins", 0)
	var profile := ProfileStore.new()
	profile.setup(save)
	var service := SERVICE.new(profile)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	panel = UI.instantiate()
	viewport.add_child(panel)
	panel.setup(service)
	panel.open()
	graph = panel._graph
	await _settle("01-overview")
	check((graph.dial != null) == ART.enabled(), "requested art set")
	check((panel._folio != null) == ART.enabled(), "header and body use same art set as graph")
	check(panel._gold.get_node("Background").visible != ART.enabled(), "classic frames isolated")
	check(graph.glyphs.size() == CHART.GLYPHS.size(), "all approved symbols")
	check(graph.states.size() == 69 and CHART.LINKS.size() == 78, "original graph")
	check(panel._states.ws4.status == SERVICE.STATUS_NO_GOLD, "connected but short of coins")
	if ART.enabled():
		check(panel._folio.legend.is_visible_in_tree() and panel._folio.progress.value == 0,
			"overview displays state key and actual progress")
		check(panel._folio._totals == PackedInt32Array([62,6,0,0,0]),
			"six exits can be reached but not afforded at zero gold")
		check(DIAL.tone(panel._states.ws4) != DIAL.tone(panel._states.c1), "poor and locked are distinct")
	for dimensions: Vector2i in [Vector2i(960, 540), Vector2i(1920, 1080), Vector2i(1280, 720)]:
		viewport.size = dimensions
		await _settle("02-small" if dimensions.x == 960 else "")
		_check_layout(dimensions)
	save.set_value("village", "coins", 90)
	panel.open()
	check(panel._states.ws4.status == SERVICE.STATUS_READY, "connected and affordable")
	_click("w10")
	check(panel._selected == "w10" and panel._quote.cost == 65, "workshop route intact")
	if ART.enabled():
		var route := PackedStringArray([panel._quote.start])
		for id in panel._quote.path:
			route.append(id)
		check(graph.dial.path == route and "c7" in route, "preview follows the service across both branches")
		check(not panel._folio.legend.visible and panel._requirement.visible, "node details replace legend")
	panel._purchase.pressed.emit()
	await _settle("03-route")
	check(panel._confirming and service.gold() == 90, "preview cannot spend coins")
	panel._purchase.pressed.emit()
	await _settle("04-earned")
	check(service.gold() == 25 and service.node_info("w10").rank == 1, "purchase updates the view once")
	if ART.enabled():
		check(DIAL.tone(panel._states.w10) == DIAL.JADE and DIAL.tone(panel._states.c7) == DIAL.COPPER,
			"lit branches have distinct colours")
		check(graph.dial.path.is_empty(), "preview clears when acquired")
	panel.close()
	await _settle("05-progress")
	if ART.enabled():
		check(panel._folio.progress.value == service.rank_snapshot().size(), "actual lit count")
		check(panel._folio._totals[3] + panel._folio._totals[4] == 10, "lit stars counted across branches")
	var pos: Vector2 = graph.screen_point("c1")
	for i in 5:
		var event := InputEventMouseButton.new()
		event.pressed = true
		event.position = pos
		event.button_index = MOUSE_BUTTON_WHEEL_UP
		graph._gui_input(event)
	check(pos.distance_to(graph.screen_point("c1")) < 0.05, "cursor remains anchored")
	_click("c1")
	await _settle("06-zoom")
	check(panel._selected == "c1", "zoomed glyph is selectable")
	panel.get_node("Overlay/Layout/Header/Overview").pressed.emit()
	check(graph.zoom == 1.0 and graph.pan == Vector2.ZERO, "overview resets pan and zoom")
	panel.close()
	panel.close()
	check(not panel.visible, "return from inspection")
	if ART.enabled():
		check(not graph.dial.is_processing(), "hidden overlay suspends animation")
	print("TALENT_UI checks=", checks, " failures=", failures, " hd2d=", ART.enabled())
	viewport.free()
	quit(int(failures > 0))


func _check_layout(dimensions: Vector2i) -> void:
	var overlay := panel.get_node("Overlay") as Control
	var area := Rect2(Vector2.ZERO, Vector2(dimensions))
	for item: String in ["Title", "Gold", "Back", "Overview"]:
		var node := overlay.get_node("Layout/Header/" + item) as Control
		check(area.encloses(node.get_global_rect()), "header " + item + " in " + str(dimensions))
	var details := overlay.get_node("Layout/Body/Details") as Panel
	check(area.encloses(details.get_global_rect()) and not details.get_global_rect().intersects(graph.get_global_rect()),
		"details do not overlap the stars at " + str(dimensions))
	if ART.enabled():
		var key := panel._folio.legend as Control
		var scroll := details.get_node("Scroll") as ScrollContainer
		check(scroll.get_global_rect().encloses(key.get_global_rect()), "entire key fits at " + str(dimensions))
	var spot := Rect2(Vector2.ZERO, graph.size)
	for id: String in CHART.NODES:
		var position: Vector2 = graph.screen_point(id)
		check(spot.has_point(position) and graph._hit(position) == id, "star " + id + " at " + str(dimensions))


func _click(id: String) -> void:
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = graph.screen_point(id)
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		graph._gui_input(click)


func _settle(tag: String) -> void:
	for i in 4:
		await process_frame
	if frames_dir.is_empty() or tag.is_empty():
		return
	await RenderingServer.frame_post_draw
	var shot := viewport.get_texture().get_image()
	check(shot.save_png(frames_dir.path_join("talents-" + tag + ".png")) == OK, "write " + tag)
