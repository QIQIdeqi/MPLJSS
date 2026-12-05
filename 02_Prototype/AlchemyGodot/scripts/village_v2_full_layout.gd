extends Node3D

const ASSET_DIR := "res://art/village_v2/"
const DATA := ASSET_DIR + "full_restoration/layout.json"
const FACETS := preload("res://scripts/village_v2_faceted_landmark.gd")
const CORNER_HOUSE := preload("res://scripts/village_v2_corner_house.gd")
const FARM_SAMPLE := preload("res://scenes/village_v2_farm_edge_sample.tscn")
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
		var road_mesh := surface(road_id, ribbon(raised(points(layout.paths[road_id]), ROAD_HEIGHT), 1.05), host._tiled_mat("tile_dirt_road.png", Vector3.ONE), false)
		if road_mesh != null:
			road_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	build_well_plaza(north_ground)
	for plot_index in layout.farm.size():
		var poly := raised(points(layout.farm[plot_index]), 0.026)
		var sample = FARM_SAMPLE.instantiate()
		sample.name = "FarmSample" if plot_index == 3 else "FarmPlot_%d" % plot_index
		sample.auto_build_on_ready = false
		add_child(sample)
		sample.build(host, poly, farm_plot_config(plot_index))
	preload("res://scripts/village_v2_farm_props.gd").build(self)
	for bridge in layout.bridges:
		walkway(bridge, true)
	var platform := points(layout.platform)
	var perimeter := PackedVector2Array()
	for p in platform:
		perimeter.append(Vector2(p.x,p.z))
	for stair in layout.stairs:
		var end := vec(stair.b)
		var start := vec(stair.a)
		var ahead := Vector2(end.x-start.x,end.z-start.z).normalized()
		var edge := ahead.orthogonal()*float(stair.width)*0.5
		var center := Vector2(end.x,end.z)
		perimeter.append(center-edge)
		perimeter.append(center+edge)
		walkway(stair,false)
	var platform_points := PackedVector3Array()
	var hull := Geometry2D.convex_hull(perimeter)
	hull.remove_at(hull.size()-1)
	for stair in layout.stairs:
		var end := vec(stair.b)
		var start := vec(stair.a)
		hull = clip_platform(hull,Vector2(end.x,end.z),Vector2(end.x-start.x,end.z-start.z).normalized())
	for point in hull:
		platform_points.append(Vector3(point.x,0.71,point.y))
	surface("AlchemyTerrace", platform_points, host._tiled_mat("tile_dirt_road.png",Vector3.ONE), true)
	for i in platform_points.size():
		var a := platform_points[i]
		var b := platform_points[(i+1)%platform_points.size()]
		mesh_beam("TerraceFoundation", a-Vector3.UP*0.33,b-Vector3.UP*0.33,0.24,0.64, host._tiled_mat("tile_stone_bank.png",Vector3.ONE))
	place_landmarks()
	place_greenery()

func farm_plot_config(plot_index: int) -> Dictionary:
	match plot_index:
		0:
			# West bridge roadside plot: shallow depth (~0.83u), 2x4 low-to-mid seedlings, U-fence clear of loop.
			return {
				"furrow_count": 2,
				"crop_layout": [
					{"id": "cabbage", "along": 0.27, "depth": 0.16, "flip": true},
					{"id": "sprout", "along": 0.73, "depth": 0.16, "flip": false},
					{"id": "carrot_top", "along": 0.27, "depth": 0.39, "flip": true},
					{"id": "sprout", "along": 0.73, "depth": 0.39, "flip": true},
					{"id": "herb", "along": 0.27, "depth": 0.62, "flip": false},
					{"id": "lettuce", "along": 0.73, "depth": 0.62, "flip": true},
					{"id": "cabbage", "along": 0.27, "depth": 0.85, "flip": false},
					{"id": "staked_tomato", "along": 0.73, "depth": 0.85, "flip": false},
				],
				"fence_north": true,
				"fence_west": true,
				"fence_east": true,
				"fence_return_depth": 0.52,
				"fence_depth_inset": 0.92,
				"mirror_details": true,
			}
		1:
			# Open roadside headland between the outer fenced plots.
			return {
				"crop_layout": [
					{"id": "sprout", "along": 0.19, "depth": 0.16, "flip": true},
					{"id": "carrot_top", "along": 0.50, "depth": 0.16, "flip": false},
					{"id": "cabbage", "along": 0.81, "depth": 0.16, "flip": true},
					{"id": "lettuce", "along": 0.19, "depth": 0.50, "flip": false},
					{"id": "cabbage", "along": 0.50, "depth": 0.50, "flip": true},
					{"id": "herb", "along": 0.81, "depth": 0.50, "flip": false},
					{"id": "herb", "along": 0.19, "depth": 0.84, "flip": true},
					{"id": "lettuce", "along": 0.50, "depth": 0.84, "flip": true},
					{"id": "staked_tomato", "along": 0.81, "depth": 0.84, "flip": false},
				],
				"fence_north": false,
				"fence_west": false,
				"fence_east": false,
				"mirror_details": false,
			}
		2:
			# Open roadside headland between the outer fenced plots.
			return {
				"crop_layout": [
					{"id": "cabbage", "along": 0.19, "depth": 0.16, "flip": false},
					{"id": "sprout", "along": 0.50, "depth": 0.16, "flip": true},
					{"id": "carrot_top", "along": 0.81, "depth": 0.16, "flip": false},
					{"id": "herb", "along": 0.19, "depth": 0.50, "flip": true},
					{"id": "lettuce", "along": 0.50, "depth": 0.50, "flip": false},
					{"id": "carrot_top", "along": 0.81, "depth": 0.50, "flip": true},
					{"id": "staked_tomato", "along": 0.19, "depth": 0.84, "flip": true},
					{"id": "staked_tomato", "along": 0.50, "depth": 0.84, "flip": false},
					{"id": "lettuce", "along": 0.81, "depth": 0.84, "flip": false},
				],
				"fence_north": false,
				"fence_west": false,
				"fence_east": false,
				"mirror_details": true,
			}
		_:
			return {}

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
		build_plaza_surface(piece, dirt)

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
	for i in 32:
		var a := Vector2.from_angle(TAU * i / 32)
		var b := Vector2.from_angle(TAU * (i + 1) / 32)
		var outer := Vector2(0.88, 0.76)
		var inner := Vector2(0.20, 0.16)
		emit_triangle(ring, at_height(well + a * outer, 0.022), at_height(well + b * outer, 0.022), at_height(well + a * inner, 0.022))
		emit_triangle(ring, at_height(well + a * inner, 0.022), at_height(well + b * outer, 0.022), at_height(well + b * inner, 0.022))
	add_mesh("WellStonePaving", ring.commit(), paving, false).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func build_plaza_surface(outline: PackedVector2Array, dirt: StandardMaterial3D) -> void:
	if Geometry2D.is_polygon_clockwise(outline):
		outline.reverse()
	var core := PackedVector3Array()
	for i in outline.size():
		var p := outline[i]
		var before := p - outline[posmod(i - 1, outline.size())]
		var after := outline[(i + 1) % outline.size()] - p
		var inward_a := before.normalized().orthogonal()
		var inward_b := after.normalized().orthogonal()
		var bisector := (inward_a + inward_b).normalized()
		var inset := (0.15 + 0.035 * sin(p.x * 12.0 + p.y * 18.0)) / maxf(0.55, bisector.dot(inward_a))
		inset = minf(inset, minf(before.length(), after.length()) * 0.42)
		core.append(at_height(p + bisector * inset, ROAD_HEIGHT))
	var road := surface("WellPlazaRoad", core, dirt, false)
	if road == null:
		return
	road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var fringe := SurfaceTool.new()
	fringe.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in outline.size():
		var j := (i + 1) % outline.size()
		var a := at_height(outline[i], ROAD_HEIGHT)
		var b := at_height(outline[j], ROAD_HEIGHT)
		for point in [core[i], a, b, core[i], b, core[j]]:
			fringe.set_color(Color.WHITE if point == core[i] or point == core[j] else Color(1, 1, 1, 0))
			fringe.set_normal(Vector3.UP)
			fringe.set_uv(Vector2(point.x, point.z))
			fringe.add_vertex(point)
	var material: StandardMaterial3D = dirt.duplicate()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	add_mesh("WellPlazaFringe", fringe.commit(), material, false).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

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
	return add_mesh(node_name,tool.commit(),material,solid)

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

func walkway(data: Dictionary, is_bridge: bool) -> void:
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
		var p := tread(a,b,float(i)/steps,data,is_bridge)
		var q := tread(a,b,float(i+1)/steps,data,is_bridge)
		var needed := (q-p).cross(side).y > 0.0
		if needed:
			emit_triangle(deck,p-side,p+side,q-side)
			emit_triangle(deck,q-side,p+side,q+side)
		else:
			emit_triangle(deck,p-side,q-side,p+side)
			emit_triangle(deck,q-side,q+side,p+side)
		mesh_beam("TreadJoint",p-side+Vector3.UP*0.009,p+side+Vector3.UP*0.009,0.021,0.012,dark)
		if is_bridge:
			for sign_side in [-1.0,1.0]:
				var offset: Vector3 = side * sign_side + Vector3.UP*0.34
				mesh_beam("Handrail",p+offset,q+offset,0.075,0.07,mat)
				if i % 4 == 0:
					var pole: Vector3 = p + side*sign_side
					host._textured_box(self,"BridgePost",pole+Vector3.UP*0.17,Vector3(0.09,0.35,0.09),"tile_bridge_plank.png",false,0)
	add_mesh(data.id,deck.commit(),mat,true)

func tread(a: Vector3,b: Vector3,t: float,data: Dictionary, is_bridge: bool) -> Vector3:
	var p := a.lerp(b,t)
	if is_bridge:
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
	beam.look_at(b)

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
	var cutoff := image.get_region(Rect2i(0,0,image.get_width(),image.get_height()))
	var bounds := cutoff.get_used_rect()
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
	for row: Dictionary in layout.buildings:
		var where := vec(row.position)
		var group := Node3D.new()
		group.name = row.id
		group.position = where
		add_child(group)
		if host.has_method("build_native_landmark") and host.build_native_landmark(group, row):
			continue
		var height: float = row.height
		if row.id == "FishingHut":
			host._textured_box(group,"Landing",Vector3(0,0.0,-0.43),Vector3(1.69,0.12,1.80),"tile_bridge_plank.png",true,0)
			for x in [-0.64,0.64]:
				for z in [-0.89,0.37]:
					host._textured_box(group,"Pier",Vector3(x,-0.22,z),Vector3(0.14,0.43,0.14),"tile_bridge_plank.png",false,0)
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
			model.build(asset,width,height,1.9 if asset=="barn" else 1.58,self)
			host._solid(model,"Footprint",Vector3(0,0.48,-0.43),Vector3(width*0.82,0.96,1.05))
			landmark_facets.append(model)
		else:
			var sprite := card(group,"Card",asset,Vector3.UP*0.067 if row.id=="FishingHut" else Vector3.ZERO,height)
			if sprite.texture != null:
				width = height * sprite.texture.get_width()/sprite.texture.get_height()
			if row.id not in ["Runegate","Well"]:
				host._solid(group,"Footprint",Vector3(0,0.44,-0.20),Vector3(width*0.65,0.88,0.46))
		if row.id != "FishingHut":
			if row.id == "SWCornerHouse":
				host._add_contact_shadow(group, width * 1.08, 1.12)
				var shadow := group.get_node_or_null("ContactShadow") as Sprite3D
				if shadow != null:
					shadow.position.z = -0.36
			else:
				host._add_contact_shadow(group,width*0.92,0.56)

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
	for i in range(30):
		var x := -23.0+i*1.60
		var z := -8.9+1.5*sin(i*3.05)
		var size := 0.95+0.42*(1.0+sin(i*1.43))
		var tree := card(self,"RearPine","full_restoration/pine_tall.png",Vector3(x,0,z),size)
		tree.modulate = Color(0.76,0.85,0.79)
	for i in range(3):
		var row := card(self,"ForestRidge","block1_sw/bg_far_pine.png",Vector3(-19+i*19,-1.65,-14.0),1.55)
		row.shaded = false
		row.rotation_degrees.x = 0
		var mountain := card(self,"MountainRidge","block1_sw/bg_far_mountain.png",Vector3(-24+i*24,-4.05,-21.0),2.15)
		mountain.shaded = false
		mountain.rotation_degrees.x = 0
	var bushes: Array = [Vector3(-10.9,0,-3.3),Vector3(-8.9,0,-3.08),Vector3(-5.6,0,-2.9),
		Vector3(-4.8,0,-2.48),Vector3(-3.9,0,-2.25),Vector3(-0.7,0,-2.8),Vector3(1.4,0,-2.8),
		Vector3(3.7,0,-2.70),Vector3(5.1,0,-1.78),Vector3(6.8,0,-1.48),Vector3(7.7,0,-0.52),
		Vector3(-4.0,0,1.4),Vector3(-3.0,0,1.58),Vector3(-2.0,0,2.0),Vector3(0.16,0,2.62),
		Vector3(3.55,0,3.8),Vector3(5.90,0,2.9),Vector3(6.8,0,3.2),Vector3(7.55,0,4.2)]
	for i in bushes.size():
		card(self,"BorderPlant","block1_sw/prop_bank_bush.png",bushes[i],0.45+0.05*(i%4))
		if i % 3 == 0:
			card(self,"RoadLamp","block1_sw/prop_lamp_post.png",bushes[i]+Vector3(0.4,0,-0.15),0.81)
