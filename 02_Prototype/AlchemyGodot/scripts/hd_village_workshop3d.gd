extends Node3D
class_name HdVillageWorkshop3D

const TERRAIN := preload("res://scripts/hd_village_terrain.gd")
const SNOW_SHADER := preload("res://scripts/hd_village_prop_snow.gdshader")
const HOUSE_3D := preload("res://scripts/hd_village_house3d.gd")

const ATLAS_PNG_PATH := "res://art/village_hd/workshop_3d_atlas.png"
const SNOW_MASK_PNG_PATH := "res://art/village_hd/workshop_3d_snow_mask.png"
const ATLAS_JSON_PATH := "res://art/village_hd/workshop_3d_atlas.json"

const DEFAULT_HEIGHT := 1.80
const DEFAULT_YAW_DEG := -32.0
const FADE_TARGET := 0.25
const SNOW_SLOPE_THRESHOLD := 0.45
const CONTACT_SHADOW_COLOR := Color(0.18, 0.14, 0.11, 0.25)

var roof_front_pivot: Node3D
var roof_back_pivot: Node3D
var roof_front_mesh: MeshInstance3D
var roof_back_mesh: MeshInstance3D
var back_wall_mesh: MeshInstance3D
var left_wall_mesh: MeshInstance3D

var base_mesh: MeshInstance3D
var chimney_mesh: MeshInstance3D
var interior_mesh: MeshInstance3D
var lanterns_root: Node3D
var lantern_cores: Array[MeshInstance3D] = []
var light_anchor: Marker3D
var shadow_proxy: MeshInstance3D

var workshop_material: ShaderMaterial
var atlas_texture: Texture2D
var snow_mask_texture: Texture2D
var manifest_data: Dictionary = {}

# Each entry: {"name": String, "node": Node3D, "mesh": MeshInstance3D, "aabb": AABB}
var part_boxes: Array[Dictionary] = []
var occluder_meshes: Array[MeshInstance3D] = []
var part_opacities: Dictionary = {}
var current_opacity := 1.0
var flat_foundation := false

func setup(
	anchor_pixel: Vector2 = Vector2(960, 275),
	target_height: float = DEFAULT_HEIGHT,
	yaw_deg: float = DEFAULT_YAW_DEG,
	tint: Color = Color.WHITE,
	on_flat_site: bool = false
) -> ShaderMaterial:
	flat_foundation = on_flat_site
	position = Vector3.ZERO if flat_foundation else TERRAIN.world_at(anchor_pixel)
	rotation_degrees = Vector3(0.0, yaw_deg, 0.0)

	var scale_h := target_height / DEFAULT_HEIGHT
	var hw := 0.52 * scale_h           # half width along X (full width 1.04u, leaves breathing gap from east crates)
	var z_front := 0.10 * scale_h      # southwest open gable anchored just north of road edge
	var z_back := -0.86 * scale_h      # northeast closed rear wall (depth 0.96u)
	var depth := z_front - z_back
	var base_y := 0.20 * scale_h
	var eaves_y := 0.86 * scale_h
	var ridge_y := 1.38 * scale_h
	var wall_t := 0.09 * scale_h
	var roof_t := 0.065 * scale_h
	var over_x := 0.15 * scale_h       # genuine mossy wood-shingle eaves overhang (no cloth awning)
	var over_z := 0.12 * scale_h

	atlas_texture = _load_texture(ATLAS_PNG_PATH, true)
	snow_mask_texture = _load_texture(SNOW_MASK_PNG_PATH, false)
	manifest_data = _load_manifest()
	var faces: Dictionary = manifest_data.get("faces", {})

	workshop_material = _create_workshop_material(atlas_texture, snow_mask_texture, tint)

	var st_shadow := SurfaceTool.new()
	st_shadow.begin(Mesh.PRIMITIVE_TRIANGLES)

	var uv_roof_front := _get_rect(faces, "roof_front")
	var uv_roof_back := _get_rect(faces, "roof_back")
	var uv_back_wall := _get_rect(faces, "back_wall")
	var uv_left_wall := _get_rect(faces, "left_wall")
	var uv_chimney := _get_rect(faces, "stone_chimney")
	var uv_timber_exp := _get_rect(faces, "timber_exposed")
	var uv_timber_under := _get_rect(faces, "timber_underside")
	var uv_bench_top := _get_rect(faces, "workbench_top")
	var uv_bench_front := _get_rect(faces, "workbench_front")
	var uv_sign := _get_rect(faces, "hanging_sign")
	var uv_shelf := _get_rect(faces, "shelf_bottles")
	var uv_stone := _get_rect(faces, "stone_base")

	# 1. Roof slopes (2 independent rotated occluder meshes with tight local thin boxes)
	var rise := ridge_y - eaves_y
	var run := hw
	var slope_angle := atan2(rise, run)
	var slope_len := sqrt((hw + over_x) * (hw + over_x) + (rise * (hw + over_x) / hw) * (rise * (hw + over_x) / hw))
	var roof_span_z := depth + over_z * 2.0
	var roof_mid_z := (z_front + z_back) * 0.5

	# Right / southeast front-facing slope (+X side)
	roof_front_pivot = Node3D.new()
	roof_front_pivot.name = "RoofFrontPivot"
	roof_front_pivot.position = Vector3(0.0, ridge_y, roof_mid_z)
	roof_front_pivot.rotation.z = -slope_angle
	add_child(roof_front_pivot)

	roof_front_mesh = _build_roof_slope_mesh(
		"RoofFrontMesh", slope_len, roof_t, roof_span_z, true,
		uv_roof_front, uv_timber_under, uv_timber_exp,
		st_shadow, roof_front_pivot.transform
	)
	roof_front_pivot.add_child(roof_front_mesh)

	# Left / northwest back-facing slope (-X side, Warehouse side)
	roof_back_pivot = Node3D.new()
	roof_back_pivot.name = "RoofBackPivot"
	roof_back_pivot.position = Vector3(0.0, ridge_y, roof_mid_z)
	roof_back_pivot.rotation.z = slope_angle
	add_child(roof_back_pivot)

	roof_back_mesh = _build_roof_slope_mesh(
		"RoofBackMesh", slope_len, roof_t, roof_span_z, false,
		uv_roof_back, uv_timber_under, uv_timber_exp,
		st_shadow, roof_back_pivot.transform
	)
	roof_back_pivot.add_child(roof_back_mesh)

	# 2. Back closed wall (northeast, z = z_back, y in [base_y, ridge_y] including rear gable)
	back_wall_mesh = _build_back_wall(
		hw, z_back, base_y, eaves_y, ridge_y, wall_t, uv_back_wall, uv_timber_under, st_shadow
	)
	add_child(back_wall_mesh)

	# 3. Left closed wall (northwest, Warehouse side, x = -hw, y in [base_y, eaves_y])
	left_wall_mesh = _build_left_wall(
		hw, z_front, z_back, base_y, eaves_y, wall_t, uv_left_wall, uv_timber_under, st_shadow
	)
	add_child(left_wall_mesh)

	# 4. Always-visible grounded cobblestone Base (not in occlusion part_boxes)
	base_mesh = _build_grounded_base(hw, z_front, z_back, base_y, wall_t, uv_stone, st_shadow)
	add_child(base_mesh)

	# 5. Always-visible slim rear-left stone Chimney (just peeks above ridge, snow-allowed cap)
	chimney_mesh = _build_chimney(hw, z_back, eaves_y, ridge_y, scale_h, uv_chimney, st_shadow)
	add_child(chimney_mesh)

	# 6. Always-visible Interior (front/right timber posts, gable truss, workbench, shelf, small sign)
	interior_mesh = _build_interior(
		hw, z_front, z_back, base_y, eaves_y, ridge_y, over_z, scale_h,
		uv_timber_under, uv_timber_exp, uv_bench_top, uv_bench_front, uv_shelf, uv_sign, st_shadow
	)
	add_child(interior_mesh)

	# 7. Dual UNSHADED hanging lanterns under front & right open eaves + single centered OmniLight anchor
	_build_lanterns(hw, z_front, z_back, eaves_y, scale_h)

	# 8. SHADOWS_ONLY proxy (excludes hanging sign & lantern cores)
	shadow_proxy = MeshInstance3D.new()
	shadow_proxy.name = "ShadowProxy"
	shadow_proxy.mesh = st_shadow.commit()
	var proxy_mat := StandardMaterial3D.new()
	proxy_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	proxy_mat.albedo_texture = atlas_texture
	proxy_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	proxy_mat.alpha_scissor_threshold = 0.46
	shadow_proxy.material_override = proxy_mat
	shadow_proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(shadow_proxy)

	# 9. Four independent tight thin occlusion boxes (ONLY roof slopes + back/left solid walls)
	var roof_front_aabb := AABB(
		Vector3(0.0, -roof_t - 0.02, -roof_span_z * 0.5),
		Vector3(slope_len, roof_t + 0.05, roof_span_z)
	)
	var roof_back_aabb := AABB(
		Vector3(-slope_len, -roof_t - 0.02, -roof_span_z * 0.5),
		Vector3(slope_len, roof_t + 0.05, roof_span_z)
	)
	var back_wall_aabb := AABB(
		Vector3(-hw - 0.02, base_y, z_back - wall_t * 0.6),
		Vector3((hw + 0.02) * 2.0, ridge_y - base_y, wall_t * 1.4)
	)
	var left_wall_aabb := AABB(
		Vector3(-hw - wall_t * 0.6, base_y, z_back - 0.02),
		Vector3(wall_t * 1.4, eaves_y - base_y, depth + 0.04)
	)

	occluder_meshes = [roof_front_mesh, roof_back_mesh, back_wall_mesh, left_wall_mesh]
	part_boxes = [
		{"name": "RoofFrontMesh", "node": roof_front_mesh, "mesh": roof_front_mesh, "aabb": roof_front_aabb},
		{"name": "RoofBackMesh", "node": roof_back_mesh, "mesh": roof_back_mesh, "aabb": roof_back_aabb},
		{"name": "BackWallMesh", "node": back_wall_mesh, "mesh": back_wall_mesh, "aabb": back_wall_aabb},
		{"name": "LeftWallMesh", "node": left_wall_mesh, "mesh": left_wall_mesh, "aabb": left_wall_aabb},
	]
	part_opacities.clear()
	for m: MeshInstance3D in occluder_meshes:
		part_opacities[m] = 1.0
		m.set_instance_shader_parameter("card_opacity", 1.0)
		m.set_instance_shader_parameter("alpha_hash_scale", 1.0)
	for fixed_m: MeshInstance3D in [base_mesh, chimney_mesh, interior_mesh]:
		fixed_m.set_instance_shader_parameter("card_opacity", 1.0)
		fixed_m.set_instance_shader_parameter("alpha_hash_scale", 1.0)
	current_opacity = 1.0
	return workshop_material

func get_light_world_position() -> Vector3:
	if light_anchor != null:
		return light_anchor.global_position
	return global_position + Vector3(0.0, 0.78, 0.0)

func update_occlusion(eye_world: Vector3, feet_world: Vector3, body_height: float, delta: float) -> bool:
	var hit_by_mesh := _evaluate_hits(eye_world, feet_world, body_height)
	var any_hit := false
	var min_opacity := 1.0
	for m: MeshInstance3D in occluder_meshes:
		var occluding := bool(hit_by_mesh.get(m, false))
		any_hit = any_hit or occluding
		var target := FADE_TARGET if occluding else 1.0
		var prev := float(part_opacities.get(m, 1.0))
		var next := target if delta <= 0.0 else move_toward(prev, target, delta * (8.0 if occluding else 4.5))
		if not is_equal_approx(next, prev) or delta <= 0.0:
			part_opacities[m] = next
			m.set_instance_shader_parameter("card_opacity", next)
			m.set_instance_shader_parameter("alpha_hash_scale", 1.0)
		min_opacity = minf(min_opacity, float(part_opacities[m]))
	current_opacity = min_opacity
	return any_hit

func is_occluding_target(eye_world: Vector3, feet_world: Vector3, body_height: float) -> bool:
	var hits := _evaluate_hits(eye_world, feet_world, body_height)
	for m: MeshInstance3D in hits:
		if bool(hits[m]):
			return true
	return false

func get_occluding_part_names(eye_world: Vector3, feet_world: Vector3, body_height: float) -> Array[String]:
	var hits := _evaluate_hits(eye_world, feet_world, body_height)
	var names: Array[String] = []
	for m: MeshInstance3D in occluder_meshes:
		if bool(hits.get(m, false)):
			names.append(m.name)
	return names

func get_part_opacity(part_name: String) -> float:
	for m: MeshInstance3D in occluder_meshes:
		if m.name == part_name:
			return float(part_opacities.get(m, 1.0))
	return 1.0

func _evaluate_hits(eye_world: Vector3, feet_world: Vector3, body_height: float) -> Dictionary:
	var samples := [
		feet_world + Vector3(0.0, body_height * 0.84, 0.0),
		feet_world + Vector3(0.0, body_height * 0.54, 0.0),
	]
	var hit_by_mesh: Dictionary = {}
	for m: MeshInstance3D in occluder_meshes:
		hit_by_mesh[m] = false
	for entry: Dictionary in part_boxes:
		var mesh: MeshInstance3D = entry["mesh"]
		if bool(hit_by_mesh.get(mesh, false)):
			continue
		var node: Node3D = entry["node"]
		var box: AABB = entry["aabb"]
		var inv := node.global_transform.affine_inverse()
		var local_eye := inv * eye_world
		for sample: Vector3 in samples:
			var local_sample := inv * sample
			if HOUSE_3D.segment_hits_aabb(local_eye, local_sample, box):
				hit_by_mesh[mesh] = true
				break
	return hit_by_mesh

func _build_roof_slope_mesh(
	node_name: String,
	slope_len: float,
	thickness: float,
	span_z: float,
	positive_x: bool,
	uv_top: Rect2,
	uv_under: Rect2,
	uv_edge: Rect2,
	st_shadow: SurfaceTool,
	pivot_xform: Transform3D
) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var x0 := 0.0 if positive_x else -slope_len
	var x1 := slope_len if positive_x else 0.0
	var z0 := -span_z * 0.5
	var z1 := span_z * 0.5
	var y_top := 0.0
	var y_bot := -thickness

	# Top shingled surface: Godot CW winding when viewed from +Y so FRONT_FACING == true (critical for wn.y snow!)
	# U runs along ridge Z, V runs from ridge (top of atlas) down to eave (bottom of atlas)
	var top_uv := PackedVector2Array([
		Vector2(uv_top.position.x, uv_top.position.y),
		Vector2(uv_top.position.x, uv_top.position.y + uv_top.size.y),
		Vector2(uv_top.position.x + uv_top.size.x, uv_top.position.y + uv_top.size.y),
		Vector2(uv_top.position.x + uv_top.size.x, uv_top.position.y),
	])
	if positive_x:
		# Ridge at x0=0 (V=top), eave at x1=slope_len (V=bot); CW from +Y: (x0,z0)->(x1,z0)->(x1,z1)->(x0,z1)
		var top_v := [Vector3(x0, y_top, z0), Vector3(x1, y_top, z0), Vector3(x1, y_top, z1), Vector3(x0, y_top, z1)]
		_add_quad_with_shadow(st, st_shadow, pivot_xform, top_v, top_uv, Vector3.UP)
	else:
		# Ridge at x1=0 (V=top), eave at x0=-slope_len (V=bot); CW from +Y: (x1,z1)->(x0,z1)->(x0,z0)->(x1,z0)
		var top_v := [Vector3(x1, y_top, z1), Vector3(x0, y_top, z1), Vector3(x0, y_top, z0), Vector3(x1, y_top, z0)]
		_add_quad_with_shadow(st, st_shadow, pivot_xform, top_v, top_uv, Vector3.UP)

	# Underside planks (CW when viewed from -Y so FRONT_FACING == true with normal DOWN; snow_mask = 0)
	var under_uv := _rect_to_quad_uv(uv_under)
	var bot_v := [Vector3(x0, y_bot, z0), Vector3(x0, y_bot, z1), Vector3(x1, y_bot, z1), Vector3(x1, y_bot, z0)]
	_add_quad_with_shadow(st, st_shadow, pivot_xform, bot_v, under_uv, Vector3.DOWN)

	# Eave outer lip, front verge, back verge (timber fascia)
	var edge_uv := _rect_to_quad_uv(uv_edge)
	var eave_x := x1 if positive_x else x0
	var eave_n := Vector3(1, 0, 0) if positive_x else Vector3(-1, 0, 0)
	var eave_v := (
		[Vector3(eave_x, y_top, z1), Vector3(eave_x, y_top, z0), Vector3(eave_x, y_bot, z0), Vector3(eave_x, y_bot, z1)]
		if positive_x else
		[Vector3(eave_x, y_top, z0), Vector3(eave_x, y_top, z1), Vector3(eave_x, y_bot, z1), Vector3(eave_x, y_bot, z0)]
	)
	_add_quad_with_shadow(st, st_shadow, pivot_xform, eave_v, edge_uv, eave_n)

	# Front (+Z) and Back (-Z) roof thickness edges
	var front_v := [Vector3(x0, y_top, z1), Vector3(x1, y_top, z1), Vector3(x1, y_bot, z1), Vector3(x0, y_bot, z1)]
	var back_v := [Vector3(x1, y_top, z0), Vector3(x0, y_top, z0), Vector3(x0, y_bot, z0), Vector3(x1, y_bot, z0)]
	_add_quad_with_shadow(st, st_shadow, pivot_xform, front_v, edge_uv, Vector3(0, 0, 1))
	_add_quad_with_shadow(st, st_shadow, pivot_xform, back_v, edge_uv, Vector3(0, 0, -1))

	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = workshop_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _build_back_wall(
	hw: float,
	z_back: float,
	base_y: float,
	eaves_y: float,
	ridge_y: float,
	wall_t: float,
	uv_wall: Rect2,
	uv_inner: Rect2,
	st_shadow: SurfaceTool
) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Upper 78% of wall texture (lower 22% is cobblestone used on Base)
	var upper_wall := Rect2(uv_wall.position.x, uv_wall.position.y, uv_wall.size.x, uv_wall.size.y * 0.78)
	var z_out := z_back - wall_t * 0.5
	var z_in := z_back + wall_t * 0.5

	# Outer & inner wall rectangles
	var out_v := [Vector3(hw, eaves_y, z_out), Vector3(-hw, eaves_y, z_out), Vector3(-hw, base_y, z_out), Vector3(hw, base_y, z_out)]
	var in_v := [Vector3(-hw, eaves_y, z_in), Vector3(hw, eaves_y, z_in), Vector3(hw, base_y, z_in), Vector3(-hw, base_y, z_in)]
	_add_quad_local(st, st_shadow, out_v, _rect_to_quad_uv(upper_wall), Vector3(0, 0, -1))
	_add_quad_local(st, st_shadow, in_v, _rect_to_quad_uv(upper_wall), Vector3(0, 0, 1))

	# Rear gable triangle (outer & inner)
	var gable_uv := PackedVector2Array([
		Vector2(upper_wall.position.x, upper_wall.position.y + upper_wall.size.y * 0.5),
		Vector2(upper_wall.position.x + upper_wall.size.x * 0.5, upper_wall.position.y),
		Vector2(upper_wall.position.x + upper_wall.size.x, upper_wall.position.y + upper_wall.size.y * 0.5),
	])
	_add_tri_local(st, st_shadow, [Vector3(hw, eaves_y, z_out), Vector3(0.0, ridge_y, z_out), Vector3(-hw, eaves_y, z_out)], gable_uv, Vector3(0, 0, -1))
	_add_tri_local(st, st_shadow, [Vector3(-hw, eaves_y, z_in), Vector3(0.0, ridge_y, z_in), Vector3(hw, eaves_y, z_in)], gable_uv, Vector3(0, 0, 1))

	# Exposed right thickness cap (+X end of back wall)
	var cap_v := [Vector3(hw, eaves_y, z_in), Vector3(hw, eaves_y, z_out), Vector3(hw, base_y, z_out), Vector3(hw, base_y, z_in)]
	_add_quad_local(st, st_shadow, cap_v, _rect_to_quad_uv(uv_inner), Vector3(1, 0, 0))

	var mi := MeshInstance3D.new()
	mi.name = "BackWallMesh"
	mi.mesh = st.commit()
	mi.material_override = workshop_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _build_left_wall(
	hw: float,
	z_front: float,
	z_back: float,
	base_y: float,
	eaves_y: float,
	wall_t: float,
	uv_wall: Rect2,
	uv_inner: Rect2,
	st_shadow: SurfaceTool
) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var upper_wall := Rect2(uv_wall.position.x, uv_wall.position.y, uv_wall.size.x, uv_wall.size.y * 0.78)
	var x_out := -hw - wall_t * 0.5
	var x_in := -hw + wall_t * 0.5

	var out_v := [Vector3(x_out, eaves_y, z_back), Vector3(x_out, eaves_y, z_front), Vector3(x_out, base_y, z_front), Vector3(x_out, base_y, z_back)]
	var in_v := [Vector3(x_in, eaves_y, z_front), Vector3(x_in, eaves_y, z_back), Vector3(x_in, base_y, z_back), Vector3(x_in, base_y, z_front)]
	_add_quad_local(st, st_shadow, out_v, _rect_to_quad_uv(upper_wall), Vector3(-1, 0, 0))
	_add_quad_local(st, st_shadow, in_v, _rect_to_quad_uv(upper_wall), Vector3(1, 0, 0))

	# Front edge thickness cap (+Z end of left wall)
	var cap_v := [Vector3(x_out, eaves_y, z_front), Vector3(x_in, eaves_y, z_front), Vector3(x_in, base_y, z_front), Vector3(x_out, base_y, z_front)]
	_add_quad_local(st, st_shadow, cap_v, _rect_to_quad_uv(uv_inner), Vector3(0, 0, 1))

	var mi := MeshInstance3D.new()
	mi.name = "LeftWallMesh"
	mi.mesh = st.commit()
	mi.material_override = workshop_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _build_grounded_base(
	hw: float,
	z_front: float,
	z_back: float,
	base_y: float,
	wall_t: float,
	uv_stone: Rect2,
	st_shadow: SurfaceTool
) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Grounded stone wall footing beneath Back wall & Left wall (sampling rotated rendered_ground_y)
	var sides := [
		{"a": Vector3(hw + wall_t * 0.5, base_y, z_back - wall_t * 0.5), "b": Vector3(-hw - wall_t * 0.5, base_y, z_back - wall_t * 0.5), "n": Vector3(0, 0, -1)},
		{"a": Vector3(-hw + wall_t * 0.5, base_y, z_back + wall_t * 0.5), "b": Vector3(hw + wall_t * 0.5, base_y, z_back + wall_t * 0.5), "n": Vector3(0, 0, 1)},
		{"a": Vector3(-hw - wall_t * 0.5, base_y, z_back - wall_t * 0.5), "b": Vector3(-hw - wall_t * 0.5, base_y, z_front + wall_t * 0.5), "n": Vector3(-1, 0, 0)},
		{"a": Vector3(-hw + wall_t * 0.5, base_y, z_front + wall_t * 0.5), "b": Vector3(-hw + wall_t * 0.5, base_y, z_back + wall_t * 0.5), "n": Vector3(1, 0, 0)},
	]
	for side: Dictionary in sides:
		var a: Vector3 = side["a"]
		var b: Vector3 = side["b"]
		var n: Vector3 = side["n"]
		var segs := maxi(6, ceili(a.distance_to(b) / 0.10))
		for i in segs:
			var t0 := float(i) / segs
			var t1 := float(i + 1) / segs
			var p0 := a.lerp(b, t0)
			var p1 := a.lerp(b, t1)
			var g0 := _local_ground_y(p0) - 0.03
			var g1 := _local_ground_y(p1) - 0.03
			var u0 := lerpf(uv_stone.position.x, uv_stone.position.x + uv_stone.size.x, t0)
			var u1 := lerpf(uv_stone.position.x, uv_stone.position.x + uv_stone.size.x, t1)
			var vt := uv_stone.position.y
			var vb := uv_stone.position.y + uv_stone.size.y
			var quad_v := [p0, p1, Vector3(p1.x, g1, p1.z), Vector3(p0.x, g0, p0.z)]
			var quad_uv := PackedVector2Array([Vector2(u0, vt), Vector2(u1, vt), Vector2(u1, vb), Vector2(u0, vb)])
			_add_quad_local(st, st_shadow, quad_v, quad_uv, n)

	# Grounded stone plinths under the 3 open-side timber corner posts (front-left, front-right, back-right)
	for post_xz: Vector2 in [
		Vector2(-hw, z_front),
		Vector2(hw, z_front),
		Vector2(hw, z_back),
	]:
		var gy := _local_ground_y(Vector3(post_xz.x, 0.0, post_xz.y)) - 0.03
		var ph := maxf(0.16, base_y + 0.03 - gy)
		_add_box_local(
			st, st_shadow,
			Vector3(post_xz.x, gy + ph * 0.5, post_xz.y),
			Vector3(0.16, ph, 0.16),
			uv_stone, uv_stone
		)

	# Subtle stone floor threshold slab inside shed grounded to local slope
	var floor_c := Vector3(0.0, _local_ground_y(Vector3(0.0, 0.0, (z_front + z_back) * 0.5)) - 0.01, (z_front + z_back) * 0.5)
	_add_box_local(st, null, floor_c, Vector3(hw * 1.92, 0.05, (z_front - z_back) * 0.92), uv_stone, uv_stone)

	var mi := MeshInstance3D.new()
	mi.name = "BaseMesh"
	mi.mesh = st.commit()
	mi.material_override = workshop_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _build_chimney(
	hw: float,
	z_back: float,
	eaves_y: float,
	ridge_y: float,
	scale_h: float,
	uv_chimney: Rect2,
	st_shadow: SurfaceTool
) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Slim stone chimney tucked along rear-left slope, peeking modestly above ridge (doesn't compete with Warehouse)
	var cx := -hw * 0.56
	var cz := z_back + 0.14 * scale_h
	var shaft_w := 0.17 * scale_h
	var base_y := eaves_y * 0.72
	var top_y := ridge_y + 0.08 * scale_h
	var shaft_h := top_y - base_y
	_add_box_local(st, st_shadow, Vector3(cx, base_y + shaft_h * 0.5, cz), Vector3(shaft_w, shaft_h, shaft_w), uv_chimney, uv_chimney)
	# Crown stone cap (top face receives snow via white snow_mask)
	_add_box_local(st, st_shadow, Vector3(cx, top_y + 0.022 * scale_h, cz), Vector3(shaft_w + 0.05 * scale_h, 0.044 * scale_h, shaft_w + 0.05 * scale_h), uv_chimney, uv_chimney)

	var mi := MeshInstance3D.new()
	mi.name = "ChimneyMesh"
	mi.mesh = st.commit()
	mi.material_override = workshop_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _build_interior(
	hw: float,
	z_front: float,
	z_back: float,
	base_y: float,
	eaves_y: float,
	ridge_y: float,
	over_z: float,
	scale_h: float,
	uv_timber_under: Rect2,
	uv_timber_exp: Rect2,
	uv_bench_top: Rect2,
	uv_bench_front: Rect2,
	uv_shelf: Rect2,
	uv_sign: Rect2,
	st_shadow: SurfaceTool
) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var post_w := 0.105 * scale_h
	var beam_w := 0.088 * scale_h

	# 1. Corner & mid timber posts (all grounded to base plinths; snow-exempt underside wood)
	for post_xz: Vector2 in [
		Vector2(-hw, z_front),
		Vector2(hw, z_front),
		Vector2(hw, z_back),
		Vector2(-hw, z_back),
	]:
		var py0 := base_y
		var ph := eaves_y - py0
		_add_box_local(st, st_shadow, Vector3(post_xz.x, py0 + ph * 0.5, post_xz.y), Vector3(post_w, ph, post_w), uv_timber_under, uv_timber_under)

	# 2. Front open eave beam, right open eave beam, and exposed ridge beam
	_add_box_local(st, st_shadow, Vector3(0.0, eaves_y - beam_w * 0.45, z_front), Vector3(hw * 2.0 + post_w, beam_w, beam_w), uv_timber_under, uv_timber_under)
	_add_box_local(st, st_shadow, Vector3(hw, eaves_y - beam_w * 0.45, (z_front + z_back) * 0.5), Vector3(beam_w, beam_w, (z_front - z_back) + post_w), uv_timber_under, uv_timber_under)
	# Ridge beam projecting cleanly out front & rear gable peaks
	_add_box_local(
		st, st_shadow,
		Vector3(0.0, ridge_y - 0.02 * scale_h, (z_front + z_back) * 0.5),
		Vector3(0.095 * scale_h, 0.095 * scale_h, (z_front - z_back) + over_z * 2.4),
		uv_timber_exp, uv_timber_exp
	)

	# Front open gable timber truss (king post + collar beam + diagonal knee braces)
	var king_h := (ridge_y - eaves_y) * 0.92
	_add_box_local(st, st_shadow, Vector3(0.0, eaves_y + king_h * 0.5, z_front), Vector3(beam_w * 0.9, king_h, beam_w * 0.85), uv_timber_under, uv_timber_under)
	_add_box_local(st, st_shadow, Vector3(0.0, eaves_y + king_h * 0.44, z_front), Vector3(hw * 1.15, beam_w * 0.72, beam_w * 0.78), uv_timber_under, uv_timber_under)
	# Corner diagonal knee braces on front & right open bays
	_add_box_local(st, null, Vector3(-hw + 0.13 * scale_h, eaves_y - 0.14 * scale_h, z_front), Vector3(0.18 * scale_h, 0.06 * scale_h, 0.06 * scale_h), uv_timber_under, uv_timber_under)
	_add_box_local(st, null, Vector3(hw - 0.13 * scale_h, eaves_y - 0.14 * scale_h, z_front), Vector3(0.18 * scale_h, 0.06 * scale_h, 0.06 * scale_h), uv_timber_under, uv_timber_under)

	# 3. Interior Alchemy Workbench (strictly exempt from snow via workbench_top & workbench_front UVs!)
	var bench_w := hw * 1.18
	var bench_d := 0.34 * scale_h
	var bench_h := 0.34 * scale_h
	var bench_cx := -hw * 0.16
	var bench_cz := (z_front + z_back) * 0.5 + 0.06 * scale_h
	var bench_gy := _local_ground_y(Vector3(bench_cx, 0.0, bench_cz))
	var bench_top_y := bench_gy + bench_h
	# Lower apron / cabinet with jars
	_add_box_local(
		st, st_shadow,
		Vector3(bench_cx, bench_gy + (bench_h - 0.045 * scale_h) * 0.5, bench_cz),
		Vector3(bench_w * 0.94, bench_h - 0.045 * scale_h, bench_d * 0.88),
		uv_bench_front, uv_timber_under
	)
	# Tabletop slab (top face uses uv_bench_top -> snow_mask = 0!)
	_add_box_local(
		st, st_shadow,
		Vector3(bench_cx, bench_top_y - 0.024 * scale_h, bench_cz),
		Vector3(bench_w, 0.048 * scale_h, bench_d),
		uv_timber_under, uv_bench_top
	)
	# Small 3D wooden stool beside workbench
	var stool_cx := bench_cx + bench_w * 0.58
	var stool_cz := bench_cz + 0.06 * scale_h
	var stool_gy := _local_ground_y(Vector3(stool_cx, 0.0, stool_cz))
	_add_box_local(st, null, Vector3(stool_cx, stool_gy + 0.11 * scale_h, stool_cz), Vector3(0.13 * scale_h, 0.22 * scale_h, 0.13 * scale_h), uv_timber_under, uv_timber_under)

	# 4. Interior Alchemy Bottle Shelf mounted against northeast BackWall (snow_mask = 0!)
	var shelf_w := hw * 1.24
	var shelf_h := 0.52 * scale_h
	var shelf_d := 0.15 * scale_h
	var shelf_cx := 0.04 * scale_h
	var shelf_cz := z_back + 0.14 * scale_h
	var shelf_gy := _local_ground_y(Vector3(shelf_cx, 0.0, shelf_cz)) + 0.10 * scale_h
	_add_box_local(
		st, st_shadow,
		Vector3(shelf_cx, shelf_gy + shelf_h * 0.5, shelf_cz),
		Vector3(shelf_w, shelf_h, shelf_d),
		uv_shelf, uv_timber_under
	)

	# 5. Interior Small Hanging Alchemy Sign (tucked under front gable beam, binary cutout, snow_mask = 0, NOT in ShadowProxy)
	var sign_w := 0.24 * scale_h
	var sign_h := 0.24 * scale_h
	var sign_cx := hw * 0.42
	var sign_top := eaves_y - beam_w * 0.82
	var sign_z := z_front - 0.04 * scale_h
	var sign_v := [
		Vector3(sign_cx - sign_w * 0.5, sign_top, sign_z),
		Vector3(sign_cx + sign_w * 0.5, sign_top, sign_z),
		Vector3(sign_cx + sign_w * 0.5, sign_top - sign_h, sign_z),
		Vector3(sign_cx - sign_w * 0.5, sign_top - sign_h, sign_z),
	]
	_add_quad_local(st, null, sign_v, _rect_to_quad_uv(uv_sign), Vector3(0, 0, 1))

	var mi := MeshInstance3D.new()
	mi.name = "InteriorMesh"
	mi.mesh = st.commit()
	mi.material_override = workshop_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _build_lanterns(hw: float, z_front: float, z_back: float, eaves_y: float, scale_h: float) -> void:
	lanterns_root = Node3D.new()
	lanterns_root.name = "Lanterns"
	add_child(lanterns_root)
	lantern_cores.clear()

	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_color = Color("#34312f")
	iron_mat.roughness = 0.85

	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = Color("#ffbe5c")
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.emission_enabled = true
	core_mat.emission = Color("#ffb64c")
	core_mat.emission_energy_multiplier = 1.65

	# Two hanging warm amber lanterns under the two open eaves (front southwest & right southeast)
	var lantern_specs := [
		{"name": "FrontLantern", "pos": Vector3(-hw * 0.36, eaves_y - 0.16 * scale_h, z_front - 0.04 * scale_h)},
		{"name": "RightLantern", "pos": Vector3(hw - 0.06 * scale_h, eaves_y - 0.16 * scale_h, lerpf(z_back, z_front, 0.52))},
	]
	var ls := 0.085 * scale_h
	for spec: Dictionary in lantern_specs:
		var lnode := Node3D.new()
		lnode.name = String(spec["name"])
		lnode.position = spec["pos"]
		lanterns_root.add_child(lnode)

		# Hanging chain & iron cap/base
		var chain := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(ls * 0.18, ls * 1.1, ls * 0.18)
		chain.mesh = cm
		chain.material_override = iron_mat
		chain.position = Vector3(0.0, ls * 0.95, 0.0)
		chain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lnode.add_child(chain)

		for cy in [ls * 0.56, -ls * 0.54]:
			var cap := MeshInstance3D.new()
			var cap_m := BoxMesh.new()
			cap_m.size = Vector3(ls * 1.18, ls * 0.18, ls * 1.18)
			cap.mesh = cap_m
			cap.material_override = iron_mat
			cap.position = Vector3(0.0, cy, 0.0)
			cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lnode.add_child(cap)

		# 4 corner iron bars
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var bar := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(ls * 0.14, ls * 1.0, ls * 0.14)
			bar.mesh = bm
			bar.material_override = iron_mat
			bar.position = Vector3(corner.x * ls * 0.48, 0.0, corner.y * ls * 0.48)
			bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lnode.add_child(bar)

		# Independent UNSHADED glowing amber lantern core (excluded from snow_materials)
		var core := MeshInstance3D.new()
		core.name = "LanternCore"
		var core_mesh := BoxMesh.new()
		core_mesh.size = Vector3(ls * 0.78, ls * 0.92, ls * 0.78)
		core.mesh = core_mesh
		core.material_override = core_mat
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lnode.add_child(core)
		lantern_cores.append(core)

	# Single centered under-eave OmniLight anchor (replaces legacy (956, 252) lamp without double-lighting)
	light_anchor = Marker3D.new()
	light_anchor.name = "WorkshopLightAnchor"
	light_anchor.position = Vector3(0.06 * scale_h, eaves_y - 0.14 * scale_h, lerpf(z_back, z_front, 0.56))
	add_child(light_anchor)

func _create_workshop_material(atlas_tex: Texture2D, mask_tex: Texture2D, tint: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SNOW_SHADER
	mat.set_shader_parameter("albedo_texture", atlas_tex)
	mat.set_shader_parameter("snow_mask_texture", mask_tex)
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("surface_kind", 7)
	mat.set_shader_parameter("snow_slope_threshold", SNOW_SLOPE_THRESHOLD)
	mat.set_shader_parameter("world_snow_grain_scale", 40.8)
	mat.set_shader_parameter("shadow_floor", 0.52)
	mat.set_shader_parameter("ambient_wood_floor", 0.0)
	mat.set_shader_parameter("contact_shadow_color", CONTACT_SHADOW_COLOR)
	mat.set_shader_parameter("skylight_uv_rect", Vector4.ZERO)
	mat.set_shader_parameter("eave_shadow_y_band", Vector2.ZERO)
	mat.set_shader_parameter("eave_shadow_xz_rect", Vector4.ZERO)
	return mat

func _local_ground_y(local_pt: Vector3) -> float:
	if flat_foundation:
		return 0.0
	var world_pt := position + basis * Vector3(local_pt.x, 0.0, local_pt.z)
	return TERRAIN.rendered_ground_y(world_pt) - position.y

func _load_texture(path: String, mipmaps: bool) -> Texture2D:
	var img := Image.new()
	if img.load(ProjectSettings.globalize_path(path)) == OK:
		if mipmaps:
			img.generate_mipmaps()
		return ImageTexture.create_from_image(img)
	return load(path) as Texture2D

func _load_manifest() -> Dictionary:
	var f := FileAccess.open(ATLAS_JSON_PATH, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}

func _get_rect(faces: Dictionary, face_name: String) -> Rect2:
	if not faces.has(face_name):
		return Rect2(0.0, 0.0, 0.1, 0.1)
	var quad: Array = faces[face_name].get("uv_quad_tl_tr_br_bl", [])
	if quad.size() < 3:
		return Rect2(0.0, 0.0, 0.1, 0.1)
	var tl := Vector2(float(quad[0][0]), float(quad[0][1]))
	var br := Vector2(float(quad[2][0]), float(quad[2][1]))
	return Rect2(tl, br - tl)

func _rect_to_quad_uv(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([
		r.position,
		Vector2(r.position.x + r.size.x, r.position.y),
		r.position + r.size,
		Vector2(r.position.x, r.position.y + r.size.y),
	])

func _add_quad_with_shadow(
	st: SurfaceTool,
	st_shadow: SurfaceTool,
	pivot_xform: Transform3D,
	verts: Array,
	uvs: PackedVector2Array,
	normal: Vector3
) -> void:
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_normal(normal)
		st.set_uv(uvs[k])
		st.add_vertex(verts[k])
	if st_shadow != null:
		var wn := (pivot_xform.basis * normal).normalized()
		for k in [0, 1, 2, 0, 2, 3]:
			st_shadow.set_normal(wn)
			st_shadow.set_uv(uvs[k])
			st_shadow.add_vertex(pivot_xform * verts[k])

func _add_quad_local(
	st: SurfaceTool,
	st_shadow: SurfaceTool,
	verts: Array,
	uvs: PackedVector2Array,
	normal: Vector3
) -> void:
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_normal(normal)
		st.set_uv(uvs[k])
		st.add_vertex(verts[k])
	if st_shadow != null:
		for k in [0, 1, 2, 0, 2, 3]:
			st_shadow.set_normal(normal)
			st_shadow.set_uv(uvs[k])
			st_shadow.add_vertex(verts[k])

func _add_tri_local(
	st: SurfaceTool,
	st_shadow: SurfaceTool,
	verts: Array,
	uvs: PackedVector2Array,
	normal: Vector3
) -> void:
	for k in [0, 1, 2]:
		st.set_normal(normal)
		st.set_uv(uvs[k])
		st.add_vertex(verts[k])
	if st_shadow != null:
		for k in [0, 1, 2]:
			st_shadow.set_normal(normal)
			st_shadow.set_uv(uvs[k])
			st_shadow.add_vertex(verts[k])

func _add_box_local(
	st: SurfaceTool,
	st_shadow: SurfaceTool,
	c: Vector3,
	sz: Vector3,
	r_side: Rect2,
	r_top: Rect2
) -> void:
	var hx := sz.x * 0.5
	var hy := sz.y * 0.5
	var hz := sz.z * 0.5
	var uv_s := _rect_to_quad_uv(r_side)
	var uv_t := _rect_to_quad_uv(r_top)
	var sides := [
		{"v": [Vector3(-hx, hy, hz), Vector3(hx, hy, hz), Vector3(hx, -hy, hz), Vector3(-hx, -hy, hz)], "n": Vector3(0, 0, 1), "uv": uv_s},
		{"v": [Vector3(hx, hy, -hz), Vector3(-hx, hy, -hz), Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz)], "n": Vector3(0, 0, -1), "uv": uv_s},
		{"v": [Vector3(-hx, hy, -hz), Vector3(-hx, hy, hz), Vector3(-hx, -hy, hz), Vector3(-hx, -hy, -hz)], "n": Vector3(-1, 0, 0), "uv": uv_s},
		{"v": [Vector3(hx, hy, hz), Vector3(hx, hy, -hz), Vector3(hx, -hy, -hz), Vector3(hx, -hy, hz)], "n": Vector3(1, 0, 0), "uv": uv_s},
		{"v": [Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz)], "n": Vector3(0, 1, 0), "uv": uv_t},
	]
	for s_info: Dictionary in sides:
		var vs: Array = []
		for pt: Vector3 in s_info["v"]:
			vs.append(c + pt)
		_add_quad_local(st, st_shadow, vs, s_info["uv"], s_info["n"])
