extends Node3D

const ASSET_DIR := "res://art/village_v2/"
const DATA := ASSET_DIR + "full_restoration/layout.json"
const FACETS := preload("res://scripts/village_v2_faceted_landmark.gd")
const CORNER_HOUSE := preload("res://scripts/village_v2_corner_house.gd")
const FARM_SAMPLE := preload("res://scenes/village_v2_farm_edge_sample.tscn")
const TERRACE_STAIRS := preload("res://scripts/village_v2_terrace_stairs.gd")
const GARDEN_CROPS := [
	["carrot_top", "sprout", "carrot_top", "sprout", "carrot_top", "sprout", "carrot_top"],
	["cabbage", "lettuce", "cabbage", "cabbage", "lettuce", "cabbage", "lettuce"],
	["herb", "carrot_top", "herb", "herb", "carrot_top", "herb", "carrot_top"],
	["lettuce", "cabbage", "lettuce", "lettuce", "cabbage", "lettuce", "cabbage"],
	["staked_tomato", "herb", "staked_tomato", "herb", "staked_tomato", "herb", "staked_tomato"],
]
const NORTH_ROADS := ["northern_road", "east_road", "southeast_road", "gate_entry", "alchemy_road", "west_stair_road"]
const ROAD_HEIGHT := 0.019

var layout: Dictionary
var host: Node3D
var textures: Dictionary[String, Texture2D] = {}
var landmark_facets: Array[Node3D] = []

func build(world: Node3D) -> void:
	host = world
	layout = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	var north := points(layout.paths.north_bank)
	var south := points(layout.paths.south_bank)
	var north_ground := north.duplicate()
	north_ground.append(Vector3(34, 0, -11.9))
	north_ground.append(Vector3(-35, 0, -11.9))
	var south_ground := south.duplicate()
	south_ground.append(Vector3(34, 0, 20))
	south_ground.append(Vector3(-35, 0, 20))
	surface("NorthBank", north_ground, host._tiled_mat("tile_grass.png", Vector3.ONE), true)
	surface("SouthBank", south_ground, host._tiled_mat("tile_grass.png", Vector3.ONE), true)
	water(north,south)
	for bank in [north, south]:
		var stones := raised(bank, 0.016)
		surface("StoneBank", ribbon(stones, 0.32), host._tiled_mat("tile_stone_bank.png", Vector3.ONE), false)
	for road_id: String in layout.paths:
		if road_id.ends_with("_bank") or road_id in NORTH_ROADS:
			continue
		var road_outline := ground_outline(ribbon(points(layout.paths[road_id]), 1.05))
		for land in Geometry2D.intersect_polygons(road_outline, ground_outline(south_ground)):
			build_dirt_surface(land, host._tiled_mat("tile_dirt_road.png", Vector3.ONE),
				ROAD_HEIGHT, road_id, road_id + "_fringe")
	build_well_plaza(north_ground)
	build_garden()
	preload("res://scripts/village_v2_farm_props.gd").build(self)
	for bridge in layout.bridges:
		build_bridge(bridge)
	var platform := points(layout.platform)
	var perimeter := PackedVector2Array()
	for p in platform:
		perimeter.append(Vector2(p.x,p.z))
	var stone := TERRACE_STAIRS.stone_material()
	var mouths: Array[PackedVector2Array] = []
	for stair in layout.stairs:
		var mesh := TERRACE_STAIRS.build(self,stair,stone)
		var path: PackedVector2Array = mesh.get_meta(&"stair_centerline_xz")
		var rim: PackedVector2Array = mesh.get_meta(&"ground_outline_xz")
		var last := path.size()-1
		perimeter.append(rim[last])
		perimeter.append(rim[last+1])
		mouths.append(PackedVector2Array([path[last-1],path[last]]))
	var platform_points := PackedVector3Array()
	var hull := Geometry2D.convex_hull(perimeter)
	hull.remove_at(hull.size()-1)
	for mouth in mouths:
		hull = clip_platform(hull,mouth[1],mouth[0].direction_to(mouth[1]))
	for point in hull:
		platform_points.append(Vector3(point.x,0.71,point.y))
	surface("AlchemyTerrace", platform_points, host._tiled_mat("tile_dirt_road.png",Vector3.ONE), true)
	TERRACE_STAIRS.foundation(self,platform_points,stone)
	place_landmarks()
	place_greenery()
	preload("res://scripts/village_v2_se_street_env.gd").build(self)
	preload("res://scripts/village_v2_mill_garden.gd").build(self)

func build_garden() -> void:
	if layout.farm.is_empty():
		return
	# A worn headland links the stepping stones and both troughs to the riverside road.
	# Its surface sits below the stone tops and the raised planting beds.
	var path_outline := PackedVector2Array([
		Vector2(-7.13, 4.78), Vector2(-6.75, 4.53), Vector2(-6.29, 4.30),
		Vector2(-5.91, 4.00), Vector2(-5.66, 3.90), Vector2(-5.25, 4.00),
		Vector2(-4.61, 4.34), Vector2(-3.95, 4.59), Vector2(-3.23, 4.88),
		Vector2(-2.81, 5.05), Vector2(-2.75, 5.19), Vector2(-2.90, 5.33),
		Vector2(-3.34, 5.50), Vector2(-3.38, 5.69), Vector2(-3.10, 5.93),
		Vector2(-2.99, 6.14), Vector2(-3.07, 6.29), Vector2(-3.29, 6.41),
		Vector2(-3.59, 6.44), Vector2(-3.92, 6.35), Vector2(-4.33, 6.13),
		Vector2(-4.64, 5.97), Vector2(-5.01, 5.91), Vector2(-5.54, 5.90),
		Vector2(-5.88, 5.83), Vector2(-6.50, 5.55), Vector2(-6.66, 5.42),
		Vector2(-6.78, 5.17), Vector2(-7.07, 4.98),
	])
	build_dirt_surface(path_outline, host._tiled_mat("tile_dirt_road.png", Vector3.ONE), 0.005, "FarmPaths", "FarmPathFringe")
	for row_index in layout.farm.size():
		var sample = FARM_SAMPLE.instantiate()
		var outside_edge: bool = row_index == layout.farm.size() - 1
		sample.name = "FarmSample" if outside_edge else "FarmPlot_%d" % row_index
		sample.auto_build_on_ready = false
		add_child(sample)
		var crops := []
		var species: Array = GARDEN_CROPS[row_index % GARDEN_CROPS.size()]
		for i in species.size():
			crops.append({
				"id": species[i], "along": 0.44 if i % 2 == 0 else 0.56,
				"depth": (i + 0.5) / species.size(), "flip": i % 2 == 0,
			})
		sample.build(host, points(layout.farm[row_index]), {
			"furrow_count": 1, "crop_layout": crops, "crop_scale": 0.86,
			"berm_width": 0.038, "edge_details": false,
			"fence_north": false, "fence_west": false, "fence_east": outside_edge,
			"fence_side_inset": -0.20, "fence_return_depth": 0.95,
		})

func build_well_plaza(north_ground: PackedVector3Array) -> void:
	# The west edge follows the riverside house, then opens toward the bridge.
	var outline := PackedVector2Array([
		Vector2(-0.45, 0.30), Vector2(0.38, 0.04), Vector2(1.21, 0.61),
		Vector2(2.18, 1.02), Vector2(2.82, 0.97), Vector2(3.29, 1.38),
		Vector2(3.42, 1.96), Vector2(3.30, 2.29), Vector2(3.60, 2.70),
		Vector2(3.71, 3.19), Vector2(3.34, 3.55), Vector2(2.79, 3.74),
		Vector2(2.09, 3.87), Vector2(1.39, 3.86), Vector2(0.76, 3.74),
		Vector2(0.10, 3.81), Vector2(-0.33, 3.36), Vector2(0.04, 2.67),
		Vector2(0.31, 2.15), Vector2(0.08, 1.65), Vector2(-0.30, 1.28),
	])
	for road_id in NORTH_ROADS:
		var width := 1.05 if road_id in ["gate_entry", "alchemy_road", "west_stair_road"] else 1.55
		var road := ground_outline(ribbon(points(layout.paths[road_id]), width))
		var merged := Geometry2D.merge_polygons(outline, road)
		if merged.size() != 1:
			push_error("Well plaza road does not connect: " + road_id)
			return
		outline = merged[0]

	var rounded := PackedVector2Array()
	for i in outline.size():
		var p := outline[i]
		var before := outline[posmod(i - 1, outline.size())]
		var after := outline[(i + 1) % outline.size()]
		var start := p.move_toward(before, minf(0.38, p.distance_to(before) * 0.35))
		var finish := p.move_toward(after, minf(0.38, p.distance_to(after) * 0.35))
		for step in 4:
			var t := step / 3.0
			rounded.append(start.lerp(p, t).lerp(p.lerp(finish, t), t))
	var shore := ground_outline(north_ground)
	var dirt: StandardMaterial3D = host._tiled_mat("tile_dirt_road.png", Vector3.ONE)
	for piece in Geometry2D.intersect_polygons(rounded, shore):
		build_dirt_surface(piece, dirt, ROAD_HEIGHT, "WellPlazaRoad", "WellPlazaFringe")

	var well := Vector2(2.3872, 2.499)
	for row: Dictionary in layout.buildings:
		if row.id == "Well":
			well = Vector2(row.position[0], row.position[2])
			break
	var paving: StandardMaterial3D = host._tiled_mat("tile_stone_bank.png", Vector3.ONE).duplicate()
	paving.albedo_color = Color("#e8d6ba")
	paving.emission_enabled = true
	paving.emission_texture = paving.albedo_texture
	paving.emission_energy_multiplier = 0.26
	paving.uv1_scale = Vector3.ONE * 1.75
	var ring := SurfaceTool.new()
	ring.begin(Mesh.PRIMITIVE_TRIANGLES)
	var paving_outline := PackedVector2Array()
	for i in 32:
		var a := Vector2.from_angle(TAU * i / 32)
		var b := Vector2.from_angle(TAU * (i + 1) / 32)
		var outer := Vector2(0.88, 0.76)
		var inner := Vector2(0.20, 0.16)
		paving_outline.append(well + a * outer)
		emit_triangle(ring, at_height(well + a * outer, 0.022), at_height(well + b * outer, 0.022), at_height(well + a * inner, 0.022))
		emit_triangle(ring, at_height(well + a * inner, 0.022), at_height(well + b * outer, 0.022), at_height(well + b * inner, 0.022))
	var paving_mesh := add_mesh("WellStonePaving", ring.commit(), paving, false)
	paving_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	paving_mesh.set_meta(&"stone_outline_xz", paving_outline)

func build_dirt_surface(outline: PackedVector2Array, dirt: StandardMaterial3D, height: float, core_name: String, fringe_name: String) -> void:
	if Geometry2D.is_polygon_clockwise(outline):
		outline.reverse()
	var core := PackedVector3Array()
	for i in outline.size():
		var p := outline[i]
		var before := p - outline[posmod(i - 1, outline.size())]
		var after := outline[(i + 1) % outline.size()] - p
		# A counter-clockwise XZ outline has its interior to the left.
		var inward_a := Vector2(-before.y, before.x).normalized()
		var inward_b := Vector2(-after.y, after.x).normalized()
		var bisector := (inward_a + inward_b).normalized()
		var inset := (0.15 + 0.035 * sin(p.x * 12.0 + p.y * 18.0)) / maxf(0.55, bisector.dot(inward_a))
		inset = minf(inset, minf(before.length(), after.length()) * 0.42)
		core.append(at_height(p + bisector * inset, height))
	var road := surface(core_name, core, dirt, false)
	if road == null:
		return
	road.set_meta(&"ground_outline_xz", outline)
	road.set_meta(&"rain_floor_y", height)
	road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var fringe := SurfaceTool.new()
	fringe.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in outline.size():
		var j := (i + 1) % outline.size()
		var a := at_height(outline[i], height)
		var b := at_height(outline[j], height)
		for point in [core[i], a, b, core[i], b, core[j]]:
			fringe.set_color(Color.WHITE if point == core[i] or point == core[j] else Color(1, 1, 1, 0))
			fringe.set_normal(Vector3.UP)
			fringe.set_uv(Vector2(point.x, point.z))
			fringe.add_vertex(point)
	var material: StandardMaterial3D = dirt.duplicate()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	add_mesh(fringe_name, fringe.commit(), material, false).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func ground_outline(vertices: PackedVector3Array) -> PackedVector2Array:
	var polygon := PackedVector2Array()
	for p in vertices:
		polygon.append(Vector2(p.x, p.z))
	return polygon

static func at_height(point: Vector2, y: float) -> Vector3:
	return Vector3(point.x, y, point.y)

func clip_platform(poly: PackedVector2Array, origin: Vector2, inward: Vector2) -> PackedVector2Array:
	var clipped := PackedVector2Array()
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i+1)%poly.size()]
		var da := (a-origin).dot(inward)+0.005
		var db := (b-origin).dot(inward)+0.005
		if da >= 0.0:
			clipped.append(a)
		if (da >= 0.0) != (db >= 0.0):
			clipped.append(a.lerp(b,da/(da-db)))
	return clipped

static func vec(value: Array) -> Vector3:
	return Vector3(value[0],value[1],value[2])

static func points(values: Array) -> PackedVector3Array:
	var result := PackedVector3Array()
	for p in values:
		result.append(vec(p))
	return result

func raised(path: PackedVector3Array, y: float) -> PackedVector3Array:
	var result := PackedVector3Array()
	for p in path:
		result.append(Vector3(p.x,y,p.z))
	return result

func north_bank_z(x: float) -> float:
	var bank: Array = layout.paths.north_bank
	var previous := vec(bank[0])
	for i in range(1, bank.size()):
		var following := vec(bank[i])
		if x <= following.x:
			return lerpf(previous.z, following.z, clampf(inverse_lerp(previous.x, following.x, x), 0.0, 1.0))
		previous = following
	return previous.z

func ribbon(path: PackedVector3Array, width: float) -> PackedVector3Array:
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	for i in path.size():
		var direction := path[mini(i+1,path.size()-1)] - path[maxi(i-1,0)]
		var sideways := Vector3(-direction.z,0,direction.x).normalized()*width*(0.49 + 0.045*sin(i*5.0))
		left.append(path[i]+sideways)
		right.append(path[i]-sideways)
	right.reverse()
	left.append_array(right)
	return left

func surface(node_name: String, vertices: PackedVector3Array, material: Material, solid: bool) -> MeshInstance3D:
	var polygon := PackedVector2Array()
	for value in vertices:
		polygon.append(Vector2(value.x,value.z))
	var indices := Geometry2D.triangulate_polygon(polygon)
	if indices.is_empty():
		push_error("Cannot triangulate " + node_name)
		return null
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0,indices.size(),3):
		var a := vertices[indices[i]]
		var b := vertices[indices[i+1]]
		var c := vertices[indices[i+2]]
		if (c-a).cross(b-a).y < 0.0:
			var swap := b
			b = c
			c = swap
		emit_triangle(tool,a,b,c)
	var ground := add_mesh(node_name,tool.commit(),material,solid)
	ground.set_meta(&"ground_outline_xz", polygon)
	return ground

func emit_triangle(tool: SurfaceTool, a: Vector3,b: Vector3,c: Vector3) -> void:
	var normal := (c-a).cross(b-a).normalized()
	for p: Vector3 in [a,b,c]:
		tool.set_normal(normal)
		tool.set_uv(Vector2(p.x,p.z))
		tool.add_vertex(p)

func add_mesh(node_name: String, mesh: ArrayMesh, material: Material, solid: bool) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	add_child(instance,true)
	if solid:
		instance.create_trimesh_collision()
	return instance

func water(north: PackedVector3Array,south: PackedVector3Array) -> void:
	var polygon := PackedVector2Array()
	for p in north:
		polygon.append(Vector2(p.x,p.z))
	for i in range(south.size()-1,-1,-1):
		polygon.append(Vector2(south[i].x,south[i].z))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in Geometry2D.triangulate_polygon(polygon):
		var p := polygon[i]
		tool.set_normal(Vector3.UP)
		tool.set_uv(Vector2(p.dot(Vector2(0.93,0.36)),0.0 if i < north.size() else 1.0))
		tool.add_vertex(Vector3(p.x,-0.13,p.y))
	var mat := ShaderMaterial.new()
	mat.shader = host.WATER_SHADER
	var water_node := add_mesh("River",tool.commit(),mat,false)
	water_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func build_bridge(data: Dictionary) -> void:
	var a := vec(data.a)
	var b := vec(data.b)
	var width: float = data.width
	var axis := Vector3(b.x-a.x,0,b.z-a.z).normalized()
	var side := Vector3(-axis.z,0,axis.x)*(width/2.0)
	var deck := SurfaceTool.new()
	deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := maxi(6,ceili(a.distance_to(b)/0.17))
	var mat: Material = host._tiled_mat("tile_bridge_plank.png",Vector3.ONE)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("#694325")
	for i in range(steps):
		var p := bridge_point(a,b,float(i)/steps,data)
		var q := bridge_point(a,b,float(i+1)/steps,data)
		var needed := (q-p).cross(side).y > 0.0
		if needed:
			emit_triangle(deck,p-side,p+side,q-side)
			emit_triangle(deck,q-side,p+side,q+side)
		else:
			emit_triangle(deck,p-side,q-side,p+side)
			emit_triangle(deck,q-side,q+side,p+side)
		mesh_beam("TreadJoint",p-side+Vector3.UP*0.009,p+side+Vector3.UP*0.009,0.021,0.012,dark)
		for sign_side in [-1.0,1.0]:
			var offset: Vector3 = side * sign_side + Vector3.UP*0.34
			mesh_beam("Handrail",p+offset,q+offset,0.075,0.07,mat)
			if i % 4 == 0:
				var pole: Vector3 = p + side*sign_side
				host._textured_box(self,"BridgePost",pole+Vector3.UP*0.17,Vector3(0.09,0.35,0.09),"tile_bridge_plank.png",false,0)
	add_mesh(data.id,deck.commit(),mat,true)

func bridge_point(a: Vector3,b: Vector3,t: float,data: Dictionary) -> Vector3:
	var p := a.lerp(b,t)
	p.y += sin(PI*t)*float(data.rise)
	return p

func mesh_beam(node_name: String,a: Vector3,b: Vector3,width: float,height: float,material: Material) -> void:
	var beam := MeshInstance3D.new()
	beam.name = node_name
	var box := BoxMesh.new()
	box.size = Vector3(width,height,a.distance_to(b))
	beam.mesh = box
	beam.material_override = material
	beam.position = (a+b)*0.5
	add_child(beam,true)
	# look_at(b) without the tree (T-5 prebuild): same global look-at, written through the parent chain.
	var parent_xform: Transform3D = host.chain_xform(self)
	var origin: Vector3 = parent_xform * beam.position
	beam.transform = parent_xform.affine_inverse() * Transform3D(Basis.looking_at(b - origin), origin)

func texture(path: String) -> Texture2D:
	if textures.has(path):
		return textures[path]
	var source := ASSET_DIR + path
	var tex := load(source) as Texture2D if ResourceLoader.exists(source) else null
	if tex == null:
		var img := Image.load_from_file(source)
		if img == null or img.is_empty():
			return null
		img.fix_alpha_edges()
		img.generate_mipmaps()
		tex = ImageTexture.create_from_image(img)
	var image := tex.get_image()
	# get_image() is a CPU copy. Imported VRAM sheets cannot be blitted while compressed.
	# Read the alpha bounds on the copy without replacing the rendered texture.
	if image != null and (not image.is_compressed() or image.decompress() == OK):
		var bounds := image.get_used_rect()
		if bounds.has_area():
			tex.set_meta("foot_padding_px", image.get_height()-bounds.end.y)
	textures[path] = tex
	return tex

func card(parent: Node3D,node_name: String,path: String,position: Vector3,height: float) -> Sprite3D:
	var tex := texture(path)
	var sprite: Sprite3D = host._make_sprite_128(parent,node_name,tex,position,false)
	sprite.set_meta("village_art_role", node_name)
	if tex != null:
		var pad := float(tex.get_meta("foot_padding_px",0))
		var scale_factor := height / ((tex.get_height()-pad)/128.0)
		sprite.scale = Vector3.ONE*scale_factor
	return sprite

func place_landmarks() -> void:
	_place_buildings(layout.buildings)


func _place_buildings(rows: Array) -> void:
	for row: Dictionary in rows:
		var where := vec(row.position)
		var group := Node3D.new()
		group.name = row.id
		group.position = where
		add_child(group)
		if host.has_method("build_native_landmark") and host.build_native_landmark(group, row):
			continue
		var height: float = row.height
		if row.id == "FishingHut":
			place_fishing_hut(group, row)
			continue
		var asset: String = row.asset
		var width := 1.45
		if row.id == "SWCornerHouse":
			var corner := CORNER_HOUSE.new()
			group.add_child(corner)
			corner.build_corner(self)
			width = 1.72
			host._solid(group, "Footprint", Vector3(0, 0.44, -0.43), Vector3(1.65, 0.88, 0.84))
			landmark_facets.append(corner)
		elif asset in ["barn","smith"]:
			var model := FACETS.new()
			group.add_child(model)
			model.rotation_degrees.y = -34.0 if asset=="barn" else -40.0
			width = 3.30 if asset=="barn" else 2.75
			# PaintedFacets depth (20261207f): barn 2.10 / smith 2.55 + InnerBack; not HD shells.
			var depth := 2.10 if asset=="barn" else 2.55
			model.build(asset,width,height,depth,self)
			if asset == "barn":
				# Cover full painted depth to front (z≈±1.05). Old box ended ~z=0.195 → walk-through.
				# Front edge at threshold; not past well (~0.58m outside front).
				host._solid(model, "Footprint", Vector3(0, 0.48, 0.0), Vector3(width * 0.82, 0.96, depth))
			else:
				var foot_z := 1.55
				host._solid(model, "Footprint", Vector3(0, 0.48, -0.43), Vector3(width * 0.82, 0.96, foot_z))
			landmark_facets.append(model)
		else:
			var sprite := card(group,"Card",asset,Vector3.ZERO,height)
			if sprite.texture != null:
				width = height * sprite.texture.get_width()/sprite.texture.get_height()
			if row.id not in ["Runegate","Well"]:
				host._solid(group,"Footprint",Vector3(0,0.44,-0.20),Vector3(width*0.65,0.88,0.46))
		if row.id == "SWCornerHouse":
			host._add_contact_shadow(group, width * 1.08, 1.12)
			var shadow := group.get_node_or_null("ContactShadow") as Sprite3D
			if shadow != null:
				shadow.position.z = -0.36
		else:
			host._add_contact_shadow(group,width*0.92,0.56)

func place_fishing_hut(group: Node3D, row: Dictionary) -> void:
	var deck: Dictionary = row.landing
	var center := vec(deck.offset)
	var size := vec(deck.size)
	var yaw: float = deck.yaw
	var rotation_y := deg_to_rad(yaw)
	preload("res://scripts/village_v2_fishing_deck.gd").build(host, group, center, size, yaw)
	# The timber stall occupies the bank side, leaving the west end open to walk onto the deck.
	var hut := card(group, "Card", row.asset, Vector3.UP * (center.y + size.y * 0.5), row.height)
	var hut_width := 1.45
	if hut.texture != null:
		hut_width = float(row.height) * hut.texture.get_width() / hut.texture.get_height()
	var body: StaticBody3D = host._solid(group, "Footprint", Vector3(0, 0.44, -0.20).rotated(Vector3.UP, rotation_y),
		Vector3(hut_width * 0.65, 0.88, 0.46))
	body.rotation.y = rotation_y

func place_greenery() -> void:
	for i in layout.trees.size():
		var p := vec(layout.trees[i])
		var size: float = (2.35 + 0.27 * (i % 3)) if i < 14 else (1.25+0.2*(i%4))
		var name_shape: String = ["pine_tall","pine_medium","pine_short"][i%3]
		var group := Node3D.new()
		group.name = "PineFoot"
		group.position = p
		add_child(group,true)
		card(group,"Pine","full_restoration/"+name_shape+".png",Vector3.ZERO,size)
		host._add_contact_shadow(group,size*0.55,size*0.25)
	for i in range(38):
		var x := -24.0+i*1.28
		var z := -8.7+1.35*sin(i*3.05)
		var size := 1.12+0.48*(1.0+sin(i*1.43))
		var tree := card(self,"RearPine","full_restoration/pine_tall.png",Vector3(x,0,z),size)
		tree.modulate = Color(0.52,0.62,0.48)
	for i in range(3):
		var row := card(self,"ForestRidge","block1_sw/bg_far_pine.png",Vector3(-19+i*19,-1.55,-13.4),1.85)
		row.shaded = false
		row.modulate = Color(0.62,0.70,0.58)
		row.rotation_degrees.x = 0
		var mountain := card(self,"MountainRidge","block1_sw/bg_far_mountain.png",Vector3(-24+i*24,-3.75,-20.2),2.45)
		mountain.shaded = false
		mountain.modulate = Color(0.78,0.74,0.68)
		mountain.rotation_degrees.x = 0
	var bushes: Array = [Vector3(-10.9,0,-3.3),Vector3(-8.9,0,-3.08),Vector3(-5.6,0,-2.9),
		Vector3(-4.8,0,-2.48),Vector3(-3.9,0,-2.25),Vector3(-0.7,0,-2.8),Vector3(1.4,0,-2.8),
		Vector3(3.7,0,-2.70),Vector3(5.1,0,-1.78),Vector3(6.8,0,-1.48),Vector3(7.7,0,-0.52),
		Vector3(-4.33,0,1.24),Vector3(-4.13,0,0.91),Vector3(-1.62,0,1.58),Vector3(0.16,0,2.62),
		Vector3(3.55,0,3.8),Vector3(5.90,0,2.9),Vector3(6.8,0,3.2),Vector3(7.55,0,4.2)]
	for i in bushes.size():
		card(self,"BorderPlant","block1_sw/prop_bank_bush.png",bushes[i],0.45+0.05*(i%4))
		if i % 3 == 0:
			card(self,"RoadLamp","block1_sw/prop_lamp_post.png",bushes[i]+Vector3(0.4,0,-0.15),0.81)
	preload("res://scripts/village_v2_fishing_bank.gd").build(self)
