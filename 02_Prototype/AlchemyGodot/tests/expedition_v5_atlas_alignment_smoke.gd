extends SceneTree
## Wilds survey must agree with the actual world grid after streaming in either
## axis, and must not inherit the legacy combat HUD marker's projection.
const WILDS := "res://scenes/expedition_rebuild/greyford_wilds.tscn"
const Atlas := preload("res://scripts/expedition_rebuild/atlas_v5.gd")
const C := preload("res://scripts/world_events/catalog.gd")

var total := 0
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, why: String) -> void:
	total += 1
	if not ok:
		errors += 1
		printerr("V5_ATLAS_FAIL ", why)

func run() -> void:
	var field := (load(WILDS) as PackedScene).instantiate()
	field.field_seed = 26
	field._seed_prepared = true
	field.stage_active = false
	root.add_child(field)
	current_scene = field
	await process_frame
	check(field.startup_complete, "load actual Wilds entry")
	if not field.startup_complete:
		quit(1)
		return
	field.set_physics_process(false)
	field.stage_active = true
	var atlas: Atlas = field.topology_ui
	var hud: Control = field.get_node("Interface/CombatHUD")
	var runtime: Variant = field.world_events
	var frame := Rect2(6, 6, 188, 104)
	for key: Vector2i in [Vector2i(-1, -2), Vector2i(2, 1)]:
		var chunk: Dictionary = field._load_chunk(key)
		var grid: Dictionary = chunk.grid
		var at: Vector2 = chunk.start
		runtime.set_chunk_sites(key, [{"id":"alignment_test", "position":at, "kind":C.Kind.WAVES, "radius":221.0}])
		field.player.position = at + Vector2(-156.0, 124.0)
		field.active_key = key
		atlas._register_active()
		# Profile planning is now prefetched; simulate the actual update
		# without taking the close-range fallback or faking a marker.
		for i in 180:
			runtime.tick(0.0)
			if runtime.has_navigation_marker() and runtime.center.is_equal_approx(at):
				break
			await process_frame
		check(runtime.has_navigation_marker(), "real event becomes tracked in signed chunk %s" % key)
		var marks: Array[Dictionary] = runtime.markers().filter(func(entry: Dictionary) -> bool:
			return entry.get("position", Vector2.INF) == at and entry.get("chunk") == key)
		check(marks.size() == 1, "event projection receives actual world point and signed chunk")
		if marks.size() != 1:
			continue
		check(hud.world_event_minimap_marker().is_empty(), "legacy second overlay cannot draw its stale wrong-position badge")
		var page: Dictionary = atlas._survey[key]
		var page_world: Rect2 = page.world
		check(page_world.position == grid.origin, "rendering texture and collision grid share world origin")
		var pixel_size: Vector2 = page.picture.get_size()
		var grid_cell: Vector2i = Vector2i(((at - page_world.position) / page_world.size * pixel_size).floor())
		var image: Image = page.picture.get_image()
		check(image.get_pixelv(grid_cell).a > .95, "event world position lands on actual walkable terrain pixel")
		var source := atlas._minimap_source(frame)
		var exposed := page_world.intersection(source)
		var draw_rect := Atlas._map_rect(exposed, source, frame)
		var normalized_from_texture := (at - exposed.position) / exposed.size
		var terrain_coordinate := draw_rect.position + normalized_from_texture * draw_rect.size
		var marker_coordinate := Atlas._map_at(marks[0].position, source, frame)
		check(source.has_point(at) and terrain_coordinate.is_equal_approx(marker_coordinate),
			"drawn event anchor equals terrain pixel after source clipping")
		check((marker_coordinate - frame.get_center()).is_equal_approx(Vector2(156, -124) * (frame.size.y / source.size.y)),
			"undersized frame preserves world distance and direction")
		var edge_target := source.end + Vector2(460, 160)
		var pin := atlas._compact_gate_pin(edge_target, source, frame)
		check(not pin.is_empty() and frame.has_point(pin.point), "distant discovered Boss target has a visible edge pin")
		check((pin.point - frame.get_center()).normalized().dot(pin.heading) > .999,
			"pin respects map projection bearing")
		check(atlas._compact_gate_pin(at, source, frame).is_empty(),
			"nearby Boss target uses actual world position instead of edge pin")
		runtime.retire_chunk(key)
	# Exercise the same shared targeting layer the actual V5 HUD draws,
	# without depending on the random choice of gate terrain in this seed.
	var key := Vector2i.ZERO
	var start: Vector2 = field.chunks[key].start
	field.place_player_for_gate(start)
	field.active_key = key
	for kind in C.TITLES.size():
		check(Atlas.map_event_art(kind) == Atlas.EVENT_ART[kind],
			"world event kind %s has explicit unique map artwork" % kind)
	check(Atlas.EVENT_ART.size() == 7 and Atlas.map_event_art(-1) == "event",
		"all seven event types plus unknown fallback")
	for key_name: String in Atlas.MAP_ART_KEYS:
		var icon := atlas._map_art.get(key_name) as Texture2D
		check(icon != null and icon.get_width() >= 16 and icon.get_width() == icon.get_height(),
			"valid packaged image for map art " + key_name)
	var material_at := start + Vector2(180,60)
	var scrap_at := start + Vector2(-150,-80)
	var survey_extent := Rect2(start-Vector2.ONE*450,Vector2.ONE*900)
	field.spawn_material_drop(material_at,"ember_core",1,false)
	field.spawn_material_drop(scrap_at,"dew",1,false)
	var survey_marks := atlas._map_marks(survey_extent,true)
	check(survey_marks.any(func(mark:Dictionary)->bool: return mark.art == "collect" and mark.at == material_at),
		"grounded rare material has its true world coordinate")
	check(not survey_marks.any(func(mark:Dictionary)->bool: return mark.art == "collect" and mark.at == scrap_at),
		"ordinary materials, experience and currency do not become map clutter")
	field.material_drops[0].magnet_speed = 500.0
	check(not atlas._map_marks(survey_extent,true).any(func(mark:Dictionary)->bool: return mark.art == "collect"),
		"material no longer has a pin once player is attracting it")
	field.material_drops[0].magnet_speed = 0.0
	check(not atlas._map_marks(Rect2(start-Vector2.ONE*30,Vector2.ONE*60),false).any(
		func(mark:Dictionary)->bool: return mark.art == "collect"),
		"same source clipping for atlas loot")
	var fake_gate := {"id":"atlas_test_gate", "kind":"boss", "key":key,
		"position":start + Vector2(770.0, -870.0), "label":"首领门", "style":0, "identity":0, "material":"earth_core"}
	field.boss_gates[key] = fake_gate
	atlas._register_active()
	atlas._update_boss_guide()
	check(not atlas._boss_guide.caption.visible and not atlas._boss_guide.orbit.visible,
		"prospective unseen gates never leak into the visible HUD")
	field._refresh_location()
	atlas._update_boss_guide()
	check(atlas._boss_guide.caption.visible and atlas._boss_guide.orbit.visible and atlas._boss_guide.edge_point.is_finite(),
		"entering gate's chunk immediately shows shared offscreen pointer and caption")
	check(not atlas._boss_guide.button.visible, "guide does not enable interaction at a distance")
	atlas.toggle_atlas()
	atlas._update_boss_guide()
	check(not atlas._boss_guide.caption.visible and not atlas._boss_guide.orbit.visible,
		"map overlay dismisses screen guidance")
	var folder := OS.get_environment("HD_FRAMES")
	if not folder.is_empty() and DisplayServer.get_name() != "headless":
		field.get_node("Interface").show()
		atlas.queue_redraw()
		for i in 4:
			await process_frame
		check(atlas.atlas and atlas.is_visible_in_tree(), "full atlas displayed")
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(folder.path_join("atlas.png")) == OK, "atlas capture")
	field.queue_free()
	await process_frame
	print("V5_ATLAS_ALIGNMENT ", total - errors, "/", total)
	quit(1 if errors else 0)
