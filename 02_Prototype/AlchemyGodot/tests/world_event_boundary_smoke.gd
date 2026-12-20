extends SceneTree
## Production field + native ground mesh; no renderer required.
const LEGACY := preload("res://tests/legacy_battle_fixture.gd")
const FIXTURE := preload("res://tests/event_gate_fixture.gd")
const GEN := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const BIG := preload("res://scripts/expedition_rebuild/major_territory_v5.gd")
var errors := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(label)

func stage(id: String) -> Node2D:
	var field := LEGACY.make_legacy() if id == "greyford_01" else \
		(load("res://scenes/levels/" + id + ".tscn") as PackedScene).instantiate()
	field.field_seed = 26
	field.save_path = "user://boundary_qa_%d.cfg" % OS.get_process_id()
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	field.stage_active = true
	return field

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var field := stage("greyford_01")
	await process_frame
	if not is_instance_valid(field.hd_view):
		field.hd_view = field.HD_BATTLE.new()
		field.add_child(field.hd_view)
		field.hd_view.attach(field)
	var at := FIXTURE.clear_center(field, Vector2i.ZERO)
	field.player.position = at
	field.update_camera(0.0)
	var world = field.hd_view.world_view
	world.update_view(0.0)
	var w = field.world_events
	w.offer(at)
	w.kind = w.C.Kind.WAVES
	w.view._process(0.0)
	w.view._draw_world()
	check(w.view._native_rings.size() == 2 and w.view._native_rings[0].has("lines"), "preview alongside F reach")
	check(w.interact() and w.state == w.State.ACTIVE, "F starts event")
	w.view._process(0.0)
	w.view._draw_world()
	check(w.view._outline.size() == 256 and w.view._dashes.is_empty(), "one continuous boundary")
	check(is_equal_approx(world.event_ring_mesh.get_aabb().size.x, 2.0 * (w.activity_range()+1.2) * world.UNITS_PER_PIXEL), "true world diameter and thin fringe")
	check(world.event_ring_geometry.visible and world.event_ring_material.depth_test == BaseMaterial3D.DEPTH_TEST_DEFAULT and world.event_ring_material.render_priority < world.ground_effect_overlay.mesh.material.render_priority, "depth-tested below combat")
	field.player.position = at + Vector2.RIGHT * (w.activity_range()+1.0)
	w.tick(0.01)
	w.view._process(0.0)
	w.view._draw_world()
	check(not world.event_ring_geometry.visible, "range disappears on departure")
	field.queue_free()
	await process_frame
	field = stage("greyford_wilds")
	w = field.world_events
	check(w.activity_outline()[0].distance_to(w.center) == 860.0, "ordinary Wilds range")
	for macro in [Vector2i.ZERO, Vector2i.RIGHT]:
		var site: Dictionary = field._load_chunk(GEN.major_key(26, macro)).sites[0]
		field.player.position = site.position
		w.tick(0.0)
		check(w.interact() and w.state == w.State.ACTIVE, "activate major area")
		var lines: PackedVector2Array = w.activity_outline()
		for pad: Vector2 in site.placements:
			var tip: Vector2 = pad + site.position.direction_to(pad) * (float(site.get("pad_radius", BIG.PAD_RADIUS)) + w.MAJOR_ACTIVITY_MARGIN)
			if site.bounds.has_point(tip) and not w._at_peripheral_event(tip):
				var nearest := INF
				for p in lines:
					nearest = minf(nearest, tip.distance_to(p))
				check(nearest < 25.0, "perimeter includes each actual pad")
		var correct := not lines.is_empty()
		for p in lines:
			var bounds: Rect2 = site.bounds
			var at_handoff := false
			for other: Dictionary in w._chunks.get(w.coord, []):
				if not other.major and not w._spent.has(other.id) and absf(p.distance_to(other.position) - w.OTHER_EVENT_HANDOFF) < 1.0:
					at_handoff = true
			if bounds.grow(-1.0).has_point(p) and not at_handoff:
				correct = correct and absf(BIG.clearance(site, p)-w.MAJOR_ACTIVITY_MARGIN) < 1.0
		check(correct, "actual hub, roads, districts and chunk boundary")
		if w.kind == w.C.Kind.SECTORS:
			field.player.position = w.targets[0]
			w.tick(0.1)
			var areas: Array[Rect2] = w.pursuit_areas()
			var edges: Array[PackedVector2Array] = [w.BOUNDARY.box(areas[0])]
			var dashes: PackedVector2Array = w.BOUNDARY.segments(edges, true)
			check(dashes.size() > 8 and dashes[1] != dashes[2], "dashed rather than solid")
			check(areas.size() == 1 and areas[0].get_center() == w.targets[0] and areas[0].size == Vector2.ONE * 1236.0, "one real expanded leash for live squad")
			for e in w.mobs("sector"):
				field.damage_enemy(e, 99999)
			check(w.pursuit_areas().is_empty(), "no dead squad outline")
		else:
			check(w.pursuit_areas().is_empty(), "no invented pursuit leash")
		w.finish(false, "验证")
		w.tick(4.0)
	print("EVENT BOUNDARIES %d/%d" % [checks-errors, checks])
	quit(1 if errors else 0)
