@tool
extends MeshInstance3D
## Builds editor-only reference geometry. The pickable mesh is the placement node itself.

const SOURCE := "res://art/village_v2/full_restoration/layout.json"
const FULL_LAYOUT := preload("res://scripts/village_v2_full_layout.gd")
const TILES := {
	"grass": preload("res://art/grass.png"),
	"road": preload("res://art/dirt.png"),
	"stone": preload("res://art/cobblestone.png"),
	"plank": preload("res://art/village_v2/block1_sw/tile_bridge_plank.png"),
	"soil": preload("res://art/village_v2/block1_sw/tile_soil_furrow.png"),
}

var batches: Dictionary[String, SurfaceTool] = {}

func _ready() -> void:
	if not Engine.is_editor_hint():
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	match String(get_parent().name):
		"Bridges", "Stairs":
			var is_bridge := get_parent().name == &"Bridges"
			for crossing: Dictionary in (data.bridges if is_bridge else data.stairs):
				if String(crossing.id) == String(name):
					_walkway(crossing, is_bridge)
					break
		"Farm":
			var index := String(name).trim_prefix("Plot").to_int() - 1
			if index >= 0 and index < data.farm.size():
				_plot(data.farm[index], index)
		"FishingHut":
			for building: Dictionary in data.buildings:
				if building.id == "FishingHut":
					_landing(building.landing)
					break
		"Well":
			_paving()
		_:
			_ground(data)
	var result := ArrayMesh.new()
	for batch: SurfaceTool in batches.values():
		batch.commit(result)
	mesh = result
	batches.clear()

func _validate_property(property: Dictionary) -> void:
	# Saving a placement must not bake generated geometry into the editable scene.
	if property.name == &"mesh":
		property.usage = PROPERTY_USAGE_NONE

func _batch(key: String) -> SurfaceTool:
	if batches.has(key):
		return batches[key]
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if key == "water":
		material.albedo_color = Color("#638e95")
	elif TILES.has(key):
		material.albedo_texture = TILES[key]
		var repeats := 0.4 if key in ["grass", "road"] else 1.0
		material.uv1_scale = Vector3(repeats, repeats, 1.0)
	else:
		material.albedo_texture = load("res://art/village_v2/farm_crops/%s.png" % key)
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		material.alpha_scissor_threshold = 0.46
	var batch := SurfaceTool.new()
	batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	batch.set_material(material)
	batches[key] = batch
	return batch

func _vertex(batch: SurfaceTool, point: Vector3, uv: Vector2) -> void:
	batch.set_uv(uv)
	batch.add_vertex(point)

func _quad(key: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var batch := _batch(key)
	for p: Vector3 in [a, b, c, a, c, d]:
		_vertex(batch, p, Vector2(p.x, p.z + p.y))

func _polygon(key: String, outline: PackedVector2Array, y: float) -> void:
	var indices := Geometry2D.triangulate_polygon(outline)
	if indices.is_empty():
		return
	var batch := _batch(key)
	for i in indices:
		var p := outline[i]
		_vertex(batch, Vector3(p.x, y, p.y), p)

func _xz(rows: Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for row: Array in rows:
		result.append(Vector2(row[0], row[2]))
	return result

func _ribbon(points: PackedVector2Array, width: float) -> PackedVector2Array:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in points.size():
		var tangent := points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]
		var side := Vector2(-tangent.y, tangent.x).normalized() * width * (0.49 + 0.045 * sin(i * 5.0))
		left.append(points[i] + side)
		right.append(points[i] - side)
	right.reverse()
	left.append_array(right)
	return left

func _ground(data: Dictionary) -> void:
	var north := _xz(data.paths.north_bank)
	var south := _xz(data.paths.south_bank)
	var north_land := north.duplicate()
	north_land.append_array(PackedVector2Array([Vector2(34, -11.9), Vector2(-35, -11.9)]))
	var south_land := south.duplicate()
	south_land.append_array(PackedVector2Array([Vector2(34, 20), Vector2(-35, 20)]))
	_polygon("grass", north_land, 0.0)
	_polygon("grass", south_land, 0.0)
	var river := north.duplicate()
	var far_bank := south.duplicate()
	far_bank.reverse()
	river.append_array(far_bank)
	_polygon("water", river, -0.13)
	_polygon("stone", _ribbon(north, 0.32), 0.016)
	_polygon("stone", _ribbon(south, 0.32), 0.016)
	for id: String in data.paths:
		if id.ends_with("_bank"):
			continue
		var width := 1.55 if id in ["northern_road", "east_road", "southeast_road"] else 1.05
		var track := _ribbon(_xz(data.paths[id]), width)
		var land := north_land if id in FULL_LAYOUT.NORTH_ROADS else south_land
		for piece in Geometry2D.intersect_polygons(track, land):
			_polygon("road", piece, 0.021)
	# The open market square joins the streets in front of the riverside house.
	var square := PackedVector2Array([Vector2(-0.45, 0.30), Vector2(0.38, 0.04), Vector2(1.21, 0.61),
		Vector2(2.82, 0.97), Vector2(3.42, 1.96), Vector2(3.71, 3.19), Vector2(2.79, 3.74),
		Vector2(1.39, 3.86), Vector2(0.10, 3.81), Vector2(-0.33, 3.36), Vector2(0.31, 2.15)])
	for piece in Geometry2D.intersect_polygons(square, north_land):
		_polygon("road", piece, 0.022)
	var terrace := _xz(data.platform)
	for stair: Dictionary in data.stairs:
		var ends := _xz([stair.a, stair.b])
		var edge := (ends[1] - ends[0]).normalized().orthogonal() * float(stair.width) * 0.5
		terrace.append(ends[1] + edge)
		terrace.append(ends[1] - edge)
	terrace = Geometry2D.convex_hull(terrace)
	terrace.remove_at(terrace.size() - 1)
	_polygon("road", terrace, 0.71)
	for i in terrace.size():
		var a := Vector3(terrace[i].x, 0.71, terrace[i].y)
		var next := terrace[(i + 1) % terrace.size()]
		var b := Vector3(next.x, 0.71, next.y)
		_quad("stone", a, b, b - Vector3.UP * 0.71, a - Vector3.UP * 0.71)

func _bar(a: Vector3, b: Vector3, side: Vector3, thickness: float) -> void:
	var down := Vector3.DOWN * thickness
	_quad("plank", a - side, a + side, b + side, b - side)
	_quad("plank", a - side, b - side, b - side + down, a - side + down)
	_quad("plank", b + side, a + side, a + side + down, b + side + down)
	_quad("plank", a + side, a - side, a - side + down, a + side + down)
	_quad("plank", b - side, b + side, b + side + down, b - side + down)

func _landing(deck: Dictionary) -> void:
	var size := Vector3(deck.size[0], deck.size[1], deck.size[2])
	var top := Vector3(deck.offset[0], deck.offset[1] + size.y * 0.5, deck.offset[2])
	var yaw := deg_to_rad(float(deck.yaw))
	var across := Vector3.RIGHT.rotated(Vector3.UP, yaw)
	var along := Vector3.BACK.rotated(Vector3.UP, yaw) * size.z * 0.5
	var count := roundi(size.x / 0.14)
	var width := size.x / count
	for i in count:
		var center := top + across * ((i + 0.5) * width - size.x * 0.5)
		_bar(center - along, center + along, across * (width - 0.007) * 0.5, size.y)

func _paving() -> void:
	var circle := PackedVector2Array()
	for i in 32:
		circle.append(Vector2.from_angle(TAU * i / 32.0) * Vector2(0.88, 0.76))
	_polygon("stone", circle, 0.024)

func _walkway(row: Dictionary, is_bridge: bool) -> void:
	var a := Vector3(row.a[0], row.a[1], row.a[2])
	var b := Vector3(row.b[0], row.b[1], row.b[2])
	var delta := b - a
	var side := Vector3(-delta.z, 0, delta.x).normalized()
	var half_width := side * float(row.width) * 0.5
	var steps := maxi(6, ceili(delta.length() / 0.17))
	for i in steps:
		var t := float(i) / steps
		var u := (i + 1.0) / steps
		var p := delta * (t - 0.5)
		var q := delta * (u - 0.5)
		if is_bridge:
			p.y += sin(t * PI) * float(row.rise)
			q.y += sin(u * PI) * float(row.rise)
			for sign_side: float in [-1.0, 1.0]:
				var offset := half_width * sign_side + Vector3.UP * 0.34
				_bar(p + offset, q + offset, side * 0.035, 0.07)
				if i % 4 == 0:
					var post := p + offset
					var back := delta.normalized() * 0.045
					_bar(post - back, post + back, side * 0.045, 0.34)
		else:
			q.y = p.y
		_bar(p.lerp(q, 0.018), p.lerp(q, 0.982), half_width, 0.06)

func _plot(corners: Array, index: int) -> void:
	var plot := _xz(corners)
	var center := (plot[0] + plot[1] + plot[2] + plot[3]) * 0.25
	for i in plot.size():
		plot[i] -= center
	_polygon("soil", plot, 0.042)
	var species: Array = FULL_LAYOUT.GARDEN_CROPS[index % FULL_LAYOUT.GARDEN_CROPS.size()]
	for i in species.size():
		var along := 0.44 if i % 2 == 0 else 0.56
		var p := plot[1].lerp(plot[2], along).lerp(plot[0].lerp(plot[3], along), (i + 0.5) / species.size())
		var crop: String = species[i]
		var batch := _batch(crop)
		var tex := load("res://art/village_v2/farm_crops/%s.png" % crop) as Texture2D
		var size := tex.get_size() * (0.86 / 128.0)
		var foot := Vector3(p.x, 0.042, p.y)
		var right := Vector3.RIGHT * size.x * 0.5
		var up := Vector3.UP.rotated(Vector3.RIGHT, deg_to_rad(-27.0)) * size.y
		for uv: Vector2 in [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 1), Vector2(1, 0), Vector2(0, 0)]:
			_vertex(batch, foot + right * (uv.x * 2.0 - 1.0) + up * (1.0 - uv.y), uv)
