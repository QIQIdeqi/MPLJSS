extends RefCounted
## Expedition visual layer: scenery uses battle world XZ, but never owns navigation,
## HP, node transitions, or collision. Geometry is authored by the walkable graph.

const SHADER := preload("res://art/expedition_lab/ground.gdshader")
const GREYFORD := preload("res://art/regions/greyford_01/ground.png")
const TRADE := preload("res://art/regions/trade_road_02/ground.png")
const PILGRIM := preload("res://art/regions/pilgrimage_04/ground.png")
const GRASS := preload("res://art/village_v2/block1_sw/tile_grass.png")
const DIRT := preload("res://art/village_v2/block1_sw/tile_dirt_road.png")
const STONE := preload("res://art/village_v2/block1_sw/tile_stone_bank.png")
const PLANKS := preload("res://art/village_v2/block1_sw/tile_bridge_plank.png")
const PINE_SHORT := preload("res://art/village_v2/full_restoration/pine_short.png")
const PINE_MEDIUM := preload("res://art/village_v2/full_restoration/pine_medium.png")
const PINE_TALL := preload("res://art/village_v2/full_restoration/pine_tall.png")
const OAK := preload("res://art/oak.png")
const BUSH := preload("res://art/bush.png")
const ROCK := preload("res://art/village_hd/BankRocks.png")
const WHEEL := preload("res://art/village_v2/full_restoration/mill_wheel_face.png")
const HAY := preload("res://art/regions/greyford_01/prop_a.png")
const SIGNPOST := preload("res://art/regions/greyford_01/prop_b.png")
const WALL := preload("res://art/regions/trade_road_02/prop_a.png")
const CART := preload("res://art/regions/trade_road_02/prop_b.png")
const CRATES := preload("res://art/crates.png")
const STELE := preload("res://art/regions/pilgrimage_04/prop_a.png")
const LANTERN := preload("res://art/regions/pilgrimage_04/prop_b.png")
const GATE_COLORS := [Color("#e4b068"), Color("#b6a7d9"), Color("#e59379")]

var _scene: Node3D
var _scale: float
var _layout: Dictionary
var _rng := RandomNumberGenerator.new()
var _materials: Dictionary = {}
var _texture_feet: Dictionary = {}
var _boxes: Dictionary = {}
var _riverbeds: Array[Rect2] = []

static func build(parent: Node3D, map: Dictionary, unit_to_world: float) -> void:
	if not is_instance_valid(parent) or unit_to_world <= 0.0:
		return
	var painter = new()
	painter._build(parent, map, unit_to_world)

func _build(parent: Node3D, map: Dictionary, scale: float) -> void:
	var bounds: Rect2 = map.get("bounds", Rect2())
	if not bounds.has_area():
		return
	_scale = scale
	_layout = map
	_rng.seed = int(map.get("seed", hash(bounds))) ^ 0x72A7
	var old := parent.get_node_or_null("ExpeditionScenery")
	if old:
		parent.remove_child(old)
		old.queue_free()
	_scene = Node3D.new()
	_scene.name = "ExpeditionScenery"
	parent.add_child(_scene)
	_floor(bounds.grow(2100.0), -0.15, _ground("backdrop", GRASS, Color("#5b6559"), 3.3), "ForestBackdrop")
	_floor(bounds.grow(60.0), -0.08, _ground("outside", GRASS, Color("#67735c"), 3.0), "BeyondTrail")
	for a: Dictionary in map.get("areas", []):
		_area(a)
	for road: Dictionary in map.get("roads", []):
		_road(road)
	for r: Rect2 in map.get("obstacles", []):
		_barrier(r)
	for elite: Dictionary in map.get("elites", []):
		_circle(elite.position, 76.0, 0.031, _ground("trampled", DIRT, Color("#958a76"), 1.53, false, 0.32, 0.33), "TrampledArena")
	var boss_index := 0
	for gate: Dictionary in map.get("gates", []):
		var boss: bool = gate.get("kind", "") == "boss"
		_gate(gate, boss_index if boss else -1)
		boss_index += int(boss)
	for a: Dictionary in map.get("areas", []):
		_mark_bank(a.rect, _style(a), a.id)
		_grow_edges(a.rect, _style(a))

func _area(a: Dictionary) -> void:
	var r: Rect2 = a.rect
	var style := _style(a)
	var center: Vector2 = a.center
	var base: Texture2D = [GREYFORD, TRADE, PILGRIM, GRASS][style]
	var t: Color = [Color("#ada689"), Color("#aa9f8b"), Color("#b3b7a0"), Color("#aab48e")][style]
	_floor(r, -0.028 + style * 0.004, _ground("area_%d" % style, base, t, 2.8, false, 0.19, 0.20), "Area_" + a.id)
	var arena: bool = a.get("kind", "") == "arena"
	if arena:
		# Wear is irregular and broad; roads and forest rooms have no second flat insert.
		_circle(center + Vector2(4.0, -38.0), minf(r.size.x, r.size.y) * 0.31, 0.005, 			_ground("yard_%d" % style, STONE if style == 2 else DIRT, t.darkened(0.11), 2.2, false, 0.17, 0.36), "WornYard")
	var rear := r.position + r.size * Vector2(0.50, 0.13)
	var left := r.position + r.size * Vector2(0.18, 0.23)
	var right := r.position + r.size * Vector2(0.82, 0.22)
	if arena:
		_arena_details(a, rear, left, right)
		return
	match style:
		0:
			_card(rear, SIGNPOST, 0.94, Color("#ded5ad"))
			_card(right, HAY, 0.72, Color("#d8c59b"))
		1:
			_card(rear, CART, 1.14, Color("#f3dfba"))
			_card(left, CRATES, 0.64, Color("#e0c5a2"))
			_card(right, WALL, 1.16, Color("#ddd2b2"))
		2:
			_card(rear, STELE, 1.20, Color("#d2d7c4"))
			_card(left, LANTERN, 0.91, Color("#d5d7b2"))
			_card(right, LANTERN, 0.91, Color("#d5d7b2"))
		3:
			_card(rear, OAK, 1.60, Color("#c6d0a5"))
			_card(left, ROCK, 0.68, Color("#c7cb9c"))

func _arena_details(area: Dictionary, rear: Vector2, left: Vector2, right: Vector2) -> void:
	var stone := _ground("arena ruins", STONE, Color("#75796b"), 1.35, false, 0.0, 0.33, true)
	match String(area.id):
		"arena_mill":
			# Borrow the wheel texture, not the village's working mill or silhouette.
			_box(_at(rear + Vector2(-53.0, -17.0), 0.52), Vector3(1.04, 1.09, 0.34), stone, "CollapsedMillFoot", _scene)
			_card(rear, WHEEL, 1.28, Color("#d1c2a2"), 0.09)
			_card(left, CRATES, 0.49, Color("#cdb69b"))
			_card(right, CART, 0.84, Color("#cdb69b"))
		"arena_crypt":
			_card(rear, STELE, 1.31, Color("#bed0bf"))
			for t: float in [-1.0, 1.0]:
				_card(rear + Vector2(47.0 * t, 15.0), LANTERN, 0.80, Color("#b1b9a6"))
			_rock(Rect2(left - Vector2(38, 20), Vector2(76, 40)), 0.49, "CryptCairn")
			_rock(Rect2(right - Vector2(30, 20), Vector2(60, 40)), 0.64, "CryptCairn")
		_:
			for i in 3:
				var x := (float(i) - 1.0) * 71.0
				var h: float = [1.28, 0.78, 1.54][i]
				_box(_at(rear + Vector2(x, 0), h * 0.5), Vector3(0.42, h, 0.41), stone, "RuinedHallColumn")
			_card(left, WALL, 0.57, Color("#c7c4ab"))
			_card(right, WALL, 0.79, Color("#bbbca3"))

func _in_water(point: Vector2) -> bool:
	for bed: Rect2 in _riverbeds:
		if bed.grow(10.0).has_point(point):
			return true
	return false

func _road(road: Dictionary) -> void:
	var r: Rect2 = road.rect
	var kind := String(road.kind)
	var horizontal := r.size.x >= r.size.y
	if kind in ["causeway", "bridge"]:
		_bridge(r, horizontal, road)
		return
	var pass_path := kind == "pass"
	var surface: Texture2D = STONE if pass_path else DIRT
	var tint := Color("#adaf9c") if pass_path else Color("#958b76")
	_floor(r, 0.022, _ground("road_%s_%s" % [kind, horizontal], surface, tint, 2.2, false, 0.23, 0.32, false, 1 if horizontal else 0), "Road_" + kind, 5.0)
	if pass_path:
		var length := r.size.x if horizontal else r.size.y
		for i in range(30, roundi(length) - 24, 55):
			for sign_side: float in [-1.0, 1.0]:
				var point := Vector2(r.position.x + i, r.get_center().y + sign_side * (r.size.y * 0.5 + 21.0)) if horizontal else Vector2(r.get_center().x + sign_side * (r.size.x * 0.5 + 21.0), r.position.y + i)
				if not _walkable(point, 15.0):
					_rock(Rect2(point - Vector2(26, 16), Vector2(52, 32)), 0.41 + 0.18 * _rng.randf(), "PassStone")
		return

func _bridge(r: Rect2, horizontal: bool, road: Dictionary) -> void:
	var flow := r
	var length := r.size.x if horizontal else r.size.y
	var width := r.size.y if horizontal else r.size.x
	var endpoint_collar := 74.0
	if length > endpoint_collar * 2.0 + 10.0:
		if horizontal:
			flow = Rect2(r.position.x + endpoint_collar, r.position.y - 215.0, r.size.x - endpoint_collar * 2.0, r.size.y + 430.0)
		else:
			flow = Rect2(r.position.x - 215.0, r.position.y + endpoint_collar, r.size.x + 430.0, r.size.y - endpoint_collar * 2.0)
		_riverbeds.append(flow.grow(12.0))
		# A hand-shaped, tapering river stays below walkable areas and join points.
		_poly(_waterline(flow.grow(7.0), horizontal), -0.053, _ground("bank", STONE, Color("#828173"), 1.9), "StoneBank", flow.grow(7.0))
		_poly(_waterline(flow, horizontal), -0.044, _ground("river", STONE, Color("#53756a"), 2.2, true), "River", flow)
	_floor(r.grow(8.0), 0.017, _ground("deck_edge", PLANKS, Color("#725e44"), 1.0), "BridgeSides")
	_floor(r, 0.025, _ground("deck", PLANKS, Color("#a99a7b"), 1.0), "Road_" + str(road.kind))
	var rail := _solid("weathered_rail", Color("#654b37"))
	for t: float in [-1.0, 1.0]:
		var head := r.get_center() + (Vector2.DOWN if horizontal else Vector2.RIGHT) * t * (width * 0.5 + 3.5)
		var beam := Vector3(length * _scale, 0.09, 0.08) if horizontal else Vector3(0.08, 0.09, length * _scale)
		_box(_at(head, 0.27), beam, rail, "BridgeRail")
		for offset in range(13, roundi(length), 62):
			var point := head + (Vector2.RIGHT if horizontal else Vector2.DOWN) * (offset - length * 0.5)
			_box(_at(point, 0.21), Vector3(0.13, 0.42, 0.13), rail, "BridgePost")

func _waterline(r: Rect2, vertical_flow: bool) -> PackedVector2Array:
	var basis := r.size.y if vertical_flow else r.size.x
	var radius := (r.size.x if vertical_flow else r.size.y) * 0.5
	var center := r.get_center()
	var first := PackedVector2Array()
	var other := PackedVector2Array()
	for i in 11:
		var t := float(i) / 10.0
		var center_shift := radius * 0.09 * sin(t * TAU + 1.2)
		var tapered := radius * (0.24 + 0.76 * pow(sin(t * PI), 0.67))
		var soft_width := tapered * (0.92 + 0.08 * cos(t * TAU * 2.1))
		var f := Vector2(center_shift - soft_width, (t - 0.5) * basis)
		var g := Vector2(center_shift + soft_width, (t - 0.5) * basis)
		first.append(center + (f if vertical_flow else Vector2(f.y, f.x)))
		other.append(center + (g if vertical_flow else Vector2(g.y, g.x)))
	other.reverse()
	first.append_array(other)
	return first

func _barrier(r: Rect2) -> void:
	if not r.has_area():
		return
	var near := _nearest_style(r.get_center())
	_rock(r.grow(-1.5), clampf(minf(r.size.x, r.size.y) * _scale, 0.28, 0.72), "InteriorCover")
	_card(r.get_center(), WALL if near == 1 else ROCK, 0.62 if near == 1 else 0.39, Color("#b9b099"), 0.18)

func _gate(gate: Dictionary, index: int) -> void:
	var at: Vector2 = gate.position
	var node := Node3D.new()
	node.name = "Door_" + str(gate.id)
	node.position = _at(at, 0.0)
	_scene.add_child(node)
	var boss := index >= 0
	var silhouette := posmod(index, 3)
	var radius := 0.51 if boss else 0.35
	var height := 1.63 if boss else 1.10
	var stone := _ground("jamb", STONE, Color("#777568"), 0.91, false, 0.0, 0.28, true)
	var light_color: Color = GATE_COLORS[silhouette] if boss else Color("#8fcabe")
	var aura := _solid("seal_" + str(light_color), light_color, 0.62)
	for side: float in [-1.0, 1.0]:
		_box(Vector3(side * (radius + 0.08), height * 0.37, -0.13), Vector3(0.24, height * 0.74, 0.22), stone, "Jamb", node)
		_box(Vector3(side * (radius + 0.08), 0.09, -0.12), Vector3(0.36, 0.18, 0.34), stone, "Plinth", node)
		if boss:
			_box(Vector3(side * (radius - 0.07), height * 0.36, 0.009), Vector3(0.04, 0.49, 0.025), aura, "EngravedSeal", node)
		if boss and silhouette == 1:
			var arm := _box(Vector3(side * (radius - 0.09), height * 0.77, -0.14), Vector3(0.24, 0.71, 0.22), stone, "Gable", node)
			arm.rotation_degrees.z = -side * 35.0
		elif boss and silhouette == 2:
			var post := _box(Vector3(side * (radius + 0.10), height * 0.78, -0.14), Vector3(0.16, 0.49, 0.21), stone, "SplitSpire", node)
			post.rotation_degrees.z = side * 24.0
	if not boss or silhouette == 0:
		_box(Vector3(0.0, height * 0.79, -0.12), Vector3(radius * 2.0 + 0.23, 0.20, 0.24), stone, "Lintel", node)
	var relic := _box(Vector3(0.0, height * (0.88 if silhouette == 1 else 0.78), 0.025), Vector3(0.14, 0.14, 0.047), aura, "Keystone", node)
	if boss and silhouette != 0:
		relic.rotation_degrees.z = 45.0
	_circle(at, 90.0 if boss else 58.0, 0.033, _ground("threshold", STONE, Color("#a1977f"), 1.4), "StoneThreshold")

# At the actual end of the 2D walking surface, never in an adjacent
# opening. A broken bank with short shrubs is both collider affordance and outline.
func _mark_bank(r: Rect2, style: int, id: String) -> void:
	for side in 4:
		var horizontal := side % 2 == 0
		var tangent := Vector2.RIGHT if horizontal else Vector2.DOWN
		var n: Vector2 = [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT][side]
		var span := r.size.x if horizontal else r.size.y
		var mid := r.get_center() + n * (r.size.y if horizontal else r.size.x) * 0.5
		var steps := maxi(1, roundi(span / 57.0))
		var step := span / float(steps)
		for i in steps:
			var depth := _rng.randf_range(21.0, 31.0)
			var offset := (float(i) + 0.5 + _rng.randf_range(-0.07, 0.07)) * step - span * 0.5
			var point := mid + tangent * offset + n * (depth * 0.5 + 1.0)
			var s := Vector2(step * _rng.randf_range(0.87, 1.16), depth)
			if not horizontal:
				s = Vector2(s.y, s.x)
			var lip := Rect2(point - s * 0.5, s)
			if _intersects_path(lip.grow(0.5)) or _in_water(point):
				continue
			var height := _rng.randf_range(0.13, 0.27)
			if style == 2 and side == 0:
				height = _rng.randf_range(0.44, 0.79)
			elif id.begins_with("arena") or style == 1:
				height *= 1.36
			var grass_lip := style in [0, 3] and (i + side) % 3 != 1
			_rock(lip, height, "TrailBank", grass_lip)
			if grass_lip and (i + side) % 2 == 0:
				_card(point, BUSH, _rng.randf_range(0.35, 0.56), Color("#acb296"), height * 0.42)

func _intersects_path(rect: Rect2) -> bool:
	for other: Rect2 in _layout.get("walkable", []):
		if other.intersects(rect):
			return true
	return false

func _grow_edges(r: Rect2, style: int) -> void:
	for side in 4:
		var span := r.size.x if side % 2 == 0 else r.size.y
		var count := clampi(ceili(span / 81.0), 2, 15)
		for i in count:
			var t := (float(i) + 0.5 + _rng.randf_range(-0.16, 0.16)) / float(count)
			var d := _rng.randf_range(23.0, 73.0)
			var pt: Vector2
			match side:
				0: pt = r.position + Vector2(r.size.x * t, -d)
				1: pt = r.position + Vector2(r.size.x + d, r.size.y * t)
				2: pt = r.position + Vector2(r.size.x * t, r.size.y + d)
				_: pt = r.position + Vector2(-d, r.size.y * t)
			if _walkable(pt, 23.0) or _in_water(pt):
				continue
			# Low in foreground so no encounter is hidden behind potential canopies.
			if side == 0 and style != 1:
				var pine: Texture2D = [PINE_SHORT, PINE_MEDIUM, PINE_TALL, OAK][_rng.randi_range(0, 3)]
				_card(pt, pine, _rng.randf_range(1.39, 2.32), Color("#abb798"))
			elif side == 2 or style == 1 or style == 2:
				var w := _rng.randf_range(27.0, 54.0)
				var z := _rng.randf_range(14.0, 25.0)
				_rock(Rect2(pt - Vector2(w, z), Vector2(w * 2.0, z * 2.0)), _rng.randf_range(0.24, 0.61), "BankRock")
				if i % 2 == 1 and style != 1:
					_card(pt, BUSH, 0.48, Color("#a9ab88"), 0.09)
				if style == 1 and i % 3 == 0:
					_card(pt, WALL, _rng.randf_range(0.47, 0.73), Color("#b5a387"), 0.15)
			elif i % 3 == 1:
				_card(pt, PINE_SHORT, _rng.randf_range(0.82, 1.27), Color("#a6b093"))
			else:
				_card(pt, BUSH, _rng.randf_range(0.45, 0.69), Color("#b1ad90"))

func _style(a: Dictionary) -> int:
	var key := String(a.get("id", ""))
	if key in ["ruins", "camp", "arena_hall", "arena_mill"]:
		return 1
	if key in ["ridge", "arena_crypt"]:
		return 2
	if key in ["orchard", "fork"]:
		return 3
	return 0

func _nearest_style(point: Vector2) -> int:
	var d := INF
	var style := 0
	for a: Dictionary in _layout.get("areas", []):
		var center: Vector2 = a.center
		var distance := center.distance_squared_to(point)
		if distance < d:
			d = distance
			style = _style(a)
	return style

func _walkable(point: Vector2, pad: float) -> bool:
	for r: Rect2 in _layout.get("walkable", []):
		if r.grow(pad).has_point(point):
			return true
	return false

func _at(point: Vector2, y: float) -> Vector3:
	return Vector3(point.x * _scale, y, point.y * _scale)

func _ground(key: String, texture: Texture2D, tint: Color, span: float, water := false, edge := 0.0, desaturate := 0.12, stonework := false, axis := -1) -> ShaderMaterial:
	if not _materials.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = SHADER
		mat.set_shader_parameter("terrain", texture)
		mat.set_shader_parameter("tint", tint)
		mat.set_shader_parameter("span", span)
		mat.set_shader_parameter("water", water)
		mat.set_shader_parameter("fringe", GRASS)
		mat.set_shader_parameter("fringe_color", Color("#67735c"))
		mat.set_shader_parameter("edge", edge)
		mat.set_shader_parameter("edge_axis", axis)
		mat.set_shader_parameter("desaturate", desaturate)
		mat.set_shader_parameter("stonework", stonework)
		_materials[key] = mat
	return _materials[key]

func _solid(key: String, tint: Color, shine := 0.0) -> StandardMaterial3D:
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = tint
		mat.roughness = 0.92
		mat.emission_enabled = shine > 0.0
		mat.emission = tint
		mat.emission_energy_multiplier = shine
		_materials[key] = mat
	return _materials[key]

func _floor(r: Rect2, y: float, mat: Material, label: String, cut := 0.0) -> void:
	if cut > 0.0:
		_poly(_outline(r, minf(cut, minf(r.size.x, r.size.y) * 0.16)), y, mat, label, r)
		return
	var plane := PlaneMesh.new()
	plane.size = r.size * _scale
	var ground := _mesh(plane, _at(r.get_center(), y), mat, label)
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _outline(r: Rect2, amount: float) -> PackedVector2Array:
	var a := r.position
	var b := r.end
	return PackedVector2Array([a + Vector2(amount, 0), Vector2(b.x - amount, a.y), Vector2(b.x, a.y + amount),
		b - Vector2(0, amount), b - Vector2(amount, 0), Vector2(a.x + amount, b.y), Vector2(a.x, b.y - amount), a + Vector2(0, amount)])

func _circle(center: Vector2, radius: float, y: float, mat: Material, label: String) -> void:
	var points := PackedVector2Array()
	for i in 12:
		points.append(center + Vector2.from_angle(TAU * i / 12.0) * radius * _rng.randf_range(0.91, 1.05))
	_poly(points, y, mat, label, Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0))

func _poly(points: PackedVector2Array, y: float, mat: Material, label: String, r: Rect2) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in Geometry2D.triangulate_polygon(points):
		surface.set_uv((points[i] - r.position) / r.size)
		surface.set_normal(Vector3.UP)
		surface.add_vertex(_at(points[i], y))
	var patch := _mesh(surface.commit(), Vector3.ZERO, mat, label)
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _rock(r: Rect2, height: float, label: String, moss := false) -> void:
	var bottom := _outline(r, minf(minf(r.size.x, r.size.y) * 0.18, 22.0))
	var top := PackedVector2Array()
	var h := PackedFloat32Array()
	for p in bottom:
		top.append(p.lerp(r.get_center(), _rng.randf_range(0.16, 0.37)))
		h.append(height * _rng.randf_range(0.67, 1.23))
	var build_mesh := SurfaceTool.new()
	build_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in bottom.size():
		var j := (i + 1) % bottom.size()
		var points := [_at(bottom[i], 0.0), _at(top[i], h[i]), _at(top[j], h[j]), _at(bottom[j], 0.0)]
		for corner in [0, 1, 2, 0, 2, 3]:
			build_mesh.add_vertex(points[corner])
	var triangles := Geometry2D.triangulate_polygon(top)
	for i in range(0, triangles.size(), 3):
		for index in [triangles[i + 2], triangles[i + 1], triangles[i]]:
			build_mesh.add_vertex(_at(top[index], h[index]))
	build_mesh.generate_normals()
	var mat := _ground("turf_lip", GRASS, Color("#7f8561"), 1.1, false, 0.0, 0.28, true) if moss 		else _ground("stone", STONE, Color("#8f9183"), 1.35, false, 0.0, 0.31, true)
	_mesh(build_mesh.commit(), Vector3.ZERO, mat, label)

func _box(at: Vector3, size: Vector3, mat: Material, label: String, parent: Node3D = null) -> MeshInstance3D:
	if not _boxes.has(size):
		var box := BoxMesh.new()
		box.size = size
		_boxes[size] = box
	return _mesh(_boxes[size], at, mat, label, parent)

func _mesh(mesh: Mesh, pos: Vector3, mat: Material, label: String, parent: Node3D = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.name = label
	node.position = pos
	node.material_override = mat
	(_scene if parent == null else parent).add_child(node, true)
	return node

func _card(at: Vector2, tex: Texture2D, height: float, tint: Color, raised := 0.0) -> void:
	var card := Sprite3D.new()
	card.name = "Paint_" + tex.resource_path.get_file().get_basename()
	card.texture = tex
	card.modulate = tint
	card.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	card.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	card.alpha_scissor_threshold = 0.44
	card.shaded = true
	card.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not _texture_feet.has(tex):
		var img := tex.get_image()
		var trim := img.get_used_rect() if img != null else Rect2i()
		_texture_feet[tex] = (float(trim.end.y) / float(tex.get_height()) - 0.5) if trim.has_area() else 0.5
	card.position = _at(at, raised + height * float(_texture_feet[tex]))
	card.pixel_size = height / float(tex.get_height())
	_scene.add_child(card, true)
