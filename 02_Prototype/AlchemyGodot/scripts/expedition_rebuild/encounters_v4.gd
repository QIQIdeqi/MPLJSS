extends "res://scripts/expedition_rebuild/encounters_v3.gd"
## Larger outdoor POIs get iterated battle beats, not an area multiplier on
## enemy counts. Existing level scaling, activation, loot and region state stay
## with the v3 director and Field.

const WIDE_SIDE := 540.0
const WIDE_LENGTH := 720.0
const WIDE_PACK_GAP := 245.0
const WIDE_PACING_RADIUS := 510.0
const WIDE_NEARBY_LIVE_LIMIT := 5
const RETREAT_WIDTH := 68.0
const RETREAT_DEPTH := 165.0


func _add_areas(map: Dictionary) -> void:
	var standard: Array[Dictionary] = []
	for area: Dictionary in map.get("areas", []):
		if not _is_wide_poi(area):
			standard.append(area)
	super._add_areas({"areas": standard})
	for area: Dictionary in map.get("areas", []):
		if _is_wide_poi(area):
			_plan_wide_poi(area, map)


func _is_wide_poi(area: Dictionary) -> bool:
	if _is_safe_area(area) or area.get("kind", "") not in ["field", "hub"]:
		return false
	var rect: Rect2 = area.rect
	return minf(rect.size.x, rect.size.y) >= WIDE_SIDE and maxf(rect.size.x, rect.size.y) >= WIDE_LENGTH


func _sample(path: PackedVector2Array, spacing: float, offset: float) -> PackedVector2Array:
	# Preserve opening sampling (56 px). Stretched links do not become rows
	# of walls of mobs, especially in tight tunnels and crossings.
	if spacing >= ROUTE_PACK_SPACING + 40.0:
		spacing = maxf(spacing, 490.0)
	elif spacing >= ROUTE_PACK_SPACING:
		spacing = maxf(spacing, 405.0)
	return super._sample(path, spacing, offset)


func _plan_wide_poi(area: Dictionary, map: Dictionary) -> void:
	var rect: Rect2 = area.rect
	var at: Vector2 = area.get("center", rect.get_center())
	var id := String(area.id)
	var axis := _approach_axis(area, map)
	var cross := axis.orthogonal()
	var length := absf(axis.x) * rect.size.x + absf(axis.y) * rect.size.y
	var width := absf(cross.x) * rect.size.x + absf(cross.y) * rect.size.y
	# Two or three distinct depth bands. Only an exceptionally long,
	# passable place can support a fourth; no catch-up spawn when skipping.
	var desired := clampi(floori(length / 355.0), 2, 4)
	var step := clampf(length / (desired + 1.0), 270.0, 375.0)
	var placed: Array[Vector2] = []
	# Valid existing approach packs can play the role of a beat. Don't add a
	# new pack beside them just because the map is bigger.
	for group: Dictionary in _groups.values():
		if group.pack_role not in ["route", "flank"] or not rect.grow(-55.0).has_point(group.center):
			continue
		if group.section != area.get("section", "") or _close_to_any(group.center, placed, WIDE_PACK_GAP):
			continue
		var position: Vector2 = group.center
		var retreat := _retreat_position(position, axis)
		if retreat.is_finite():
			_mark_beat(group, id, "side" if group.pack_role == "flank" else "front", retreat)
			placed.append(position)
	for band in desired:
		if placed.size() >= desired:
			break
		var depth := (float(band) - float(desired - 1) * 0.5) * step
		var center := at + axis * depth
		# Try a different lateral lane before abandoning a band where a
		# landmark island obstructs the center. Preserve room to leave.
		var parity := -1.0 if posmod(band + hash(id), 2) == 0 else 1.0
		var side := minf(width * 0.21, 155.0)
		var lateral := [0.0, parity * side, -parity * side, parity * side * 1.55]
		for offset: float in lateral:
			var candidate := _snap(center + cross * offset, 82.0)
			if not candidate.is_finite() or not rect.grow(-45.0).has_point(candidate) or _close_to_any(candidate, placed, WIDE_PACK_GAP):
				continue
			var retreat := _retreat_position(candidate, axis)
			if not retreat.is_finite() or not rect.grow(72.0).has_point(retreat):
				continue
			var pack_id := "wide:%s:%d" % [id, band]
			var side_beat := absf(offset) >= 90.0
			_add_anchor(pack_id, candidate, area, "flank" if side_beat else "route", id, axis)
			if not _groups.has(pack_id):
				continue
			var group: Dictionary = _groups[pack_id]
			group.spread = 152.0 if side_beat else 205.0
			_mark_beat(group, id, "side" if side_beat else "depth", retreat)
			placed.append(candidate)
			break


func _mark_beat(group: Dictionary, poi_id: String, beat: String, retreat: Vector2) -> void:
	group.wide_poi = poi_id
	group.beat = beat
	group.retreat = retreat


func _approach_axis(area: Dictionary, map: Dictionary) -> Vector2:
	var rect: Rect2 = area.rect
	var fallback := Vector2.RIGHT if rect.size.x >= rect.size.y else Vector2.DOWN
	var mouths: Array[Vector2] = []
	for raw in map.get("paths", []):
		if not raw is Dictionary:
			continue
		var path := _polyline(raw)
		if path.size() < 2:
			continue
		if raw.get("a", "") == area.id:
			mouths.append(path[0])
		elif raw.get("b", "") == area.id:
			mouths.append(path[-1])
	var best := 0.0
	var axis := fallback
	for a in mouths:
		for b in mouths:
			var distance := a.distance_squared_to(b)
			if distance > best:
				axis = a.direction_to(b)
				best = distance
	var at: Vector2 = area.get("center", rect.get_center())
	if _entry_point.is_finite() and axis.dot(_entry_point.direction_to(at)) < 0.0:
		axis = -axis
	return axis


func _close_to_any(at: Vector2, others: Array[Vector2], clearance: float) -> bool:
	for other in others:
		if at.distance_squared_to(other) < clearance * clearance:
			return true
	return false


func _retreat_position(at: Vector2, axis: Vector2) -> Vector2:
	var side := axis.orthogonal()
	# A beat needs a walkable apron and a clear escape line at least a short
	# dodge away. Try alternate exits when the long axis faces a bend.
	for direction: Vector2 in [-axis, axis, side, -side, (-axis + side).normalized(), (-axis - side).normalized()]:
		var target := at + direction * RETREAT_DEPTH
		var flank := direction.orthogonal() * (RETREAT_WIDTH * 0.5)
		if not _valid_land(target):
			continue
		if _lane_clear(at, target, 13.0) and _lane_clear(at + flank, target + flank, 9.0) 				and _lane_clear(at - flank, target - flank, 9.0):
			return target
	return Vector2.INF


func _lane_clear(from: Vector2, to: Vector2, clearance: float) -> bool:
	var samples := maxi(1, ceili(from.distance_to(to) / 12.0))
	for i in range(samples + 1):
		if not field.lab_can_walk(from.lerp(to, float(i) / samples), clearance):
			return false
	return true


func _nearby(group: Dictionary, at: Vector2) -> bool:
	if not super._nearby(group, at):
		return false
	# Exploring/running through a POI never arms every neighboring group.
	# Preserve room for a flank, but hold the next beat until some of the
	# preceding pack is dead or the player has committed to a different exit.
	if not group.has("wide_poi") or group.state == "warning":
		return true
	var local_lives := 0
	for other: Dictionary in _groups.values():
		if other.get("wide_poi", "") != group.wide_poi or other.state != "active":
			continue
		var center: Vector2 = other.center
		if at.distance_to(center) < WIDE_PACING_RADIUS and at.distance_to(group.center) + 170.0 >= at.distance_to(center):
			local_lives += int(other.alive)
	return local_lives <= WIDE_NEARBY_LIVE_LIMIT


func _valid_position(at: Vector2, player_at: Vector2, chosen: Array) -> bool:
	if not super._valid_position(at, player_at, chosen):
		return false
	# Leave a marked escape apron clear, even if an adjacent pack's
	# elongated band would otherwise scatter into it.
	for group: Dictionary in _groups.values():
		if group.has("retreat"):
			var retreat: Vector2 = group.retreat
			if at.distance_squared_to(retreat) < 66.0 * 66.0:
				return false
	return true


func encounter_anchors() -> Array[Dictionary]:
	var result := super.encounter_anchors()
	for anchor: Dictionary in result:
		var group: Dictionary = _groups[anchor.id]
		if group.has("wide_poi"):
			anchor.wide_poi = group.wide_poi
			anchor.beat = group.beat
			anchor.retreat = group.retreat
	return result
