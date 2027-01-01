class_name VillageV2FarmEdgeSample
extends Node3D

## Mountable vegetable bed. The standalone sample shows three rows and twelve crops.
## The village uses one narrow bed per row and fences only the garden's outer edge.

const VOX := preload("res://scripts/hd2d/voxel.gd")
const ROOT_DIAMETER := {
	"sprout": .20, "cabbage": .29, "herb": .28,
	"carrot_top": .25, "lettuce": .33, "staked_tomato": .30,
}
const BLOCK1_DIR := "res://art/village_v2/block1_sw/"
const GEOMETRY := preload("res://scripts/village_v2_geometry.gd")
const BED_Y := 0.028
const BERM_TOP_Y := 0.044
const FENCE_HEIGHT := 0.40
const FENCE_DEPTH_INSET := 0.065
const FENCE_SIDE_INSET := 0.055
const FENCE_RETURN_DEPTH := 0.50

## Standalone material and planting sample near SouthBridge.
## Order: [SW (p0), NW roadside (p1), NE roadside (p2), SE (p3)].
const DEFAULT_PLOT := [
	Vector3(-4.5571, 0.0, 5.5540),
	Vector3(-3.5297, 0.0, 4.8137),
	Vector3(-2.4563, 0.0, 5.3417),
	Vector3(-3.5356, 0.0, 5.9683),
]

## Three long planting rows. Taller crops sit away from the roadside.
const CROP_LAYOUT := [

	{"id": "sprout", "along": 0.19, "depth": 0.16, "flip": false},
	{"id": "cabbage", "along": 0.50, "depth": 0.16, "flip": false},
	{"id": "sprout", "along": 0.81, "depth": 0.16, "flip": true},
	{"id": "lettuce", "along": 0.19, "depth": 0.39, "flip": false},

	{"id": "lettuce", "along": 0.50, "depth": 0.39, "flip": true},
	{"id": "herb", "along": 0.81, "depth": 0.39, "flip": false},
	{"id": "carrot_top", "along": 0.19, "depth": 0.62, "flip": false},
	{"id": "cabbage", "along": 0.50, "depth": 0.62, "flip": true},

	{"id": "herb", "along": 0.81, "depth": 0.62, "flip": true},
	{"id": "staked_tomato", "along": 0.19, "depth": 0.85, "flip": false},
	{"id": "carrot_top", "along": 0.50, "depth": 0.85, "flip": true},
	{"id": "staked_tomato", "along": 0.81, "depth": 0.85, "flip": true},
]

@export var auto_build_on_ready := true
@export var plot_corners: PackedVector3Array = PackedVector3Array()

var _built := false
var _tex_cache: Dictionary[String, Texture2D] = {}
var crop_roots: Array[Node3D] = []
var _fence_posts: Array[MeshInstance3D] = []
var _colliders: Array[StaticBody3D] = []


func _ready() -> void:
	if auto_build_on_ready and not _built:
		build(null, plot_corners)


func build(host: Node3D = null, custom_corners: PackedVector3Array = PackedVector3Array(), config: Dictionary = {}) -> void:
	if _built:
		for child in get_children():
			remove_child(child)
			child.queue_free()
		crop_roots.clear()
		_fence_posts.clear()
		_colliders.clear()
	_built = true

	var corners := _resolve_corners(custom_corners)

	_build_furrow_bed(corners, int(config.get("furrow_count", 3)))
	_build_earth_berm(corners, float(config.get("berm_width", 0.095)))
	_build_crops(corners, config)
	_build_fence_and_collision(corners, host, config)
	if config.get("edge_details", true):
		_build_pebbles_and_tufts(corners, config)


func get_crop_count() -> int:
	return crop_roots.size()


func get_fence_post_count() -> int:
	return _fence_posts.size()


func get_collider_count() -> int:
	return _colliders.size()


func _resolve_corners(custom_corners: PackedVector3Array) -> PackedVector3Array:
	if custom_corners.size() == 4:
		var out := PackedVector3Array()
		for p in custom_corners:
			out.append(Vector3(p.x, 0.0, p.z))
		return out
	var defaults := PackedVector3Array()
	for p in DEFAULT_PLOT:
		defaults.append(p)
	return defaults


func _sample_plot(corners: PackedVector3Array, along: float, depth: float, y: float = 0.0) -> Vector3:
	# corners: 0=SW, 1=NW(roadside), 2=NE(roadside), 3=SE
	var north := corners[1].lerp(corners[2], along)
	var south := corners[0].lerp(corners[3], along)
	var pos := north.lerp(south, depth)
	pos.y = y
	return pos


func _load_texture(res_path: String) -> Texture2D:
	# Only repeatable soil, stone and wood textures are read by the worker.
	if not _tex_cache.has(res_path):
		_tex_cache[res_path] = load(res_path) as Texture2D
	return _tex_cache[res_path]


func _make_pixel_mat(tex_path: String, tint: Color = Color.WHITE, world_triplanar: bool = true, uv_scale: Vector3 = Vector3.ONE) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _load_texture(tex_path)
	mat.albedo_color = tint
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	mat.uv1_triplanar = world_triplanar
	mat.uv1_world_triplanar = world_triplanar
	mat.uv1_scale = uv_scale
	mat.roughness = 0.94
	return mat


func _build_furrow_bed(corners: PackedVector3Array, furrow_count: int) -> void:
	# The texture stripes run along U, from the road to the far edge.
	var width := _sample_plot(corners, 0.04, 0.04).distance_to(_sample_plot(corners, 0.96, 0.04))
	var depth := _sample_plot(corners, 0.04, 0.04).distance_to(_sample_plot(corners, 0.04, 0.96))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Each crop row has a wide planted bed and lighter exposed soil between rows.
	var edges := [0.0, 0.12, 0.88, 1.0]
	for row in furrow_count:
		for band in range(3):
			var left := (row + float(edges[band])) / furrow_count
			var right := (row + float(edges[band + 1])) / furrow_count
			var x0 := lerpf(0.04, 0.96, left)
			var x1 := lerpf(0.04, 0.96, right)
			st.set_color(Color(0.62, 0.56, 0.50) if band == 1 else Color.WHITE)
			_emit_quad_up(st,
				_sample_plot(corners, x0, 0.04, BED_Y), _sample_plot(corners, x1, 0.04, BED_Y),
				_sample_plot(corners, x1, 0.96, BED_Y), _sample_plot(corners, x0, 0.96, BED_Y),
				Vector2(0.0, left * width), Vector2(0.0, right * width),
				Vector2(depth, right * width), Vector2(depth, left * width))
	var bed := MeshInstance3D.new()
	bed.name = "FarmFurrowBed"
	bed.mesh = st.commit()
	var mat := _make_pixel_mat(BLOCK1_DIR + "tile_soil_furrow.png", Color("#eee3d2"), false)
	mat.vertex_color_use_as_albedo = true
	bed.material_override = mat
	bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bed)


func _build_earth_berm(corners: PackedVector3Array, width: float) -> void:
	# Narrow raised earth ridge framing the furrow bed (grounded to y = -0.005, top at BERM_TOP_Y).
	var berm_group := Node3D.new()
	berm_group.name = "EarthBerm"
	add_child(berm_group)

	var mat := _make_pixel_mat(BLOCK1_DIR + "tile_dirt_road.png", Color("#bfa889"), true, Vector3.ONE * 1.15)
	var ring := [
		_sample_plot(corners, 0.02, 0.02, 0.0),
		_sample_plot(corners, 0.98, 0.02, 0.0),
		_sample_plot(corners, 0.98, 0.98, 0.0),
		_sample_plot(corners, 0.02, 0.98, 0.0),
	]
	var height := BERM_TOP_Y + 0.005
	var center_y := BERM_TOP_Y - height * 0.5
	for i in range(4):
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % 4]
		# The long sides own the corners. Butt the two short ridges
		# against them without laying a second top face over the soil.
		if i % 2 == 1:
			var trim := a.direction_to(b) * minf(width * .5, a.distance_to(b) * .45)
			a += trim
			b -= trim
		var seg := _make_oriented_box("BermEdge_%d" % i, a + Vector3.UP * center_y, b + Vector3.UP * center_y, width, height, mat)
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		berm_group.add_child(seg)


func _build_crops(corners: PackedVector3Array, config: Dictionary = {}) -> void:
	var crops_group := Node3D.new()
	crops_group.name = "Crops"
	add_child(crops_group)

	var crop_specs: Array = config.get("crop_layout", CROP_LAYOUT)
	var crop_scale: float = config.get("crop_scale", 0.72)

	for i in range(crop_specs.size()):
		var spec: Dictionary = crop_specs[i]
		var crop_id: String = spec["id"]
		if not ROOT_DIAMETER.has(crop_id):
			push_error("Unknown vegetable model " + crop_id)
			continue
		var root_pos := _sample_plot(corners, float(spec["along"]), float(spec["depth"]), BED_Y)
		var holder := Node3D.new()
		holder.name = "Crop_%02d_%s" % [i, crop_id]
		holder.position = root_pos
		# The sample rises away from the road. Keep compact leaves in front
		# and give the trellised row room to grow, below the fence top.
		# The live village and kitchen garden have their own surveyed scales.
		var growth := 1.0 if config.has("crop_layout") else lerpf(.90, 1.25, float(spec.depth))
		holder.scale = Vector3.ONE * crop_scale * growth
		crops_group.add_child(holder)

		var model := "village/" + crop_id
		holder.set_meta("crop_model", model)
		holder.rotation_degrees.y = 53.0 * sin(root_pos.x * 4.78)
		crop_roots.append(holder)
		# The live village batches all beds by model on the main thread. The
		# standalone farm sample draws the same meshes directly.
		if not config.get("batch", false):
			holder.add_child(VOX.create(model))
		var diameter: float = ROOT_DIAMETER[crop_id]
		GEOMETRY.contact_shadow(holder, diameter, maxf(.09, diameter * .45), .003)


func _build_fence_and_collision(corners: PackedVector3Array, _host: Node3D, config: Dictionary = {}) -> void:
	var fence_group := Node3D.new()
	fence_group.name = "Fence3D"
	add_child(fence_group)

	var col_group := Node3D.new()
	col_group.name = "Collision"
	add_child(col_group)

	var has_north := bool(config.get("fence_north", true))
	var has_west := bool(config.get("fence_west", true))
	var has_east := bool(config.get("fence_east", true))
	if not has_north and not has_west and not has_east:
		return

	var has_collision := bool(config.get("fence_collision", true))
	var depth_inset := float(config.get("fence_depth_inset", FENCE_DEPTH_INSET))
	var side_inset := float(config.get("fence_side_inset", FENCE_SIDE_INSET))
	var return_depth := float(config.get("fence_return_depth", FENCE_RETURN_DEPTH))

	var post_mat := _make_pixel_mat(BLOCK1_DIR + "tile_bridge_plank.png", Color("#b89d7d"), true, Vector3.ONE * 1.2)
	var rail_mat := _make_pixel_mat(BLOCK1_DIR + "tile_bridge_plank.png", Color("#d4bc9c"), true, Vector3.ONE * 1.1)
	var collar_mat := _make_pixel_mat(BLOCK1_DIR + "tile_dirt_road.png", Color("#9f896c"), true, Vector3.ONE * 1.4)

	# Fence line sits slightly inside the roadside edge (north) with optional west & east returns.
	var nw := _sample_plot(corners, side_inset, depth_inset, 0.0)
	var ne := _sample_plot(corners, 1.0 - side_inset, depth_inset, 0.0)
	var sw_ret := _sample_plot(corners, side_inset, return_depth, 0.0)
	var se_ret := _sample_plot(corners, 1.0 - side_inset, return_depth, 0.0)

	var all_posts: Array[Vector3] = []
	if has_west:
		all_posts.append(sw_ret)
	if has_north:
		var north_len := nw.distance_to(ne)
		if north_len >= 1.0:
			all_posts.append_array([nw, nw.lerp(ne, 0.34), nw.lerp(ne, 0.67), ne])
		else:
			all_posts.append_array([nw, nw.lerp(ne, 0.50), ne])
	else:
		if has_west:
			all_posts.append(nw)
		if has_east:
			all_posts.append(ne)
	if has_east:
		all_posts.append(se_ret)

	var north_dir := (ne - nw).normalized()
	var fence_yaw := atan2(north_dir.x, north_dir.z)

	# Build 3D posts grounded below y=0 with base soil collars and foot contact shadows.
	for i in range(all_posts.size()):
		var p: Vector3 = all_posts[i]
		var h_var := FENCE_HEIGHT + (0.012 if i % 2 == 0 else -0.008)
		var embed := 0.025
		var total_h := h_var + embed
		var post := MeshInstance3D.new()
		post.name = "FencePost_%d" % i
		var box := BoxMesh.new()
		box.size = Vector3(0.058, total_h, 0.058)
		post.mesh = box
		post.material_override = post_mat
		post.position = Vector3(p.x, total_h * 0.5 - embed, p.z)
		post.rotation.y = fence_yaw
		fence_group.add_child(post)
		_fence_posts.append(post)

		# Small grounded dirt collar around the post foot
		var collar := MeshInstance3D.new()
		collar.name = "PostCollar_%d" % i
		var cbox := BoxMesh.new()
		cbox.size = Vector3(0.095, 0.036, 0.095)
		collar.mesh = cbox
		collar.material_override = collar_mat
		collar.position = Vector3(p.x, 0.014, p.z)
		collar.rotation.y = fence_yaw
		collar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fence_group.add_child(collar)

		var foot := Node3D.new()
		foot.name = "PostShadow_%d" % i
		foot.position = Vector3(p.x, 0.0, p.z)
		fence_group.add_child(foot)
		GEOMETRY.contact_shadow(foot, 0.16, 0.10, 0.031)

	# Double horizontal rails along enabled spans.
	var spans := []
	if has_west:
		spans.append([sw_ret, nw])
	if has_north:
		spans.append([nw, ne])
	if has_east:
		spans.append([ne, se_ret])

	for s_idx in range(spans.size()):
		var a: Vector3 = spans[s_idx][0]
		var b: Vector3 = spans[s_idx][1]
		for r_idx in range(2):
			var ry := 0.145 if r_idx == 0 else 0.305
			var rail := _make_oriented_box(
				"FenceRail_%d_%d" % [s_idx, r_idx],
				a + Vector3.UP * ry,
				b + Vector3.UP * ry,
				0.028,
				0.048,
				rail_mat
			)
			fence_group.add_child(rail)

		if has_collision:
			# Oriented StaticBody3D matching each fence run
			var body := _make_oriented_collider(
				"FenceCollider_%d" % s_idx,
				a + Vector3.UP * (FENCE_HEIGHT * 0.55),
				b + Vector3.UP * (FENCE_HEIGHT * 0.55),
				0.075,
				FENCE_HEIGHT + 0.06
			)
			col_group.add_child(body)
			_colliders.append(body)


func _build_pebbles_and_tufts(corners: PackedVector3Array, config: Dictionary = {}) -> void:
	var detail_group := Node3D.new()
	detail_group.name = "EdgeDetails"
	add_child(detail_group)

	var mirror_details := bool(config.get("mirror_details", false))
	var stone_mat := _make_pixel_mat(BLOCK1_DIR + "tile_stone_bank.png", Color("#d3cbbd"), true, Vector3.ONE * 1.6)
	var pebbles := [
		{"along": 0.06, "depth": 0.09, "size": Vector3(0.075, 0.042, 0.060), "yaw": 18.0},
		{"along": 0.11, "depth": 0.05, "size": Vector3(0.052, 0.032, 0.046), "yaw": -25.0},
		{"along": 0.48, "depth": 0.04, "size": Vector3(0.064, 0.036, 0.052), "yaw": 35.0},
		{"along": 0.89, "depth": 0.06, "size": Vector3(0.078, 0.044, 0.058), "yaw": -14.0},
		{"along": 0.95, "depth": 0.46, "size": Vector3(0.068, 0.038, 0.055), "yaw": 42.0},
		{"along": 0.05, "depth": 0.54, "size": Vector3(0.062, 0.036, 0.050), "yaw": -31.0},
		{"along": 0.28, "depth": 0.96, "size": Vector3(0.070, 0.038, 0.054), "yaw": 12.0},
		{"along": 0.78, "depth": 0.95, "size": Vector3(0.060, 0.034, 0.048), "yaw": -22.0},
	]
	for i in range(pebbles.size()):
		var p: Dictionary = pebbles[i]
		var sz: Vector3 = p["size"]
		var along_v := 1.0 - float(p["along"]) if mirror_details else float(p["along"])
		var pos := _sample_plot(corners, along_v, float(p["depth"]), BERM_TOP_Y - 0.010 + sz.y * 0.35)
		var stone := MeshInstance3D.new()
		stone.name = "Pebble_%d" % i
		var mesh := BoxMesh.new()
		mesh.size = sz
		stone.mesh = mesh
		stone.material_override = stone_mat
		stone.position = pos
		stone.rotation_degrees = Vector3(4.0 if i % 2 == 0 else -3.0, float(p["yaw"]), 2.0)
		stone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		detail_group.add_child(stone)

	# Small grounded grass tufts tucked along corners & fence feet (never protruding onto road).
	var tufts := [
		{"along": 0.03, "depth": 0.14, "height": 0.20, "flip": false},
		{"along": 0.97, "depth": 0.16, "height": 0.19, "flip": true},
		{"along": 0.04, "depth": 0.90, "height": 0.22, "flip": true},
		{"along": 0.94, "depth": 0.88, "height": 0.21, "flip": false},
	]
	for i in range(tufts.size()):
		var t: Dictionary = tufts[i]
		var holder := Node3D.new()
		holder.name = "GrassTuft_%d" % i
		var along_t := 1.0 - float(t["along"]) if mirror_details else float(t["along"])
		holder.position = _sample_plot(corners, along_t, float(t["depth"]), BERM_TOP_Y - 0.008)
		detail_group.add_child(holder)

		var bush := VOX.create("common/bush", float(t.height))
		bush.rotation_degrees.y = -28.0 if bool(t.flip) != mirror_details else 28.0
		bush.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(bush)
		GEOMETRY.contact_shadow(holder, .20, .11, .004)


func _make_oriented_box(node_name: String, a: Vector3, b: Vector3, width: float, height: float, mat: Material) -> MeshInstance3D:
	var length := a.distance_to(b)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, height, length)
	var inst := MeshInstance3D.new()
	inst.name = node_name
	inst.mesh = mesh
	inst.material_override = mat
	var dir := (b - a).normalized()
	var basis := Basis.looking_at(dir, Vector3.UP)
	inst.transform = Transform3D(basis, (a + b) * 0.5)
	return inst


func _make_oriented_collider(body_name: String, a: Vector3, b: Vector3, width: float, height: float) -> StaticBody3D:
	var length := a.distance_to(b)
	var body := StaticBody3D.new()
	body.name = body_name
	var dir := (b - a).normalized()
	var basis := Basis.looking_at(dir, Vector3.UP)
	body.transform = Transform3D(basis, (a + b) * 0.5)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, height, length)
	col.shape = shape
	body.add_child(col)
	return body


func _emit_quad_up(st: SurfaceTool, v0: Vector3, v1: Vector3, v2: Vector3, v3: Vector3, uv0: Vector2, uv1: Vector2, uv2: Vector2, uv3: Vector2) -> void:
	var tris := [[v0, v1, v2, uv0, uv1, uv2], [v0, v2, v3, uv0, uv2, uv3]]
	for tri in tris:
		var a: Vector3 = tri[0]
		var b: Vector3 = tri[1]
		var c: Vector3 = tri[2]
		var ua: Vector2 = tri[3]
		var ub: Vector2 = tri[4]
		var uc: Vector2 = tri[5]
		if (c - a).cross(b - a).y < 0.0:
			var tv := b
			b = c
			c = tv
			var tu := ub
			ub = uc
			uc = tu
		for pair in [[a, ua], [b, ub], [c, uc]]:
			st.set_normal(Vector3.UP)
			st.set_uv(pair[1])
			st.add_vertex(pair[0])
