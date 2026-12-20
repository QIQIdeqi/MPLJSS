extends SceneTree
## Exercise the production HUD, the V5 input route and signed survey cells.
## Run with -- --migration-test and --hd2d-art or --classic-art. Optional
## HD_FRAMES saves rendered views. No player profiles or simulated rewards.
const ART := preload("res://scripts/hd2d/art_direction.gd")
const LEVELS := preload("res://levels/catalog.tres")
const PRESET := preload("res://levels/preset.gd")
const ENTRY := preload("res://scripts/levels/level_entry.gd")
const CHART := preload("res://scripts/hd2d/cartography/atlas.gd")
const COMPASS := preload("res://ui/combat/apothecary_instrument.gd")
const ATLAS := preload("res://scripts/expedition_rebuild/atlas_v5.gd")
const GEN := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
var viewport := SubViewport.new()
var field
var hud
var directory := ""
var checks := 0
var failures := 0
var rendered := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("MAP_ART " + message)


func _run() -> void:
	if "--migration-test" not in OS.get_cmdline_user_args():
		printerr("Missing --migration-test")
		quit(2)
		return
	rendered = DisplayServer.get_name() != "headless"
	if rendered:
		directory = OS.get_environment("HD_FRAMES").replace("\\", "/")
	if not directory.is_empty() and (not directory.is_absolute_path() or
			DirAccess.make_dir_recursive_absolute(directory) != OK):
		printerr("Invalid HD_FRAMES")
		quit(2)
		return
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	var seen := 0
	for entry: ENTRY in LEVELS.entries:
		if entry.layout is PRESET and entry.level_id != &"patrol_c02":
			if await _stage(entry.scene_path, entry.layout.preview_seed):
				await _campaign(String(entry.level_id))
				seen += 1
			await _leave()
	_check(seen == 10, "five regions and five Boss stages")
	if await _stage("res://scenes/levels/greyford_wilds.tscn", 26, true):
		await _wilds()
	else:
		_check(false, "failed to start V5 stage")
	await _leave()
	viewport.free()
	if rendered:
		# The final Boss music is released by the audio mixer, on its own
		# clock even under --fixed-fps. Follow the combat review's teardown.
		var until := Time.get_ticks_msec() + 320
		while Time.get_ticks_msec() < until:
			await process_frame
	print("MAP_ART checks=", checks, " failures=", failures, " hd2d=", ART.enabled())
	quit(int(failures > 0))


func _stage(path: String, fixed_seed: int, wilds := false) -> bool:
	var scene := load(path) as PackedScene
	field = scene.instantiate() if scene else null
	if not is_instance_valid(field) or not field.has_method("generate_field") or (wilds and not field.has_method("_enter_chamber")):
		_check(false, "stage script failed to load " + path)
		return false
	field.field_seed = fixed_seed
	field.save_path = ""
	if wilds:
		field.from_village_selection = true
	viewport.add_child(field)
	field.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	_check(field.startup_complete, "start " + path)
	if not field.startup_complete:
		return false
	hud = field.get_node("Interface/CombatHUD")
	hud._refresh_traveler(false)
	return true


func _campaign(id: String) -> void:
	if field.has_method("is_campaign_stream"):
		var ui: ATLAS = field.topology_ui
		ui._register_active()
		_check(hud.minimap.visible and ui._survey.has(Vector2i.ZERO), "campaign minimap displays the V5 survey " + id)
		_check(hud.world_event_minimap_marker().is_empty(), "campaign uses only the V5 projection " + id)
		var signed_key := Vector2i.LEFT
		var next: Dictionary = field._load_chunk(signed_key)
		_check(not ui._survey.has(signed_key), "unvisited signed chunk does not appear on campaign survey " + id)
		field.player.position = next.start
		field.active_key = signed_key
		ui._register_active()
		_check(ui._survey.has(signed_key) and ui._survey[signed_key].world.has_point(field.player.position), "signed campaign survey aligns with the hero " + id)
		await _settle(id)
		return
	var boss: bool = field.stage_is_boss
	_check(hud.minimap.visible != boss, "ordinary shown, Boss hidden until return " + id)
	if boss:
		field.victory_return_gate = true
		field.portal_ready = true
		field.ended = true
		hud._refresh_traveler(false)
		_check(hud.minimap.visible and not hud.boss_gate_minimap_marker().is_empty(), "return pin " + id)
		var fit := COMPASS.page_frame(hud.minimap.size, field.MAP.size)
		_check(fit.position.is_equal_approx(hud.map_point(field.MAP.position)), "finite map fit")
	await _settle(id)
	if rendered:
		_check((hud._chart != null) == ART.enabled(), "active chart matches selected art")
		if hud._chart:
			_check(not hud._chart.pages.is_empty(), "visible chunks painted")
			var first: Dictionary = hud._chart.pages.values()[0]
			var cached := first.picture as Texture2D
			await _settle()
			_check(hud._chart.pages.values()[0].picture == cached, "unchanged terrain is cached")
	if not boss and id == "greyford_01":
		field.player.position = Vector2(-1680, 1030)
		field.stream_field()
		await _settle("signed")
		if rendered:
			_check(hud.map_point(field.player.position) == hud.minimap.size * 0.5, "signed map player center")
			if hud._chart:
				for key: Vector2i in hud._chart.pages:
					_check(field.infinite_layout.active_chunks.has(key), "old page released")


func _wilds() -> void:
	var ui: ATLAS = field.topology_ui
	var key := Vector2i.ZERO
	ui._register_active()
	_check(ui._survey.size() == 1 and ui._survey.has(key), "only starting page revealed")
	_check(hud.world_event_minimap_marker().is_empty(), "no second projection")
	await _settle("wilds")
	_toggle()
	_check(ui.atlas and field.world_controls_blocked(), "bound map key opens and blocks movement")
	await _settle("atlas")
	var home: Dictionary = ui._survey[key]
	if ART.enabled():
		var oak: Dictionary = field.chunks[key].landmarks[0]
		_check(ATLAS.RELIEF.landmark_at(home, oak.center) == oak.label, "oak hover uses surveyed obstacle")
		_check(ATLAS.RELIEF.landmark_at(home, field.player.position).is_empty(), "open ground has no obstacle tooltip")
		_check(ATLAS.RELIEF.landmark_at({}, oak.center).is_empty(), "no unvisited landmark reveal")
	var neighbor := Vector2i(-1, 0)
	var chunk: Dictionary = field._load_chunk(neighbor)
	_check(not ui._survey.has(neighbor), "preloading cannot reveal neighbour")
	field.player.position = chunk.start
	field.active_key = neighbor
	ui._register_active()
	_check(ui._survey.has(neighbor) and ui._survey[key].picture == home.picture, "visit and retain")
	var page: Dictionary = ui._survey[neighbor]
	_check(page.world == chunk.bounds and page.picture.get_size() == Vector2(chunk.grid.size),
		"signed world and mask dimensions")
	var frame := Rect2(Vector2.ZERO, hud.minimap.size)
	var source := ui._minimap_source(frame)
	_check(ATLAS._map_at(chunk.start, source, frame).is_equal_approx(frame.get_center()),
		"compact atlas uses player centre")
	for dims: Vector2i in [Vector2i(960, 540), Vector2i(1680, 720), Vector2i(1280, 720)]:
		viewport.size = dims
		await _settle("atlas-%d" % dims.x)
		var plate := CHART.frame(ui.size)
		_check(ui.size == Vector2(dims) and Rect2(Vector2.ZERO, ui.size).encloses(plate),
			"responsive chart " + str(dims))
		_check(ui._chart_source(plate).has_point(field.player.position), "survey includes player")
	var river := _nearest_valley(field.terrain_seed)
	var crossing: Dictionary = field._load_chunk(river)
	field.active_key = river
	field.player.position = crossing.start
	ui._register_active()
	_check(crossing.biome == "valley" and ui._survey.has(river), "survey visits river and crossings")
	await _settle("atlas-river")
	_toggle()
	_check(not ui.atlas and not field.world_controls_blocked(), "bound map key restores controls")
	var hunt := Vector2i(-5, -5)
	field._load_chunk(hunt)
	_check(field.boss_gates.has(hunt), "seeded chamber")
	if field.boss_gates.has(hunt):
		var gate: Dictionary = field.boss_gates[hunt]
		field.active_key = hunt
		field.player.position = gate.position
		field._enter_chamber(gate)
		ui._register_active()
		_check(ui._in_arena and ui._arena_page.world == field._rift_arena, "real arena bounds")
		_check((ui._arena_page.picture.get_width() > 1) == ART.enabled(), "arena art switch")
		_toggle()
		await _settle("atlas-court")
		_toggle()


func _nearest_valley(terrain_seed: int) -> Vector2i:
	for distance in range(1, 5):
		for y in range(-distance, distance + 1):
			for x in range(-distance, distance + 1):
				var k := Vector2i(x, y)
				if GEN.biome_at(terrain_seed, k) == "valley":
					return k
	return Vector2i.ZERO


func _toggle() -> void:
	var press := InputEventKey.new()
	press.pressed = true
	press.physical_keycode = KEY_M
	if InputMap.has_action("world_map"):
		for event: InputEvent in InputMap.action_get_events("world_map"):
			if event is InputEventKey:
				press = event.duplicate()
				press.pressed = true
				break
	field._unhandled_input(press)


func _settle(tag := "") -> void:
	hud.terrain_ink.queue_redraw()
	if field.has_method("draw_authored_minimap"):
		field.topology_ui.queue_redraw()
	if is_instance_valid(field.hd_view):
		field.hd_view._process(0.0)
	for i in 3:
		await process_frame
	if directory.is_empty() or tag.is_empty():
		return
	await RenderingServer.frame_post_draw
	var capture := viewport.get_texture().get_image()
	_check(capture.save_png(directory.path_join("map-" + tag + ".png")) == OK, "saved " + tag)


func _leave() -> void:
	if not is_instance_valid(field):
		return
	if not field.is_inside_tree():
		field.free()
		return
	field.queue_free()
	await process_frame
	await process_frame
