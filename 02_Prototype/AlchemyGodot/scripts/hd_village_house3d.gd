extends Node3D
class_name HdVillageHouse3D

const TERRAIN := preload("res://scripts/hd_village_terrain.gd")
const SNOW_SHADER := preload("res://scripts/hd_village_prop_snow.gdshader")
const ATLAS_PNG_PATH := "res://art/village_hd/house_3d_atlas.png"
const ATLAS_JSON_PATH := "res://art/village_hd/house_3d_atlas.json"

const TARGET_RIDGE_HEIGHT := 1.58
const DEMO_RIDGE_HEIGHT := 3.0
const FADE_TARGET := 0.25
const CONTACT_SHADOW_COLOR := Color(0.18, 0.14, 0.11, 0.25)

var body_mesh: MeshInstance3D
var eave_mesh: MeshInstance3D
var base_mesh: MeshInstance3D
var shadow_proxy: MeshInstance3D
var eave_contact_shadow: MeshInstance3D
var house_material: ShaderMaterial
var current_opacity := 1.0
var flat_foundation := false
const NATIVE_FACETS := preload("res://scripts/hd_village_native_facets.gd")
var native_facets: NATIVE_FACETS

var part_boxes: Array[Dictionary] = []

func setup(
	anchor_pixel: Vector2,
	target_height: float = TARGET_RIDGE_HEIGHT,
	yaw_deg: float = 0.0,
	depth_scale: float = 1.0,
	has_sign: bool = false,
	tint: Color = Color.WHITE,
	has_awning: bool = false,
	on_flat_site: bool = false
) -> ShaderMaterial:
	flat_foundation = on_flat_site
	position = Vector3.ZERO if flat_foundation else TERRAIN.world_at(anchor_pixel)
	rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	var s := target_height / DEMO_RIDGE_HEIGHT
	var d_scale := clampf(depth_scale, 0.55, 1.2)

	var atlas_tex := _load_atlas_texture()
	var manifest := _load_manifest()
	var faces: Dictionary = manifest.get("faces", {})
	var atlas_size: Array = manifest.get("atlas_size_px", [1024, 1024])
	var atlas_h := maxf(float(atlas_size[1]), 1.0)

	var hw := 1.5 * s
	var depth := 3.0 * s * d_scale # z in [-depth, 0.0], front wall anchored at z = 0.0
	var base_y := 0.5 * s
	var eaves_y := 2.0 * s
	var ridge_y := 3.0 * s
	var roof_overhang_z := 0.125 * s
	var roof_z_front := roof_overhang_z
	var roof_z_back := -depth - roof_overhang_z
	var roof_eave_x := hw + 0.20 * s
	var roof_slope := (ridge_y - eaves_y) / maxf(hw, 0.001)
	var roof_eave_y := eaves_y - roof_slope * (roof_eave_x - hw)

	# Awning shortened to y ~= 605 (40px = 0.40u south of y = 565)
	var awn_hw := 0.75 * s
	var awn_y0 := 1.82 * s
	var awn_y1 := 1.44 * s
	var awn_z0 := 0.012
	var awn_z1 := 0.40 * (target_height / TARGET_RIDGE_HEIGHT)

	# Sign mounted on east corner post (excluded from occlusion AABB)
	var sign_x0 := hw
	var sign_x1 := hw + 0.90 * s
	var sign_y0 := 1.05 * s
	var sign_y1 := 1.95 * s
	var sign_z := 0.032

	house_material = _create_house_material(atlas_tex, manifest, s, awn_hw, awn_y0, tint, has_awning)

	# 1. Body mesh (upper walls y >= base_y + gable + roof + sign)
	var st_body := SurfaceTool.new()
	st_body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_shadow := SurfaceTool.new()
	st_shadow.begin(Mesh.PRIMITIVE_TRIANGLES)

	var front_uv := _get_pentagon_uvs(faces, "front", atlas_h, 2.0)
	var back_uv := _get_pentagon_uvs(faces, "back", atlas_h, 2.0)
	var left_uv := _get_quad_uvs(faces, "left")
	var right_uv := _get_quad_uvs(faces, "right")
	var roof_l_uv := _get_quad_uvs(faces, "roof_left")
	var roof_r_uv := _get_quad_uvs(faces, "roof_right")
	var awn_uv := _get_quad_uvs(faces, "awning")
	var sign_uv := _get_quad_uvs(faces, "sign")

	# Split front/back pentagons at base_y (stone_y = 320/384 from top -> 5/6 of 3.0u = 0.5u from bottom)
	var front_upper_uv := _upper_pentagon_uvs(front_uv, 5.0 / 6.0)
	var back_upper_uv := _upper_pentagon_uvs(back_uv, 5.0 / 6.0)
	var left_cropped_uv := _crop_quad_u(left_uv, d_scale)
	var right_cropped_uv := _crop_quad_u(right_uv, d_scale)
	var left_upper_uv := _upper_quad_uvs(left_cropped_uv, 0.75)
	var right_upper_uv := _upper_quad_uvs(right_cropped_uv, 0.75)

	var front_verts := [
		Vector3(-hw, eaves_y, 0.0), Vector3(0.0, ridge_y, 0.0), Vector3(hw, eaves_y, 0.0),
		Vector3(hw, base_y, 0.0), Vector3(-hw, base_y, 0.0),
	]
	var back_verts := [
		Vector3(hw, eaves_y, -depth), Vector3(0.0, ridge_y, -depth), Vector3(-hw, eaves_y, -depth),
		Vector3(-hw, base_y, -depth), Vector3(hw, base_y, -depth),
	]
	var left_verts := [
		Vector3(-hw, eaves_y, -depth), Vector3(-hw, eaves_y, 0.0),
		Vector3(-hw, base_y, 0.0), Vector3(-hw, base_y, -depth),
	]
	var right_verts := [
		Vector3(hw, eaves_y, 0.0), Vector3(hw, eaves_y, -depth),
		Vector3(hw, base_y, -depth), Vector3(hw, base_y, 0.0),
	]
	var roof_l_verts := [
		Vector3(0.0, ridge_y, roof_z_back), Vector3(0.0, ridge_y, roof_z_front),
		Vector3(-roof_eave_x, roof_eave_y, roof_z_front), Vector3(-roof_eave_x, roof_eave_y, roof_z_back),
	]
	var roof_r_verts := [
		Vector3(0.0, ridge_y, roof_z_front), Vector3(0.0, ridge_y, roof_z_back),
		Vector3(roof_eave_x, roof_eave_y, roof_z_back), Vector3(roof_eave_x, roof_eave_y, roof_z_front),
	]
	var sign_verts := [
		Vector3(sign_x0, sign_y1, sign_z), Vector3(sign_x1, sign_y1, sign_z),
		Vector3(sign_x1, sign_y0, sign_z), Vector3(sign_x0, sign_y0, sign_z),
	]

	for st in [st_body, st_shadow]:
		_add_poly(st, front_verts, [0, 1, 2, 3, 4], front_upper_uv, Vector3(0, 0, 1))
		_add_poly(st, back_verts, [0, 1, 2, 3, 4], back_upper_uv, Vector3(0, 0, -1))
		_add_poly(st, left_verts, [0, 1, 2, 3], left_upper_uv, Vector3(-1, 0, 0))
		_add_poly(st, right_verts, [0, 1, 2, 3], right_upper_uv, Vector3(1, 0, 0))
		_add_poly(st, roof_l_verts, [0, 1, 2, 3], roof_l_uv, Vector3(-1.0, 1.5, 0.0).normalized())
		_add_poly(st, roof_r_verts, [0, 1, 2, 3], roof_r_uv, Vector3(1.0, 1.5, 0.0).normalized())
	if has_sign:
		_add_poly(st_body, sign_verts, [0, 1, 2, 3], sign_uv, Vector3(0, 0, 1))

	# Silhouette-breaking 3D attachments (chimney, ridge beam ends, door stone step) synced with Body & ShadowProxy
	var stone_uv := Rect2(front_uv[4].x + 0.02, lerpf(front_uv[1].y, front_uv[4].y, 0.86), 0.08, 0.05)
	var timber_uv := Rect2(front_uv[0].x + 0.004, front_uv[0].y + 0.004, 0.012, 0.04)
	# Ridge beam protruding caps on front & back gable apex
	for rz in [roof_z_front + 0.03 * s, roof_z_back - 0.03 * s]:
		_add_box_to_st(st_body, st_shadow, Vector3(0.0, ridge_y - 0.04 * s, rz), Vector3(0.16 * s, 0.16 * s, 0.20 * s), timber_uv)
	# Brick/stone chimney rising out of roof slope (position varies by yaw to break clone feel)
	var chim_x := hw * (0.48 if yaw_deg <= 0.0 else -0.46)
	var chim_z := -depth * 0.36
	var chim_base_y := eaves_y + (ridge_y - eaves_y) * (1.0 - absf(chim_x) / maxf(hw, 0.001)) - 0.06 * s
	var chim_h := 0.62 * s
	_add_box_to_st(st_body, st_shadow, Vector3(chim_x, chim_base_y + chim_h * 0.5, chim_z), Vector3(0.32 * s, chim_h, 0.32 * s), stone_uv)
	_add_box_to_st(st_body, st_shadow, Vector3(chim_x, chim_base_y + chim_h + 0.04 * s, chim_z), Vector3(0.40 * s, 0.09 * s, 0.40 * s), stone_uv)
	# Grounded stone door threshold step on front facade
	var step_x := -hw * 0.36
	var step_z := 0.13 * s
	var step_gy := _local_ground_y(Vector3(step_x, 0.0, step_z))
	_add_box_to_st(st_body, st_shadow, Vector3(step_x, step_gy + 0.04 * s, step_z), Vector3(0.76 * s, 0.14 * s, 0.28 * s), stone_uv)

	body_mesh = MeshInstance3D.new()
	body_mesh.name = "Body"
	body_mesh.mesh = st_body.commit()
	body_mesh.material_override = house_material
	body_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(body_mesh)

	# 2. Eave mesh (optional porch awning, cast_shadow OFF)
	eave_mesh = null
	if has_awning:
		var st_eave := SurfaceTool.new()
		st_eave.begin(Mesh.PRIMITIVE_TRIANGLES)
		var awn_verts: Array[Vector3] = [
			Vector3(-awn_hw, awn_y0, awn_z0), Vector3(awn_hw, awn_y0, awn_z0),
			Vector3(awn_hw, awn_y1, awn_z1), Vector3(-awn_hw, awn_y1, awn_z1),
		]
		var awn_normal: Vector3 = (awn_verts[1] - awn_verts[0]).cross(awn_verts[3] - awn_verts[0]).normalized()
		if awn_normal.y < 0.0:
			awn_normal = -awn_normal
		_add_poly(st_eave, awn_verts, [0, 1, 2, 3], awn_uv, awn_normal)
		eave_mesh = MeshInstance3D.new()
		eave_mesh.name = "Eave"
		eave_mesh.mesh = st_eave.commit()
		eave_mesh.material_override = house_material
		eave_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(eave_mesh)

	# 3. Ground-hugging stone Base mesh (samples rendered_ground_y along all 4 edges)
	var st_base := SurfaceTool.new()
	st_base.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base_min_y := _build_grounded_base(st_base, st_shadow, hw, depth, base_y, front_uv, back_uv, left_cropped_uv, right_cropped_uv)
	base_mesh = MeshInstance3D.new()
	base_mesh.name = "Base"
	base_mesh.mesh = st_base.commit()
	base_mesh.material_override = house_material
	base_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(base_mesh)

	# 4. ShadowProxy (opaque SHADOWS_ONLY proxy for Body + Base, excludes Eave & Sign)
	shadow_proxy = MeshInstance3D.new()
	shadow_proxy.name = "ShadowProxy"
	shadow_proxy.mesh = st_shadow.commit()
	var proxy_mat := StandardMaterial3D.new()
	proxy_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	proxy_mat.albedo_texture = atlas_tex
	proxy_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	proxy_mat.alpha_scissor_threshold = 0.46
	shadow_proxy.material_override = proxy_mat
	shadow_proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(shadow_proxy)

	# 5. Eave ground contact shadow (only when porch awning is enabled)
	eave_contact_shadow = null
	if has_awning:
		eave_contact_shadow = _build_eave_contact_shadow(awn_hw, awn_z0, awn_z1)
		add_child(eave_contact_shadow)

	# 6. Separate local AABBs per part (excludes east Sign and under-eave void)
	var body_aabb := AABB(
		Vector3(-roof_eave_x, base_y, roof_z_back),
		Vector3(roof_eave_x * 2.0, ridge_y - base_y, roof_z_front - roof_z_back)
	)
	var base_aabb := AABB(
		Vector3(-hw, base_min_y, -depth),
		Vector3(hw * 2.0, base_y - base_min_y, depth + 0.27 * s)
	)
	part_boxes = [
		{"node": body_mesh, "aabb": body_aabb},
		{"node": base_mesh, "aabb": base_aabb},
	]
	if eave_mesh != null:
		var eave_aabb := AABB(
			Vector3(-awn_hw, awn_y1, awn_z0),
			Vector3(awn_hw * 2.0, awn_y0 - awn_y1, awn_z1 - awn_z0)
		)
		part_boxes.append({"node": eave_mesh, "aabb": eave_aabb})
	set_fade_opacity(1.0)
	return house_material

func _build_grounded_base(
	st_base: SurfaceTool,
	st_shadow: SurfaceTool,
	hw: float,
	depth: float,
	base_y: float,
	front_uv: PackedVector2Array,
	back_uv: PackedVector2Array,
	left_uv: PackedVector2Array,
	right_uv: PackedVector2Array
) -> float:
	var min_y := 0.0
	var sides := [
		{"a": Vector3(-hw, base_y, 0.0), "b": Vector3(hw, base_y, 0.0), "n": Vector3(0, 0, 1),
			"u0": front_uv[4].x, "u1": front_uv[3].x,
			"v_top": lerpf(front_uv[1].y, front_uv[4].y, 5.0 / 6.0), "v_bot": front_uv[4].y},
		{"a": Vector3(hw, base_y, -depth), "b": Vector3(-hw, base_y, -depth), "n": Vector3(0, 0, -1),
			"u0": back_uv[4].x, "u1": back_uv[3].x,
			"v_top": lerpf(back_uv[1].y, back_uv[4].y, 5.0 / 6.0), "v_bot": back_uv[4].y},
		{"a": Vector3(-hw, base_y, -depth), "b": Vector3(-hw, base_y, 0.0), "n": Vector3(-1, 0, 0),
			"u0": left_uv[0].x, "u1": left_uv[1].x,
			"v_top": lerpf(left_uv[0].y, left_uv[3].y, 0.75), "v_bot": left_uv[3].y},
		{"a": Vector3(hw, base_y, 0.0), "b": Vector3(hw, base_y, -depth), "n": Vector3(1, 0, 0),
			"u0": right_uv[0].x, "u1": right_uv[1].x,
			"v_top": lerpf(right_uv[0].y, right_uv[3].y, 0.75), "v_bot": right_uv[3].y},
	]
	for side: Dictionary in sides:
		var a: Vector3 = side["a"]
		var b: Vector3 = side["b"]
		var n: Vector3 = side["n"]
		var segs := maxi(8, ceili(a.distance_to(b) / 0.08))
		for i in segs:
			var t0 := float(i) / segs
			var t1 := float(i + 1) / segs
			var p0 := a.lerp(b, t0)
			var p1 := a.lerp(b, t1)
			var g0 := _local_ground_y(p0) - 0.025
			var g1 := _local_ground_y(p1) - 0.025
			min_y = minf(min_y, minf(g0, g1))
			var b0 := Vector3(p0.x, g0, p0.z)
			var b1 := Vector3(p1.x, g1, p1.z)
			var u0 := lerpf(float(side["u0"]), float(side["u1"]), t0)
			var u1 := lerpf(float(side["u0"]), float(side["u1"]), t1)
			var vt := float(side["v_top"])
			var vb := float(side["v_bot"])
			var quad_v := [p0, p1, b1, b0]
			var quad_uv := PackedVector2Array([Vector2(u0, vt), Vector2(u1, vt), Vector2(u1, vb), Vector2(u0, vb)])
			_add_poly(st_base, quad_v, [0, 1, 2, 3], quad_uv, n)
			_add_poly(st_shadow, quad_v, [0, 1, 2, 3], quad_uv, n)
	return min_y

func _build_eave_contact_shadow(awn_hw: float, z0: float, z1: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 8
	var nz := 4
	for ix in nx:
		var x0 := lerpf(-awn_hw, awn_hw, float(ix) / nx)
		var x1 := lerpf(-awn_hw, awn_hw, float(ix + 1) / nx)
		var u0 := float(ix) / nx
		var u1 := float(ix + 1) / nx
		for iz in nz:
			var zz0 := lerpf(z0, z1, float(iz) / nz)
			var zz1 := lerpf(z0, z1, float(iz + 1) / nz)
			var v0 := float(iz) / nz
			var v1 := float(iz + 1) / nz
			var p00 := Vector3(x0, _local_ground_y(Vector3(x0, 0.0, zz0)) + 0.012, zz0)
			var p10 := Vector3(x1, _local_ground_y(Vector3(x1, 0.0, zz0)) + 0.012, zz0)
			var p11 := Vector3(x1, _local_ground_y(Vector3(x1, 0.0, zz1)) + 0.012, zz1)
			var p01 := Vector3(x0, _local_ground_y(Vector3(x0, 0.0, zz1)) + 0.012, zz1)
			var uvs := PackedVector2Array([Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)])
			_add_poly(st, [p00, p10, p11, p01], [0, 1, 2, 3], uvs, Vector3.UP)
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "EaveContactShadow"
	mesh_inst.mesh = st.commit()
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform vec4 shadow_color : source_color = vec4(0.18, 0.14, 0.11, 0.25);
void fragment() {
	float fx = smoothstep(0.0, 0.22, min(UV.x, 1.0 - UV.x));
	float fy = smoothstep(0.0, 0.04, UV.y) * smoothstep(0.0, 0.30, 1.0 - UV.y);
	float edge_mask = fx * fy;
	ALBEDO = shadow_color.rgb;
	ALPHA = shadow_color.a * edge_mask;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("shadow_color", CONTACT_SHADOW_COLOR)
	mat.render_priority = -1
	mesh_inst.material_override = mat
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mesh_inst

func _local_ground_y(local_pt: Vector3) -> float:
	if flat_foundation:
		return 0.0
	var world_pt := position + basis * Vector3(local_pt.x, 0.0, local_pt.z)
	return TERRAIN.rendered_ground_y(world_pt) - position.y

func _create_house_material(
	atlas_tex: Texture2D,
	manifest: Dictionary,
	s: float,
	awn_hw: float,
	awn_y0: float,
	tint: Color = Color.WHITE,
	has_awning: bool = false
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SNOW_SHADER
	mat.set_shader_parameter("albedo_texture", atlas_tex)
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("surface_kind", 7)
	mat.set_shader_parameter("world_snow_grain_scale", 40.8)
	mat.set_shader_parameter("shadow_floor", 0.52)
	mat.set_shader_parameter("ambient_wood_floor", 0.0)
	mat.set_shader_parameter("contact_shadow_color", CONTACT_SHADOW_COLOR)
	var sky_arr: Array = manifest.get("skylight_uv_rect", [0.625, 0.765625, 0.6875, 0.828125])
	if sky_arr.size() == 4:
		mat.set_shader_parameter("skylight_uv_rect", Vector4(
			float(sky_arr[0]), float(sky_arr[1]), float(sky_arr[2]), float(sky_arr[3])
		))
	if has_awning:
		# Scoped strictly to front wall beneath awning (scaled by s to match v_local_pos)
		mat.set_shader_parameter("eave_shadow_y_band", Vector2(1.15 * s, awn_y0))
		mat.set_shader_parameter("eave_shadow_xz_rect", Vector4(-awn_hw, awn_hw, -0.05, 0.06))
	else:
		mat.set_shader_parameter("eave_shadow_y_band", Vector2.ZERO)
		mat.set_shader_parameter("eave_shadow_xz_rect", Vector4.ZERO)
	return mat

func toggle_native_facets(height: float, depth_scale: float, tint: Color) -> bool:
	if native_facets == null:
		var sample := NATIVE_FACETS.new()
		sample.name = "NativeFacets"
		add_child(sample)
		if not sample.build(height, depth_scale, tint, flat_foundation):
			sample.free()
			return false
		var contact := _build_eave_contact_shadow(height * 0.57, -height * depth_scale - 0.10, 0.16)
		contact.name = "FootprintContactShadow"
		sample.add_child(contact)
		native_facets = sample
		native_facets.hide()

	var enabled := not native_facets.visible
	native_facets.visible = enabled
	for part: MeshInstance3D in [body_mesh, eave_mesh, base_mesh, shadow_proxy, eave_contact_shadow]:
		if part != null:
			part.visible = not enabled
	return enabled

func update_occlusion(eye_world: Vector3, feet_world: Vector3, body_height: float, delta: float) -> bool:
	var occluding := is_occluding_target(eye_world, feet_world, body_height)
	var target := FADE_TARGET if occluding else 1.0
	var next_opacity := target if delta <= 0.0 else move_toward(current_opacity, target, delta * (8.0 if occluding else 4.5))
	if not is_equal_approx(next_opacity, current_opacity) or delta <= 0.0:
		set_fade_opacity(next_opacity)
	return occluding

func is_occluding_target(eye_world: Vector3, feet_world: Vector3, body_height: float) -> bool:
	var samples := [
		feet_world + Vector3(0.0, body_height * 0.84, 0.0),
		feet_world + Vector3(0.0, body_height * 0.54, 0.0),
	]
	for entry: Dictionary in part_boxes:
		var node: Node3D = entry["node"]
		var box: AABB = entry["aabb"]
		var inv := node.global_transform.affine_inverse()
		var local_eye := inv * eye_world
		for sample: Vector3 in samples:
			var local_sample := inv * sample
			if segment_hits_aabb(local_eye, local_sample, box):
				return true
	return false

static func segment_hits_aabb(a: Vector3, b: Vector3, box: AABB) -> bool:
	var dir := b - a
	var t_min := 0.0
	var t_max := 1.0
	var p_min := box.position
	var p_max := box.position + box.size
	for axis in 3:
		var o: float = a[axis]
		var d: float = dir[axis]
		var bmin: float = p_min[axis]
		var bmax: float = p_max[axis]
		if absf(d) < 1e-6:
			if o < bmin or o > bmax:
				return false
		else:
			var inv_d := 1.0 / d
			var t0 := (bmin - o) * inv_d
			var t1 := (bmax - o) * inv_d
			if t0 > t1:
				var tmp := t0
				t0 = t1
				t1 = tmp
			t_min = maxf(t_min, t0)
			t_max = minf(t_max, t1)
			if t_min > t_max:
				return false
	return t_max >= 0.0 and t_min <= 1.0

func set_fade_opacity(opacity: float) -> void:
	current_opacity = clampf(opacity, 0.0, 1.0)
	for part: MeshInstance3D in [body_mesh, eave_mesh, base_mesh]:
		if part != null:
			part.set_instance_shader_parameter("card_opacity", current_opacity)
			part.set_instance_shader_parameter("alpha_hash_scale", 1.0)

func _load_atlas_texture() -> Texture2D:
	var img := Image.new()
	var err := img.load(ProjectSettings.globalize_path(ATLAS_PNG_PATH))
	if err == OK:
		img.generate_mipmaps()
		return ImageTexture.create_from_image(img)
	return load(ATLAS_PNG_PATH) as Texture2D

func _load_manifest() -> Dictionary:
	var f := FileAccess.open(ATLAS_JSON_PATH, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}

func _get_quad_uvs(faces: Dictionary, face_name: String) -> PackedVector2Array:
	var out := PackedVector2Array()
	if not faces.has(face_name):
		return out
	for pt: Array in faces[face_name].get("uv_quad_tl_tr_br_bl", []):
		out.append(Vector2(float(pt[0]), float(pt[1])))
	return out

func _get_pentagon_uvs(faces: Dictionary, face_name: String, atlas_h: float, inset_px: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if not faces.has(face_name):
		return out
	var v_inset := inset_px / atlas_h
	var arr: Array = faces[face_name].get("uv_pentagon_ccw", [])
	for i in arr.size():
		var pt: Array = arr[i]
		var v := float(pt[1])
		if i <= 2:
			v += v_inset
		out.append(Vector2(float(pt[0]), v))
	return out

func _upper_pentagon_uvs(uvs: PackedVector2Array, ratio: float) -> PackedVector2Array:
	var v_split := lerpf(uvs[1].y, uvs[4].y, ratio)
	return PackedVector2Array([
		uvs[0], uvs[1], uvs[2],
		Vector2(uvs[3].x, v_split),
		Vector2(uvs[4].x, v_split),
	])

func _upper_quad_uvs(uvs: PackedVector2Array, ratio: float) -> PackedVector2Array:
	var v_split := lerpf(uvs[0].y, uvs[3].y, ratio)
	return PackedVector2Array([
		uvs[0], uvs[1],
		Vector2(uvs[2].x, v_split),
		Vector2(uvs[3].x, v_split),
	])

func _crop_quad_u(uvs: PackedVector2Array, ratio: float) -> PackedVector2Array:
	if ratio >= 0.999:
		return uvs
	var u_mid := (uvs[0].x + uvs[1].x) * 0.5
	var half_span := (uvs[1].x - uvs[0].x) * 0.5 * ratio
	var u0 := u_mid - half_span
	var u1 := u_mid + half_span
	return PackedVector2Array([
		Vector2(u0, uvs[0].y),
		Vector2(u1, uvs[1].y),
		Vector2(u1, uvs[2].y),
		Vector2(u0, uvs[3].y),
	])

func _add_poly(st: SurfaceTool, verts: Array, indices: Array, uvs: PackedVector2Array, normal: Vector3) -> void:
	for i in range(1, indices.size() - 1):
		for k in [0, i, i + 1]:
			st.set_normal(normal)
			st.set_uv(uvs[k])
			st.add_vertex(verts[indices[k]])

func _add_box_to_st(st_a: SurfaceTool, st_b: SurfaceTool, c: Vector3, sz: Vector3, r: Rect2) -> void:
	var hx := sz.x * 0.5
	var hy := sz.y * 0.5
	var hz := sz.z * 0.5
	var uv_q := PackedVector2Array([
		r.position, Vector2(r.position.x + r.size.x, r.position.y),
		r.position + r.size, Vector2(r.position.x, r.position.y + r.size.y)
	])
	var sides := [
		{"v": [Vector3(-hx, hy, hz), Vector3(hx, hy, hz), Vector3(hx, -hy, hz), Vector3(-hx, -hy, hz)], "n": Vector3(0, 0, 1)},
		{"v": [Vector3(hx, hy, -hz), Vector3(-hx, hy, -hz), Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz)], "n": Vector3(0, 0, -1)},
		{"v": [Vector3(-hx, hy, -hz), Vector3(-hx, hy, hz), Vector3(-hx, -hy, hz), Vector3(-hx, -hy, -hz)], "n": Vector3(-1, 0, 0)},
		{"v": [Vector3(hx, hy, hz), Vector3(hx, hy, -hz), Vector3(hx, -hy, -hz), Vector3(hx, -hy, hz)], "n": Vector3(1, 0, 0)},
		{"v": [Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz)], "n": Vector3(0, 1, 0)},
	]
	for s_info: Dictionary in sides:
		var vs: Array = []
		for pt: Vector3 in s_info["v"]:
			vs.append(c + pt)
		var n: Vector3 = s_info["n"]
		_add_poly(st_a, vs, [0, 1, 2, 3], uv_q, n)
		_add_poly(st_b, vs, [0, 1, 2, 3], uv_q, n)
