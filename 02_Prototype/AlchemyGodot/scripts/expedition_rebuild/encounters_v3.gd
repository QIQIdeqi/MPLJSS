extends "res://scripts/expedition_lab/encounters.gd"
## V3 uses path and landmark anchors. Rectangles only limit local pack bounds;
## the generated walk mask is the sole authority over where enemies may appear.

const ROUTE_PACK_SPACING := 315.0
const ANCHOR_SEPARATION := 142.0
const ENTRY_PAD := 190.0
const GATE_PAD := 116.0
const NORMAL_RADIUS := 335.0
const CORRIDOR_RADIUS := 258.0
const INTRO_RADIUS := 430.0
const ELITE_RADIUS := 266.0

var _authored_layout: Dictionary
var _area_by_id := {}
var _entry_point := Vector2.INF
var _thresholds: Array[Vector2] = []
var _section := ""
var _parked: Array[Dictionary] = []


func setup(source: Node, map: Dictionary) -> void:
	super.setup(source, {"seed": map.get("seed", 0), "id": map.get("id", "expedition_v3")})
	_authored_layout = map
	_area_by_id.clear()
	_thresholds.clear()
	_parked.clear()
	_section = ""
	_entry_point = _position(map.get("start", Vector2.INF))
	for area: Dictionary in map.get("areas", []):
		_area_by_id[String(area.id)] = area
		if area.get("kind", "") == "entry" and not _entry_point.is_finite():
			_entry_point = area.get("center", (area.rect as Rect2).get_center())
	for gate: Dictionary in map.get("gates", []):
		for key in ["position", "arrival"]:
			var p := _position(gate.get(key, Vector2.INF))
			if p.is_finite():
				_thresholds.append(p)
	# Accept optional hand-authored lures and guard posts using the same
	# contract as derived anchors. Never manufacture a duplicate pack here.
	for spec: Dictionary in map.get("encounters", []):
		_add_spec(spec)
	for elite: Dictionary in map.get("elites", []):
		var spec := elite.duplicate()
		spec.role = "elite"
		_add_spec(spec)
	_add_opening(map)
	_add_landmarks(map)
	_add_paths(map)
	_add_areas(map)
	activate_section(_section_at(_entry_point))


func advance(delta: float) -> void:
	if is_instance_valid(field) and field.player != null:
		activate_section(_section_at(field.player.position))
	super.advance(delta)


func _section_at(at: Vector2) -> String:
	for section: Dictionary in _authored_layout.get("sections", []):
		if (section.bounds as Rect2).has_point(at):
			return String(section.id)
	return String(_find_area(at).get("section", ""))


func activate_section(id: String) -> void:
	if id.is_empty() or id == _section:
		return
	_section = id
	warning_points.clear()
	for group: Dictionary in _groups.values():
		if group.state == "warning" and group.section != id:
			group.state = "idle" if group.wave == 0 else "rest"
			group.points.clear()
			group.remaining = 0.0
	for i in range(owned_enemies.size() - 1, -1, -1):
		var entry := owned_enemies[i]
		var owner := String(entry.get("expedition_section", ""))
		if owner.is_empty() or owner == id:
			continue
		if not is_instance_valid(entry.get("body")) or not field.enemies.has(entry):
			defeat(entry)
			continue
		# Stop feeding remote enemies to Field's target, attack and budget lists.
		# Keeping their same nodes preserves wound/phase state and avoids paying
		# anything on an exit; only a real kill changes the encounter ledger.
		entry.body.hide()
		field.enemies.erase(entry)
		owned_enemies.remove_at(i)
		_parked.append(entry)
	for i in range(_parked.size() - 1, -1, -1):
		var entry := _parked[i]
		if entry.expedition_section != id or not is_instance_valid(entry.get("body")):
			continue
		field.enemies.append(entry)
		entry.body.show()
		owned_enemies.append(entry)
		_parked.remove_at(i)


func encounter_anchors() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for group: Dictionary in _groups.values():
		result.append({"id": group.id, "kind": group.kind, "role": group.pack_role,
			"section": group.section, "position": group.center, "elite": group.elite})
	return result


func _add_spec(spec: Dictionary) -> void:
	var role := String(spec.get("role", "flank"))
	var at := _position(spec)
	var area: Dictionary = _area_by_id.get(String(spec.get("area", spec.get("area_id", ""))), _find_area(at))
	if not at.is_finite() or role in ["safe", "arena"] or _is_safe_area(area):
		return
	var profile := String(spec.get("kind", area.get("id", role)))
	_add_anchor(String(spec.get("id", "%s:%s" % [role, str(at)])),
		at, area, role, profile, _position(spec.get("forward", Vector2.ZERO)))


func _add_opening(map: Dictionary) -> void:
	if not _entry_point.is_finite() or _has_opening():
		return
	var arena: Dictionary = _find_area(_entry_point)
	var candidate := Vector2.INF
	var distance := INF
	# Following the first available approach keeps the opening pack visibly
	# ahead, instead of choosing an annulus around the spawn.
	for raw in map.get("paths", []):
		var path := _polyline(raw)
		for point in _sample(path, 56.0, 36.0):
			var d := point.distance_to(_entry_point)
			if d > ENTRY_PAD + 22.0 and d < distance and _valid_land(point) and not _is_near_gate(point):
				candidate = point
				distance = d
	if not candidate.is_finite():
		for area: Dictionary in _area_by_id.values():
			var center: Vector2 = area.get("center", (area.rect as Rect2).get_center())
			var d := center.distance_to(_entry_point)
			if d > ENTRY_PAD + 22.0 and d < distance and not _is_safe_area(area) and _valid_land(center):
				candidate = center
				distance = d
	if candidate.is_finite():
		var nearest := _find_area(candidate)
		_add_anchor("intro:approach", candidate, nearest if not nearest.is_empty() else arena,
			"intro", "opening", _entry_point.direction_to(candidate))


func _has_opening() -> bool:
	for group: Dictionary in _groups.values():
		if group.pack_role == "intro":
			return true
	return false


func _add_paths(map: Dictionary) -> void:
	var index := -1
	for raw in map.get("paths", []):
		index += 1
		var path := _polyline(raw)
		if path.size() < 2:
			continue
		var kind := String(raw.get("kind", raw.get("type", ""))) if raw is Dictionary else ""
		var width: float = float(raw.get("width", raw.get("min_width", 0.0))) if raw is Dictionary else 0.0
		var id := "p%d" % index
		var widths := PackedFloat32Array()
		if raw is Dictionary:
			var edge := "%s:%s" % [raw.get("a", ""), raw.get("b", "")]
			id = String(raw.get("id", id if edge == ":" else edge))
			widths = PackedFloat32Array(raw.get("widths", []))
		var always_corridor := kind in ["hall", "crypt", "corridor", "dungeon", "choke", "tunnel", "shortcut", "pass"]
		var points := _sample(path, ROUTE_PACK_SPACING + (45.0 if always_corridor else 0.0), 122.0)
		for i in points.size():
			var p := points[i]
			var area := _find_area(p)
			if area.is_empty() and raw is Dictionary:
				area = {"section": raw.get("section", "")}
			if _is_safe_area(area) or _is_near_gate(p) or p.distance_to(_entry_point) < ENTRY_PAD:
				continue
			var segment_idx := _nearest_segment(path, p)
			var local_width: float = widths[segment_idx] if segment_idx < widths.size() else width
			var role := "corridor" if always_corridor or (local_width > 0.0 and local_width <= 160.0) else "route"
			_add_anchor("path:%s:%d" % [id, i], p, area, role,
				String(area.get("id", kind)), path[segment_idx].direction_to(path[segment_idx + 1]))


func _add_landmarks(map: Dictionary) -> void:
	var index := -1
	for landmark: Dictionary in map.get("landmarks", []):
		index += 1
		var id := String(landmark.get("id", str(index)))
		var label := String(landmark.get("kind", landmark.get("type", id)))
		if label.contains("checkpoint") or label.contains("entry") or label.contains("boss") or label.contains("gate"):
			continue
		var at := _position(landmark)
		var area: Dictionary = _area_by_id.get(String(landmark.get("area", landmark.get("area_id", ""))), _find_area(at))
		if not at.is_finite() or _is_safe_area(area) or area.get("kind", "") == "entry":
			continue
		if area.get("kind", "") == "dungeon" and String(landmark.get("module", "")) not in ["gallery_ring", "cistern_cross"]:
			continue
		# The landmark's scenery often occupies the center; search its side
		# forecourt rather than assigning spawns inside the landmark sprite.
		var approach := _entry_point.direction_to(at) if _entry_point.is_finite() else Vector2.RIGHT
		var side := approach.orthogonal()
		if side.length_squared() == 0.0:
			side = Vector2.UP
		if hash(id) & 1:
			side *= -1.0
		var key := "poi:" + id
		for direction in [side, -side, approach]:
			_add_anchor(key, at + direction * 108.0, area, "flank",
				String(area.get("id", label)), direction)
			if _groups.has(key):
				break


func _add_areas(map: Dictionary) -> void:
	for area: Dictionary in map.get("areas", []):
		var kind := String(area.get("kind", ""))
		if _is_safe_area(area) or kind in ["entry", "start"]:
			continue
		var id := String(area.id)
		var rect: Rect2 = area.rect
		var center: Vector2 = area.get("center", rect.get_center())
		var axis := Vector2.RIGHT if rect.size.x >= rect.size.y else Vector2.DOWN
		# Broad POIs have distinct front/mid/rear beats. Narrow dungeon rooms
		# rely on the spine packs; only a named big hall gets an additional beat.
		var breadth := minf(rect.size.x, rect.size.y)
		if kind == "dungeon" and breadth < 360.0:
			continue
		var count := 3 if kind in ["hub", "field"] and breadth >= 410.0 else 1
		var offset := minf(300.0, maxf(rect.size.x, rect.size.y) * 0.25)
		for i in count:
			var local := (float(i) - (count - 1) * 0.5) * offset
			_add_anchor("area:%s:%d" % [id, i], center + axis * local,
				area, "hall" if kind == "dungeon" else "route", id, axis)


func _add_anchor(id: String, point: Vector2, area: Dictionary, role: String,
		profile: String, forward: Vector2) -> void:
	if _groups.has(id) or not point.is_finite() or _is_safe_area(area):
		return
	var center := _snap(point, 92.0 if role in ["corridor", "intro"] else 150.0)
	if not center.is_finite() or center.distance_to(_entry_point) < ENTRY_PAD or _is_near_gate(center):
		return
	if role != "elite":
		for existing: Dictionary in _groups.values():
			if center.distance_to(existing.center) < ANCHOR_SEPARATION + (42.0 if existing.elite else 0.0):
				return
	var spread := 220.0
	match role:
		"intro":
			spread = 124.0
		"corridor":
			spread = 144.0
		"flank", "elite":
			spread = 164.0
		"hall":
			spread = 185.0
	var rect := Rect2(center - Vector2.ONE * (spread + 32.0), Vector2.ONE * (spread + 32.0) * 2.0)
	_register(id, profile, rect, center, role == "elite", false, role == "corridor")
	if _groups.has(id):
		var group: Dictionary = _groups[id]
		group.spread = spread
		group.pack_role = role
		group.forward = forward.normalized() if forward.is_finite() else Vector2.ZERO
		group.section = String(area.get("section", ""))


func _valid_land(at: Vector2) -> bool:
	return at.is_finite() and field.lab_can_walk(at, CLEARANCE)


func _snap(point: Vector2, radius: float) -> Vector2:
	if _valid_land(point) and not _is_near_gate(point):
		return point
	for distance in range(24, int(radius) + 1, 24):
		for spoke in 12:
			var at := point + Vector2.from_angle(float(spoke) * TAU / 12.0) * float(distance)
			if _valid_land(at) and not _is_near_gate(at):
				return at
	return Vector2.INF


func _is_near_gate(at: Vector2) -> bool:
	for gate in _thresholds:
		if at.distance_squared_to(gate) < GATE_PAD * GATE_PAD:
			return true
	return false


func _is_safe_area(area: Dictionary) -> bool:
	return String(area.get("kind", "")) in ["arena", "boss", "safe", "checkpoint"]


func _find_area(point: Vector2) -> Dictionary:
	if not point.is_finite():
		return {}
	var region: Dictionary = {}
	for area: Dictionary in _area_by_id.values():
		var rect: Rect2 = area.rect
		if rect.has_point(point):
			if _is_safe_area(area):
				return area
			if region.is_empty() or rect.get_area() < (region.rect as Rect2).get_area():
				region = area
	return region


func _position(value: Variant) -> Vector2:
	if value is Vector2 or value is Vector2i:
		return Vector2(value)
	if value is Rect2:
		return value.get_center()
	if value is Dictionary:
		for key in ["position", "point", "center", "anchor", "at", "rect"]:
			if value.has(key):
				return _position(value[key])
	return Vector2.INF


func _polyline(raw: Variant) -> PackedVector2Array:
	if raw is Dictionary:
		for key in ["points", "polyline", "curve", "samples", "line"]:
			if raw.has(key):
				return _polyline(raw[key])
		var a: Dictionary = _area_by_id.get(String(raw.get("a", raw.get("from", ""))), {})
		var b: Dictionary = _area_by_id.get(String(raw.get("b", raw.get("to", ""))), {})
		if not a.is_empty() and not b.is_empty():
			return PackedVector2Array([_position(a), _position(b)])
	if raw is Curve2D:
		return raw.get_baked_points()
	if raw is PackedVector2Array:
		return raw
	var result := PackedVector2Array()
	if raw is Array:
		for item in raw:
			var at := _position(item)
			if at.is_finite():
				result.append(at)
	return result


func _sample(path: PackedVector2Array, spacing: float, offset: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	var remaining := offset
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		var length := a.distance_to(b)
		if length < 0.001:
			continue
		while remaining < length:
			result.append(a.lerp(b, remaining / length))
			remaining += spacing
		remaining -= length
	return result


func _nearest_segment(path: PackedVector2Array, point: Vector2) -> int:
	var closest := INF
	var index := 0
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		var d := Geometry2D.get_closest_point_to_segment(point, a, b).distance_squared_to(point)
		if d < closest:
			closest = d
			index = i - 1
	return index


func _nearby(group: Dictionary, at: Vector2) -> bool:
	if not _section.is_empty() and not String(group.section).is_empty() and group.section != _section:
		return false
	var radius := NORMAL_RADIUS
	match String(group.pack_role):
		"intro":
			radius = INTRO_RADIUS
		"corridor":
			radius = CORRIDOR_RADIUS
		"elite":
			radius = ELITE_RADIUS
		"flank":
			radius = 270.0
	if at.distance_squared_to(group.center) > radius * radius:
		return false
	# A silhouette can't be understood behind a solid wall. Check the same
	# walk mask at regular intervals, not a parallel rectangle or nav graph.
	return _readable_approach(at, group.center)


func _readable_approach(from: Vector2, to: Vector2) -> bool:
	var steps := maxi(1, ceili(from.distance_to(to) / 28.0))
	for i in range(1, steps + 1):
		if not field.lab_can_walk(from.lerp(to, float(i) / steps), 7.0):
			return false
	return true


func _recipe(group: Dictionary) -> Array[int]:
	var role := String(group.pack_role)
	if role == "elite":
		return super._recipe(group)
	if role == "intro":
		return [ENEMY.Kind.SKELETON, ENEMY.Kind.SLIME, ENEMY.Kind.SKELETON,
			ENEMY.Kind.SLIME, ENEMY.Kind.SKELETON]
	var result: Array[int] = super._recipe(group)
	var level: int = group.level
	if role == "corridor":
		result.clear()
		for i in clampi(3 + int(float(level - 1) / 3.0), 3, 5):
			result.append(ENEMY.Kind.SKELETON if i % 3 < 2 else ENEMY.Kind.WOLF)
	else:
		var count := clampi(6 + int(float(level - 1) / 2.0), 6, 11)
		if role == "flank":
			count = clampi(4 + int(float(level - 1) / 3.0), 4, 7)
			# Late side packs include a disruption monster, but never two
			# ranged sources, preserving a readable exit from the forecourt.
			if level >= 3 and not result.is_empty():
				for i in result.size():
					if result[i] in [ENEMY.Kind.SPIDER, ENEMY.Kind.MUSHROOM, ENEMY.Kind.WATER_SPIRIT]:
						result[i] = ENEMY.Kind.SKELETON
				result[0] = ENEMY.Kind.SPIDER if group.kind in ["ruins", "crypt", "courtyard"] else ENEMY.Kind.MUSHROOM
		result.resize(mini(count, result.size()))
	return result


func _positions(group: Dictionary, at: Vector2, count: int) -> Array[Vector2]:
	var result: Array[Vector2] = []
	var anchor: Vector2 = group.center
	var forward: Vector2 = at.direction_to(anchor)
	if group.pack_role == "intro" and at.distance_to(_entry_point) < 170.0:
		forward = group.forward if group.forward != Vector2.ZERO else forward
	if forward == Vector2.ZERO:
		forward = group.forward if group.forward != Vector2.ZERO else Vector2.RIGHT
	var lateral := forward.orthogonal()
	var spread: float = group.spread
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_seed, group.id, group.wave, "v3-positions"])
	for sample in count * 30 + 35:
		if result.size() == count:
			break
		var p := anchor
		if sample > 0:
			var narrow := 0.42 if group.pack_role == "corridor" else 0.71
			p += forward * rng.randf_range(-spread * 0.43, spread * 0.88)
			p += lateral * rng.randf_range(-spread * narrow, spread * narrow)
		# Only the approach-facing semicircle. Moving to the opposite side of
		# the pack before it enters causes a new warning, not a back-spawn.
		if (p - at).dot(forward) < SPAWN_DISTANCE * 0.62 or _is_near_gate(p):
			continue
		if _valid_position(p, at, result) and _readable_approach(at, p):
			result.append(p)
	return result


func _spawn(group: Dictionary, at: Vector2, kind: int, elite: bool, arrival: bool, slot: int) -> Dictionary:
	var entry := super._spawn(group, at, kind, elite, arrival, slot)
	if not entry.is_empty():
		entry.expedition_section = String(group.section) if not String(group.section).is_empty() else _section_at(at)
		entry.rebuild_home = at
	return entry


func snapshot() -> Dictionary:
	var state := super.snapshot()
	for entry in _parked:
		if not is_instance_valid(entry.get("body")):
			continue
		state.live.append({"group": entry.expedition_group, "kind": entry.expedition_kind,
			"elite": entry.elite, "slot": entry.expedition_slot, "position": entry.body.position,
			"hp": entry.hp, "max_hp": entry.max_hp,
			"damage": entry.body.damage_multiplier if entry.body is ENEMY else 1.0,
			"speed": entry.body.speed_multiplier if entry.body is ENEMY else 1.0})
	# The original home is still relevant when a pursuer was away from it.
	for raw: Dictionary in state.live:
		for entry: Dictionary in owned_enemies + _parked:
			if entry.expedition_group == raw.group and entry.expedition_slot == raw.slot:
				raw.home = entry.rebuild_home
				break
	return state


func restore(state: Dictionary) -> void:
	super.restore(state)
	for raw: Dictionary in state.get("live", []):
		if not raw.has("home"):
			continue
		for entry in owned_enemies:
			if entry.expedition_group == raw.group and entry.expedition_slot == raw.slot:
				entry.rebuild_home = raw.home
				break
	_section = ""
	activate_section(_section_at(field.player.position))
