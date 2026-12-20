extends RefCounted
## Only for unrelated end-to-end fixtures that need an opened gate.
const P := preload("res://scripts/world_events/placement.gd")
const C := preload("res://scripts/world_events/catalog.gd")

static func open(field: Node2D) -> bool:
	if field.has_method("is_campaign_stream"):
		var start_key: Vector2i = field.chunk_at(field.player.position)
		for n in range(18):
			var key := start_key + Vector2i(n, 0)
			var region: Dictionary = field._load_chunk(key)
			if region.is_empty(): continue
			var at: Vector2 = region.start
			field.player.position = at
			if field.on_world_event_completed(key, at):
				return field.portal_ready
		return false
	var start: Vector2 = field.player.position
	var zone: Vector2i = field.chunk_at(start)
	for i in range(18):
		var site := clear_center(field, zone + Vector2i(i, 0))
		if not site.is_finite():
			continue
		field.on_world_event_completed(field.chunk_at(site), site)
		if field.portal_ready:
			return true
	return false

static func clear_center(field: Node2D, chunk: Vector2i, radius := P.ARENA) -> Vector2:
	var center := (Vector2(chunk) + Vector2(0.5, 0.5)) * Vector2(field.layout_preset.chunk_size)
	field.player.position = center
	if not field.stream_field():
		return Vector2.INF
	var layout: Dictionary = field.infinite_layout.active_chunks[chunk]
	for r in [0.0, 32.0, 72.0, 120.0, 163.0, 190.0]:
		for i in 12:
			var at: Vector2 = center + Vector2.from_angle(float(i) * TAU / 12.0) * r
			if _valid_center(field, layout, at, radius):
				return at
	var inset: Rect2 = layout.bounds.grow(-minf(radius, P.ARENA) - 12.0)
	for y in range(ceili(inset.position.y), floori(inset.end.y) + 1, 38):
		for x in range(ceili(inset.position.x), floori(inset.end.x) + 1, 38):
			var at := Vector2(x, y)
			if _valid_center(field, layout, at, radius):
				return at
	return Vector2.INF


static func _valid_center(field: Node2D, layout: Dictionary, at: Vector2, radius: float) -> bool:
	if not P.footprint_clear(layout, at, radius) or not P.clear_of_existing(field, at, minf(P.ARENA, radius)):
		return false
	return not is_equal_approx(radius, P.INTERACT_ARENA) \
		or not P.plan_sites(field, at, C.Kind.INTERACT).is_empty()
