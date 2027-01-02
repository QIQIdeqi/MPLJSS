extends SceneTree
## Run with -- --migration-test. Also works as an external script against the PCK.
## Production V5 stages and interact handler. Travel, ward kills, event takeover
## and paired sites are fixtures. Covers layout and state, not rendered pixels.
const STEP := 1.0 / 60.0
const ICON := preload("res://ui/story_ui/quest_target.svg")
var checks := 0
var failed := 0
var field
var g
var world
var badge: TextureRect

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error("STORY_SITE " + label)

func run() -> void:
	if "--migration-test" not in OS.get_cmdline_user_args():
		quit(2)
		return
	for test in [herbs, spring, road, ordinary, clearance]:
		check(await test.call() == true, "%s completed" % test.get_method())
		paused = false
		unload_current_scene()
		await process_frame
		await process_frame
	print("STORY_SITE %d/%d passed" % [checks - failed, checks])
	quit(int(failed > 0))

func enter(id: String, foraged := false, resume: Dictionary = {}) -> void:
	field = load("res://scenes/levels/%s.tscn" % id).instantiate()
	field.save_path = "user://story_site_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	field.field_seed = 27711
	field.save.set_value("trial", "starter", "mist")
	field.save.set_value("trial", "foraged", foraged)
	field.incoming_run = resume
	root.add_child(field)
	current_scene = field
	if not field.hd_view:
		field.hd_view = field.HD_BATTLE.new()
		field.add_child(field.hd_view)
		field.hd_view.attach(field)
	field.process_mode = Node.PROCESS_MODE_DISABLED
	world = field.hd_view.world_view
	world.preview_environment_paused = true
	g = field.quality_gathering
	badge = g.landmarks.story_badge
	check(field.startup_complete and field.startup_error.is_empty(), id + " starts")
	tick()
	tick() # First tick may only place a new spring or road sample.

func tick() -> void:
	world.update_view(0.0)
	g._physics_process(STEP)
	g.landmarks._process(STEP)

func approach(i: int, distance := 60.0) -> void:
	field.player.position = g.sites[i].position - Vector2.RIGHT * distance
	tick()

func interact() -> void:
	var action := InputEventAction.new()
	action.action = &"interact"
	action.pressed = true
	g._input(action)

func marked(i: int) -> bool:
	var dot: Vector2 = world.screen_at(g.sites[i].position, 0.26)
	var box := badge.get_global_rect()
	var count := 0
	for item in g.landmarks.find_children("*", "TextureRect", true, false):
		if item.texture == ICON and item.is_visible_in_tree():
			count += 1
	var clear := not box.intersects(g.route.occupied_rect())
	for nameplate: Label in g.labels:
		if nameplate.is_visible_in_tree() and box.intersects(nameplate.get_global_rect()):
			clear = false
	return (g.story_site_index() == i and badge.is_visible_in_tree() and count == 1
		and badge.texture == ICON and badge.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and box.size == Vector2(34,34) and g.layer.get_global_rect().encloses(box) and clear
		and absf(box.get_center().x - dot.x) < 2 and box.end.y < dot.y)

func untracked() -> bool:
	return g.story_site_index() == -1 and not badge.is_visible_in_tree()

func herbs() -> bool:
	enter("greyford_01")
	var moss: Vector2 = g.sites[0].position
	check(g.first_trip and field._gate_walk_clear(field.player.position, moss), "reachable seeded first site")
	approach(0, 180)
	var here: Vector2 = field.player.position
	g.sites[2].position = here + Vector2.LEFT * 125
	var before: Dictionary = g.snapshot()
	for size in [Vector2i(960,540), Vector2i(1280,720)]:
		root.content_scale_size = size
		for angle in 3:
			world.view_angle = angle
			tick()
			check(marked(0), "only first moss at %s angle %d" % [size, angle])
	check(g.snapshot() == before and g.labels[2].visible and g.route.get_node("TaskCompass").visible,
		"same material in view, route and sites intact")
	g.sites[2].erase("position")
	world.camera.rotate_object_local(Vector3.UP, PI)
	g.landmarks._process(STEP)
	check(world.camera.is_position_behind(world.surface_at(moss)) and not badge.is_visible_in_tree(),
		"no mirrored target behind the camera")
	tick()
	world.camera.translate_object_local(Vector3.RIGHT * 25)
	g.landmarks._process(STEP)
	check(not badge.is_visible_in_tree(), "no clamped offscreen icon")
	var ev = field.world_events
	var original := [ev.state, ev.kind]
	ev.state = ev.State.ACTIVE
	ev.kind = ev.C.Kind.INTERACT
	ev.interaction = {"action":"recover"}
	tick()
	check(untracked() and "回收" in g.route.text, "active event owns navigation")
	ev.interaction.clear()
	ev.state = original[0]
	ev.kind = original[1]
	tick()
	check(marked(0), "route restored after event")
	field.player.locked = true
	tick()
	check(not badge.is_visible_in_tree(), "control lock hides icon")
	field.player.locked = false
	field.player.position = Vector2(6400,3600)
	field._physics_process(STEP)
	for i in 8:
		await process_frame
		field._stream()
		if not field.chunks.has(field.chunk_at(moss)):
			break
	tick()
	check(not field.chunks.has(field.chunk_at(moss)) and not badge.is_visible_in_tree(), "unloaded site")
	field.player.position = here
	field._physics_process(STEP)
	approach(0, 61)
	interact()
	check(not g.sites[0].get("harvested", false), "outside reach")
	approach(0)
	check(marked(0), "same target after streaming back")
	var plate = g.labels[0]
	check(plate.key_view.is_visible_in_tree() and plate.key_view.text == g.BINDINGS.label("interact")
		and plate.text.begins_with("采集") and plate.key_view.position.x >= 4
		and plate.key_view.position.x + plate.key_view.size.x <= plate.size.x - 4
		and not g.route.get_node("TaskCompass").visible, "bound harvest prompt at reach")
	interact()
	check(untracked(), "harvest immediately removes badge before next physics tick")
	interact()
	var per_site: int = 1 + g.EXTRA_PER_SITE
	check(g.sites[0].harvested and not g.labels[0].visible and field.run_manager.ledger.total() == per_site,
		"no duplicate harvest")
	tick()
	approach(1)
	check(marked(1), "marker transfers to guarded vein")
	interact()
	check(not g.sites[1].get("harvested", false) and "驱散" in g.labels[1].text
		and not g.labels[1].key_view.visible, "guard blocks collection without offering a dead key")
	for i in g.WATCH_GOAL:
		g.defeated({}, field.player.position)
	tick()
	check(g.labels[1].key_view.visible and g.labels[1].text.begins_with("采集"), "clear guard exposes the real harvest action")
	interact()
	tick()
	var state: Dictionary = field.quality_checkpoint_record(field.capture_run()).state.duplicate(true)
	var dew: Vector2 = g.sites[2].position
	unload_current_scene()
	await process_frame
	enter("greyford_01", false, state)
	check(g.sites[2].position == dew and field.run_manager.ledger.total() == 2 * per_site, "checkpoint restores dew and both samples")
	for step in 3:
		approach(2)
		check(marked(2), "dew leg %d" % step)
		var previous: Vector2 = g.sites[2].position
		interact()
		if step < 2:
			tick()
			check(g.trace == step + 1 and g.sites[2].position != previous, "dew retargets")
	var page = field.get_node("Interface/NovicePage")
	page.identify("gel_bead")
	check(paused and g.first_trip and field.run_manager.ledger.total() == 2 * per_site, "wrong sample does not finish the errand")
	page.identify("dew")
	tick()
	check(untracked(), "completed bundle")
	check(not paused and field.save.get_value("trial","bundle",false) and field.run_manager.ledger.total() == 2 * per_site + 1,
		"dew inspection succeeds once")
	return true

func spring() -> bool:
	enter("greyford_01", true)
	approach(0, 150)
	check(untracked(), "no spring while looking for other clues")
	approach(0)
	check(marked(0), "first investigation of the spring")
	field.save.set_value("trial","spring","pure")
	tick()
	check(untracked(), "optional spring")
	return true

func road() -> bool:
	enter("trade_road_02", true)
	approach(0, 170)
	g.sites[1].position = field.player.position + Vector2.LEFT * 55
	tick()
	check(marked(0), "shale only, even beside usable scrap")
	check("采集" in g.labels[1].text, "ordinary scrap prompt")
	field.save.set_value("trial","road_report",true)
	tick()
	check(untracked(), "already reported")
	field.save.erase_section_key("trial","road_report")
	field.portal_ready = true
	tick()
	check(untracked(), "boss gate takes priority")
	field.portal_ready = false
	approach(0)
	interact()
	tick()
	check(untracked(), "collected stone sample")
	check(g._road_sampled(), "stone was collected")
	return true

func ordinary() -> bool:
	enter("greyford_wilds")
	g.target = g.material_ids[0]
	approach(0)
	check(untracked(), "material search in the wilds")
	check(g.status.is_visible_in_tree() and "采集" in g.labels[0].text, "ordinary search and prompt remain")
	return true

# Same reachable target and stationary camera; only the HUD/label geometry
# changes. A visibility-only assertion would miss overlap or side oscillation.
func clearance() -> bool:
	enter("greyford_01")
	var moss: Vector2 = g.sites[0].position
	world.view_angle = 1
	for spec in [[960,540,180,215], [960,540,180,220], [1280,720,360,190], [1280,720,360,220]]:
		root.content_scale_size = Vector2i(spec[0],spec[1])
		var start: Vector2 = moss - Vector2.RIGHT.rotated(deg_to_rad(spec[3])) * spec[2]
		check(field.lab_can_walk(start,20) and field._gate_walk_clear(start,moss), "reachable %s" % str(spec))
		field.player.position = start
		tick()
		tick()
		var dot: Vector2 = world.screen_at(moss,0.26)
		var rect := badge.get_rect()
		var stable := true
		for j in 8:
			tick()
			stable = stable and badge.is_visible_in_tree() and rect == badge.get_rect()
			for area in g.landmarks._occupied:
				if rect.intersects(area):
					stable = false
		check(stable and rect.size == Vector2(34,34) and g.layer.get_global_rect().encloses(rect)
			and absf(rect.get_center().x - dot.x) <= 94 and rect.end.y < dot.y, "clear above site for eight frames %s" % str(spec))
		var approaching := true
		for distance in range(spec[2],109,-5):
			field.player.position = moss - Vector2.RIGHT.rotated(deg_to_rad(spec[3])) * distance
			tick()
			if not badge.is_visible_in_tree():
				approaching = false
		check(approaching, "no blank during approach %s" % str(spec))
	return true
