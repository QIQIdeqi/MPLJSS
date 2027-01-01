extends "res://scripts/village_v2_full_layout.gd"
## The playable Greyford survey. Original V2 illustration calibration stays in
## its dedicated sample scene. Authoritative XYZ geometry is in metres.
const PLAN := "res://art/greyford_high_gate/layout.json"
const PAVING := preload("res://scripts/hd2d/village/paving.gd")
var grade_samples: Array
var authored_plan:Dictionary={}

func build(world: Node3D) -> void:
	assemble(world)

# Only the menu passes a stop signal. Finish each unit on the worker,
# then let the owner join and discard the entire off-tree generation.
func assemble(world: Node3D, retire: Semaphore = null) -> bool:
	if retire and retire.try_wait():
		return false
	for step in assembly_steps(world):
		step.call()
		if retire and retire.try_wait():
			return false
	return true

# One geometry recipe for both the off-tree prologue worker and a cold
# foreground handoff. Yield only between completed groups, never mid-mesh.
func assembly_steps(world: Node3D) -> Array[Callable]:
	host = world
	layout = authored_plan if not authored_plan.is_empty() else JSON.parse_string(FileAccess.get_file_as_string(PLAN))
	grade_samples = layout.height_bands
	var left := points(layout.paths.north_bank)
	var right := points(layout.paths.south_bank)
	var grass: StandardMaterial3D = host._tiled_mat("tile_grass.png", Vector3.ONE)
	var stone := TERRACE_STAIRS.stone_material()
	var steps: Array[Callable] = [_banks.bind(left, right, grass),
			_paths.bind(left, right, grass, stone), _farm.bind(left, right)]
	# Keep the survey order, but let the foreground handoff yield between
	# complete buildings rather than constructing the entire street at once.
	for row: Dictionary in layout.buildings:
		steps.append(_place_buildings.bind([row]))
	steps.append(_finish_yards.bind(stone))
	return steps

func _banks(left: PackedVector3Array, right: PackedVector3Array, grass: StandardMaterial3D) -> void:
	_bank("WestMeadow", left, -18.15, true, grass)
	_bank("EastMeadow", right, 18.15, false, grass)
	# The river is the seam between banks, never a flat road-block decal.
	water(left, right)
	_scenic_outskirts(left, right, grass)

func _paths(left: PackedVector3Array, right: PackedVector3Array,
		grass: StandardMaterial3D, stone: StandardMaterial3D) -> void:
	var dirt: StandardMaterial3D = host._tiled_mat("tile_dirt_road.png", Vector3.ONE)
	var cobble: StandardMaterial3D = host._tiled_mat("tile_stone_bank.png", Vector3.ONE)
	PAVING.new().build(self, [left, right], grass, dirt, cobble, stone)

func _farm(left: PackedVector3Array, right: PackedVector3Array) -> void:
	_quay(left)
	_quay(right)
	for row: Dictionary in layout.bridges:
		build_bridge(row)
		get_node(NodePath(row.id)).set_meta("high_gate_floor", true)
	_build_fields()

func _finish_yards(stone: StandardMaterial3D) -> void:
	for row: Dictionary in layout.buildings:
		if row.has("yaw") and row.id!="Watermill":
			get_node(NodePath(row.id)).rotation_degrees.y=row.yaw
		if row.has("size"):
			get_node(NodePath(row.id)).scale = vec(row.size)
	_seat_pier()
	_well_medallion()
	_gate_threshold()
	for edge:Dictionary in layout.masonry:
		_masonry_band(edge)
	for row: Dictionary in layout.walls:
		var rim := points(row.points)
		_retain_wall(row.id,rim,stone)

func height_at(z: float) -> float:
	for i in range(1,grade_samples.size()):
		var a: Array = grade_samples[i-1]
		var b: Array = grade_samples[i]
		if z <= b[0]:
			return lerpf(a[1],b[1],clampf(inverse_lerp(a[0],b[0],z),0.,1.))
	return float(grade_samples[-1][1])

func _bank(label: String, edge: PackedVector3Array, outer: float, west: bool, mat: Material) -> void:
	# Add samples on each exact break in the height field.
	var zs: Array[float] = []
	for p in edge:
		zs.append(p.z)
	for pair: Array in grade_samples:
		if float(pair[0])>edge[0].z and float(pair[0])<edge[-1].z:
			zs.append(float(pair[0]))
	zs.sort()
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var edge2 := PackedVector2Array()
	for i in zs.size():
		var z := zs[i]
		var x := _shore_x(edge,z)
		edge2.append(Vector2(x,z))
		if i==0: continue
		var z0 := zs[i-1]
		var x0 := edge2[-2].x
		var a := Vector3(outer,height_at(z0),z0)
		var b := Vector3(x0,height_at(z0),z0)
		var c := Vector3(x,height_at(z),z)
		var d := Vector3(outer,height_at(z),z)
		if west:
			emit_triangle(tool,a,b,c);emit_triangle(tool,a,c,d)
		else:
			emit_triangle(tool,a,c,b);emit_triangle(tool,a,d,c)
	var mesh := add_mesh(label,tool.commit(),mat,true)
	edge2.append(Vector2(outer,zs[-1]));edge2.append(Vector2(outer,zs[0]))
	mesh.set_meta("ground_outline_xz",edge2)
	mesh.set_meta("high_gate_floor",true)
	mesh.set_meta("high_gate_meadow",true)

## Landscape outside WALK_HULL is only scenery. Match the original bank
## vertices exactly at the seam and extend beyond the camera's 60 m far plane.
## No high_gate_floor tag, grass-sampler outline, collider or story anchor.
func _scenic_outskirts(left: PackedVector3Array, right: PackedVector3Array, mat: Material) -> void:
	var terrain := SurfaceTool.new()
	terrain.begin(Mesh.PRIMITIVE_TRIANGLES)
	var zs: Array[float] = []
	for p in left: zs.append(p.z)
	for band in grade_samples:
		if float(band[0]) > left[0].z and float(band[0]) < left[-1].z:
			zs.append(float(band[0]))
	zs.sort()
	for side in [-1.0, 1.0]:
		var xs: Array[float] = []
		for distance in [0., 1.2, 3.0, 6.0, 12.0, 24.0, 48.0, 70.0]:
			xs.append(side * (18.15 + distance))
		xs.sort()
		for i in range(1, zs.size()):
			if is_equal_approx(zs[i], zs[i-1]): continue
			for j in range(1, xs.size()):
				_scenic_quad(terrain, xs[j-1], xs[j], xs[j-1], xs[j], zs[i-1], zs[i], left[0].z, left[-1].z)
	# Continue each end of the actual river as it meanders out of the map;
	# retain the exact existing mesh and UVs within the playable survey.
	var river := get_node("River") as MeshInstance3D
	var stream := SurfaceTool.new()
	stream.begin(Mesh.PRIMITIVE_TRIANGLES)
	stream.append_from(river.mesh, 0, Transform3D.IDENTITY)
	for end: int in [0, left.size()-1]:
		var direction := -1.0 if end == 0 else 1.0
		var z0 := left[end].z
		var previous_left := left[end]
		var previous_right := right[end]
		var west_quay := PackedVector3Array([previous_left])
		var east_quay := PackedVector3Array([previous_right])
		for distance: float in [1.2, 3., 6., 12., 24., 48., 70.]:
			var z1: float = left[end].z + direction * distance
			var drift := sin(distance * .13) * minf(distance * .3, 3.1)
			var next_left := Vector3(left[end].x + drift, 0, z1)
			var next_right := Vector3(right[end].x + drift + minf(distance * .04, 1.5), 0, z1)
			next_left.y = _scenic_height(next_left.x, z1, left[0].z, left[-1].z)
			next_right.y = _scenic_height(next_right.x, z1, left[0].z, left[-1].z)
			# Grid subdivisions agree with the west/east side strips at the corners.
			var rows: Array = [
				[-88.15, -66.15, -42.15, -30.15, -24.15, -21.15, -19.35, -18.15, previous_left.x],
				[previous_right.x, 18.15, 19.35, 21.15, 24.15, 30.15, 42.15, 66.15, 88.15],
			]
			var next_rows: Array = [rows[0].duplicate(), rows[1].duplicate()]
			next_rows[0][-1] = next_left.x
			next_rows[1][0] = next_right.x
			for side in 2:
				for j in range(1, rows[side].size()):
					_scenic_quad(terrain, rows[side][j-1], rows[side][j], next_rows[side][j-1], next_rows[side][j], z0, z1, left[0].z, left[-1].z)
			var a := Vector3(previous_left.x, -.13, z0)
			var b := Vector3(previous_right.x, -.13, z0)
			var c := Vector3(next_right.x, -.13, z1)
			var d := Vector3(next_left.x, -.13, z1)
			var corners: Array = [a,b,c,a,c,d] if direction > 0 else [a,c,b,a,d,c]
			for v in corners:
				stream.set_normal(Vector3.UP)
				stream.set_uv(Vector2(Vector2(v.x,v.z).dot(Vector2(.93,.36)), 0.0 if v == a or v == d else 1.0))
				stream.add_vertex(v)
			west_quay.append(next_left)
			east_quay.append(next_right)
			previous_left = next_left
			previous_right = next_right
			z0 = z1
		_quay(west_quay)
		_quay(east_quay)
	river.mesh = stream.commit()
	var landscape := add_mesh("ScenicOutskirts", terrain.commit(), mat, false)
	landscape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	landscape.set_meta("scenic_only", true)

func _scenic_quad(tool: SurfaceTool, x0: float, x1: float, x2: float, x3: float, z0: float, z1: float, north: float, south: float) -> void:
	var a := Vector3(x0, _scenic_height(x0,z0,north,south), z0)
	var b := Vector3(x1, _scenic_height(x1,z0,north,south), z0)
	var c := Vector3(x3, _scenic_height(x3,z1,north,south), z1)
	var d := Vector3(x2, _scenic_height(x2,z1,north,south), z1)
	if z1 > z0:
		emit_triangle(tool,a,b,c);emit_triangle(tool,a,c,d)
	else:
		emit_triangle(tool,a,c,b);emit_triangle(tool,a,d,c)

func _scenic_height(x: float, z: float, north: float, south: float) -> float:
	var distance := maxf(maxf(absf(x)-18.15, north-z), z-south)
	# Seam and first metre stay flat; rolling distant slopes gradually
	# meet the existing mountain horizon, without a new navigable area.
	var hill := smoothstep(1.2, 12.0, distance)
	var undulation := .48 + .26*sin(x*.24+z*.12) + .22*cos(z*.34-x*.13)
	return height_at(z) + hill * undulation * (1.0+smoothstep(12.0,45.0,distance)*3.0)

## The original ground is registered for gameplay before this main-thread
## presentation pass. Cut the actual visual triangles beneath the authored
## room slab instead of hiding grass while the sloping terrain pierces it.
func relieve_room_ground(room: Rect2, ceiling: float) -> void:
	var marker := Node3D.new()
	marker.name = "RoomTerrainRelief"
	var grass_rim := room.grow(.08) # blade lean never pokes through the sill
	var outline := PackedVector2Array([grass_rim.position, Vector2(grass_rim.end.x,grass_rim.position.y), grass_rim.end, Vector2(grass_rim.position.x,grass_rim.end.y)])
	marker.set_meta("grass_exclusion_xz", outline)
	add_child(marker)
	for child in get_children():
		if not child is MeshInstance3D or not child.has_meta("high_gate_floor"):continue
		var mesh := child as MeshInstance3D
		var box := mesh.get_aabb()
		if not room.intersects(Rect2(Vector2(box.position.x,box.position.z),Vector2(box.size.x,box.size.z))):continue
		_recess(mesh, room, ceiling, Transform3D.IDENTITY)


func _seat_pier() -> void:
	# A level deck meets a sloping meadow. Use the actual yaw and height of
	# each timber slab, including while the village is built off-tree.
	var meadow := get_node("EastMeadow") as MeshInstance3D
	for name_in_hut in ["Landing", "ShoreStep"]:
		var body := get_node("FishingHut/"+name_in_hut) as StaticBody3D
		var collider := body.get_child(0) as CollisionShape3D
		var size := (collider.shape as BoxShape3D).size
		var frame: Transform3D = host.chain_xform(self).affine_inverse() * host.chain_xform(collider)
		var footprint := Vector2(size.x, size.z)
		var rect := Rect2(-footprint*.5, footprint)
		if name_in_hut == "Landing":
			# The solid voxel boards run from -42 to +43 two-centimetre cells.
			rect.position.y += .01
		# The board vertices and bank cut traverse different float transforms.
		# Leave one weld tolerance for rounding and close the exposed earth.
		_recess(meadow, rect.grow(PAVING.WELD), size.y*.5 - .012, frame, true)
	# Keep the bank's underlying mesh in sync with the rendered cut.
	for shape: CollisionShape3D in meadow.find_children("*", "CollisionShape3D", true, false):
		if shape.shape is ConcavePolygonShape3D:
			shape.shape = meadow.mesh.create_trimesh_shape()


func _recess(mesh: MeshInstance3D, room: Rect2, ceiling: float, frame: Transform3D, seal := false) -> void:
	# get_faces() rounds to 0.1 mm. Keep exact shared render vertices at joints.
	var arrays := mesh.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var faces := PackedVector3Array()
	if arrays[Mesh.ARRAY_INDEX] == null:
		faces = vertices
	else:
		for index in arrays[Mesh.ARRAY_INDEX]:
			faces.append(vertices[index])
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inverse := frame.affine_inverse()
	var edges := [Vector3(0,room.position.x,1), Vector3(0,room.end.x,-1),
			Vector3(2,room.position.y,1), Vector3(2,room.end.y,-1)]
	for i in range(0,faces.size(),3):
		var inside := PackedVector3Array([faces[i],faces[i+1],faces[i+2]])
		var projected := inverse * inside
		var extent := Rect2(Vector2(projected[0].x, projected[0].z), Vector2.ZERO)
		for vertex in projected:
			extent = extent.expand(Vector2(vertex.x, vertex.z))
		if not room.intersects(extent):
			emit_triangle(tool, faces[i], faces[i+1], faces[i+2])
			continue
		for edge: Vector3 in edges:
			var normal := frame.basis[int(edge.x)] * edge.z
			var plane := Plane(normal, normal.dot(frame.origin)+edge.y*edge.z)
			_emit_room_poly(tool, _clip_room_half(inside, plane, false))
			inside = _clip_room_half(inside, plane, true)
			if inside.size()<3:
				break
		# Only the meadow continues underneath. Lowering the courtyard
		# as well would recreate a pair of coplanar surfaces inside.
		if inside.size() >= 3 and not mesh.has_meta("paving_cells"):
			var original := inside.duplicate()
			for j in inside.size():
				inside[j].y = minf(inside[j].y, frame.origin.y+ceiling)
			_emit_room_poly(tool, inside)
			if seal:
				var rim := inverse * original
				for j in inside.size():
					if inside[j-1] == original[j-1] and inside[j] == original[j]:
						continue
					for edge: Vector3 in edges:
						var axis := int(edge.x)
						if absf(rim[j-1][axis]-edge.y) < PAVING.WELD and absf(rim[j][axis]-edge.y) < PAVING.WELD:
							_emit_room_poly(tool, PackedVector3Array([original[j-1], original[j], inside[j], inside[j-1]]))
							break
	mesh.mesh = tool.commit()


func _clip_room_half(poly: PackedVector3Array, plane: Plane, keep_inside: bool) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i+1)%poly.size()]
		var av := plane.distance_to(a)
		var bv := plane.distance_to(b)
		if (av >= 0 if keep_inside else av <= 0):
			out.append(a)
		# Always interpolate from the same end on both adjacent triangles.
		if av * bv < 0:
			out.append(a.lerp(b,av/(av-bv)) if av < bv else b.lerp(a,bv/(bv-av)))
	return out


func _emit_room_poly(tool: SurfaceTool, poly: PackedVector3Array) -> void:
	for i in range(1,poly.size()-1):
		if (poly[i]-poly[0]).cross(poly[i+1]-poly[0]).length_squared()>0.0000000001:
			emit_triangle(tool,poly[0],poly[i],poly[i+1])

static func _shore_x(edge: PackedVector3Array, z: float) -> float:
	for i in range(1,edge.size()):
		if z<=edge[i].z:
			return lerpf(edge[i-1].x,edge[i].x,clampf(inverse_lerp(edge[i-1].z,edge[i].z,z),0,1))
	return edge[-1].x

func _quay(edge: PackedVector3Array) -> void:
	var t := SurfaceTool.new();t.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1,edge.size()):
		var a := edge[i-1];var b:=edge[i]
		var c:=Vector3(b.x,-0.16,b.z);var d:=Vector3(a.x,-0.16,a.z)
		emit_triangle(t,a,b,c);emit_triangle(t,a,c,d)
		emit_triangle(t,c,b,a);emit_triangle(t,d,c,a)
	add_mesh("QuayStone",t.commit(),host._tiled_mat("tile_stone_bank.png",Vector3.ONE),false)

func _retain_wall(id: String, rim: PackedVector3Array, stone: Material) -> void:
	_courses(id+"Cap", rim, .23, .22, .47, stone)


func _masonry_band(edge: Dictionary) -> void:
	var mat: StandardMaterial3D = host._tiled_mat("tile_stone_bank.png", Vector3.ONE)
	_courses(edge.id, points(edge.points), .184, edge.height, .38, mat)


func _courses(id: String, path: PackedVector3Array, width: float, height: float,
		block: float, mat: Material) -> MeshInstance3D:
	# Adjacent runs share a mitre. Interpolate both edges between mitres to
	# keep a narrow mortar gap even at the inside corners of retaining walls.
	var sides := PackedVector3Array()
	for i in path.size():
		var v := path[i]
		var incoming := path[maxi(0, i-1)].direction_to(v)
		var outgoing := v.direction_to(path[mini(i+1, path.size()-1)])
		var u := Vector2(incoming.x, incoming.z).normalized()
		var w := Vector2(outgoing.x, outgoing.z).normalized()
		var mid := (u+w).normalized()
		var scale_factor := width * .5 / maxf(.5, mid.dot(u if i else w))
		sides.append(Vector3(-mid.y, 0, mid.x) * scale_factor)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3.UP * height
	for i in range(1, path.size()):
		var a := path[i-1]
		var b := path[i]
		var length := a.distance_to(b)
		var count := maxi(1, ceili(length / block))
		var half_joint := minf(.005 / maxf(.001, length), .1 / count)
		for k in count:
			var f := k / float(count) + half_joint
			var g := (k+1) / float(count) - half_joint
			var c := a.lerp(b, f)
			var d := a.lerp(b, g)
			var l := sides[i-1].lerp(sides[i], f)
			var r := sides[i-1].lerp(sides[i], g)
			var quad := PackedVector3Array([c-l, d-r, d+r, c+l])
			for j in 4:
				var start := quad[j-1]
				var end := quad[j]
				emit_triangle(tool, start, end, start+top)
				emit_triangle(tool, end, end+top, start+top)
			emit_triangle(tool, c-l+top, d-r+top, d+r+top)
			emit_triangle(tool, c-l+top, d+r+top, c+l+top)
	var wall := add_mesh(id, tool.commit(), mat, false)
	wall.set_meta("high_gate_masonry", true)
	return wall


func _build_fields() -> void:
	for i in layout.farm.size():
		var sample=FARM_SAMPLE.instantiate()
		sample.name="FarmSample" if i==layout.farm.size()-1 else "FarmPlot_%d"%i
		sample.auto_build_on_ready=false
		sample.position.y=height_at(points(layout.farm[i])[0].z)
		add_child(sample)
		var crops: Array=[]
		for j in 7:
			crops.append({"id":GARDEN_CROPS[i%5][j],"along":0.40 if j%2 else 0.58,"depth":(j+.5)/7.0,"flip":j%2==0})
		sample.build(host,points(layout.farm[i]),{"furrow_count":1,"crop_layout":crops,"crop_scale":1.05,"berm_width":.08,"edge_details":false,"fence_north":false,"fence_east":false,"fence_west":false})

func _pigment(tint:Color,glow:=false)->StandardMaterial3D:
	var mat:=StandardMaterial3D.new();mat.albedo_color=tint;mat.roughness=.9
	if glow:
		mat.emission_enabled=true;mat.emission=tint;mat.emission_energy_multiplier=.55
	return mat

func _well_medallion()->void:
	var center:=vec(layout.buildings.filter(func(r):return r.id=="Well")[0].position)
	var layers:=[[.46,.65,.064,Color("#9fadaf")],[.66,.74,.045,Color("#536b64")],[.78,.90,.035,Color("#e0c49a")]]
	for layer in layers:
		var t:=SurfaceTool.new();t.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 20:
			var a:=Vector2.from_angle(i*TAU/20.+.008);var b:=Vector2.from_angle((i+1)*TAU/20.-.008)
			var corners:=PackedVector3Array()
			for k:Vector2 in [a*float(layer[0]),a*float(layer[1]),b*float(layer[1]),b*float(layer[0])]:
				corners.append(center+Vector3(k.x,layer[2],k.y))
			emit_triangle(t,corners[0],corners[1],corners[2]);emit_triangle(t,corners[0],corners[2],corners[3])
		var n:=add_mesh("WellInlay",t.commit(),_pigment(layer[3]),false);n.set_meta("high_gate_floor",true)

func _gate_threshold()->void:
	var center:=vec(layout.buildings.filter(func(r):return r.id=="Runegate")[0].position)
	var t:=SurfaceTool.new();t.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 9:
		var a:=center+Vector3(-.95+i*.211,.056,0.025)
		var b:=a+Vector3(.192,0,0);var c:=b+Vector3(0,0,.13);var e:=a+Vector3(0,0,.13)
		emit_triangle(t,a,b,c);emit_triangle(t,a,c,e)
	var n:=add_mesh("GateThreshold",t.commit(),_pigment(Color("#70d7cc"),true),false);n.set_meta("high_gate_floor",true)
