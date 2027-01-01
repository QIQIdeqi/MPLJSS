extends RefCounted

# The two meadow meshes sit underneath the village. The paths, gardens and
# structures laid over them take precedence when sampling a blade root.
const BIN_SIZE := 2.0
var bounds := Rect2()
var grade: Array
var banks: Array[PackedVector2Array] = []
var exclusions: Dictionary = {}
var shelter: Dictionary = {}
var roads: Array[Dictionary] = []
var timber: Array[PackedVector2Array] = []
var stone: Array[PackedVector2Array] = []
var well_paving := PackedVector2Array()

func setup(full: Node3D) -> void:
	grade = full.layout.get("height_bands",[])
	var pier := full.get_node("FishingHut/Landing")
	var pier_step := full.get_node("FishingHut/ShoreStep")
	for node in full.find_children("*", "Node3D", true, false):
		if node.has_meta(&"stone_outline_xz"):
			well_paving = node.get_meta(&"stone_outline_xz")
			stone.append(well_paving)
		if String(node.name).begins_with("SteppingStone") and node is MeshInstance3D and node.mesh is CylinderMesh:
			var rim := PackedVector2Array()
			for i in 12:
				var edge: Vector2 = Vector2.from_angle(TAU * i / 12.0) * node.mesh.top_radius
				var p: Vector3 = node.to_global(Vector3(edge.x, 0, edge.y))
				rim.append(Vector2(p.x, p.z))
			stone.append(rim)
			index_polygon(shelter, rim)
		if node.has_meta(&"paving_cells"):
			for cell: PackedVector2Array in node.get_meta(&"paving_cells"):
				exclude(cell)
				roads.append({"outline": cell, "lift": node.get_meta(&"paving_lift")})
				if node.get_meta(&"paving_stone"):
					stone.append(cell)
		if node.has_meta(&"tread_cells"):
			for tread: PackedVector2Array in node.get_meta(&"tread_cells"):
				stone.append(tread)
				index_polygon(shelter, tread)
		if node.has_meta(&"ground_outline_xz"):
			var outline: PackedVector2Array = node.get_meta(&"ground_outline_xz")
			if node.has_meta("high_gate_meadow") or node.name == &"NorthBank" or node.name == &"SouthBank":
				banks.append(outline)
				var area := Rect2(outline[0], Vector2.ZERO)
				for point in outline:
					area = area.expand(point)
				bounds = bounds.merge(area) if banks.size() > 1 else area
			else:
				exclude(outline)
				if node.has_meta(&"rain_floor_y"):
					roads.append({"outline": outline, "y": node.get_meta(&"rain_floor_y")})
				elif node.has_meta(&"stair_centerline_xz"):
					stone.append(outline)
					index_polygon(shelter, outline)
				elif String(node.name).begins_with("StoneBank"):
					stone.append(outline)
				else:
					index_polygon(shelter, outline)
		if node.has_meta(&"grass_exclusions"):
			for rim: PackedVector2Array in node.get_meta(&"grass_exclusions"):
				exclude(rim, true)
		if node.has_meta(&"grass_exclusion_xz"):
			exclude(node.get_meta(&"grass_exclusion_xz"), true)
		if node is CollisionShape3D and node.shape is BoxShape3D and not node.disabled:
			var half: Vector3 = node.shape.size * 0.5
			var footprint := PackedVector2Array()
			for corner in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]:
				var p: Vector3 = node.to_global(corner * half)
				footprint.append(Vector2(p.x, p.z))
			exclude(footprint, true)
			if node.get_parent() == pier or node.get_parent() == pier_step or node.get_parent().has_meta(&"timber_walk"):
				timber.append(footprint)
	for row: Array in full.layout.farm:
		exclude(full.ground_outline(full.points(row)), true)
	for row: Dictionary in full.layout.bridges:
		var a := Vector2(row.a[0], row.a[2])
		var b := Vector2(row.b[0], row.b[2])
		var edge := a.direction_to(b).orthogonal() * float(row.width) * 0.5
		var deck := PackedVector2Array([a - edge, b - edge, b + edge, a + edge])
		timber.append(deck)
		exclude(deck, true)

func exclude(outline: PackedVector2Array, blocks_rain := false) -> void:
	index_polygon(exclusions, outline)
	if blocks_rain:
		index_polygon(shelter, outline)

static func index_polygon(index: Dictionary, outline: PackedVector2Array) -> void:
	if outline.size() < 3:
		return
	var area := Rect2(outline[0], Vector2.ZERO)
	for point in outline:
		area = area.expand(point)
	var start := Vector2i((area.position / BIN_SIZE).floor())
	var end := Vector2i((area.end / BIN_SIZE).floor())
	for z in range(start.y, end.y + 1):
		for x in range(start.x, end.x + 1):
			var cell := Vector2i(x, z)
			if not index.has(cell):
				index[cell] = []
			index[cell].append(outline)

func dry_surface_at(point: Vector2) -> StringName:
	for deck in timber:
		if Geometry2D.is_point_in_polygon(point, deck):
			return &"wood"
	for paving in stone:
		if Geometry2D.is_point_in_polygon(point, paving):
			return &"stone"
	for road in roads:
		if Geometry2D.is_point_in_polygon(point, road.outline):
			return &"dirt"
	if is_finite(height_at(point)):
		return &"grass"
	return &"dirt"

func puddle_ground_height(point: Vector2) -> float:
	var cell := Vector2i((point / BIN_SIZE).floor())
	for outline: PackedVector2Array in shelter.get(cell, []):
		if Geometry2D.is_point_in_polygon(point, outline):
			return NAN
	for road in roads:
		if Geometry2D.is_point_in_polygon(point, road.outline):
			# The well's shallow paving lies immediately above the packed road.
			if road.has("lift"):
				return ground_y(point.y) + road.lift
			return 0.022 if Geometry2D.is_point_in_polygon(point, well_paving) else road.y
	return height_at(point)

func height_at(point: Vector2) -> float:
	var cell := Vector2i((point / BIN_SIZE).floor())
	if exclusions.has(cell):
		for outline: PackedVector2Array in exclusions[cell]:
			if Geometry2D.is_point_in_polygon(point, outline):
				return NAN
	for bank in banks:
		if Geometry2D.is_point_in_polygon(point, bank):
			return ground_y(point.y)
	return NAN

func ground_y(z: float) -> float:
	for i in range(1,grade.size()):
		var a: Array=grade[i-1];var b:Array=grade[i]
		if z<=b[0]:return lerpf(a[1],b[1],clampf(inverse_lerp(a[0],b[0],z),0,1))
	return float(grade[-1][1]) if not grade.is_empty() else 0.0
