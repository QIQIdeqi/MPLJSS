extends Node3D

## Art and geometry shared by the calibration scene and the playable village.
const WATER_SHADER := preload("res://shaders/hd_village_water.gdshader")
const VOX := preload("res://scripts/hd2d/voxel.gd")
const FOOT := preload("res://scripts/hd2d/model_footprint.gd")

## Global transform by walking Node3D parents: identical to global_transform in the tree,
## and still correct while GreyfordV2 is built off-tree on a worker (T-5 prebuild).
static func chain_xform(node: Node3D) -> Transform3D:
	var xform := node.transform
	var parent := node.get_parent() as Node3D
	while parent != null:
		xform = parent.transform * xform
		parent = parent.get_parent() as Node3D
	return xform

var texture_cache: Dictionary[String, Texture2D] = {}
var mat_cache: Dictionary[String, StandardMaterial3D] = {}


## Standalone 3D calibration only. Playable HD2D uses the same profile
## through the 2D mapping in village_v2_gameplay_runtime.
func preview_model(parent: Node3D, label: String, design: String, at: Vector3,
		height: float, solid := false, yaw := 0., width := 0.) -> MeshInstance3D:
	var group := _group(parent, label, at)
	group.rotation_degrees.y = yaw
	var part := VOX.create(design, height)
	if width > 0.:
		part.scale.x = width / maxf(.001, part.get_aabb().size.x)
	group.add_child(part)
	if solid:
		preview_solid(part, design)
	var bounds := part.transform * part.get_aabb()
	if bounds.size.y >= .21:
		_add_contact_shadow(group, minf(1.5, bounds.size.x * .70), minf(.82, bounds.size.z * .60))
	return part


func preview_solid(model: MeshInstance3D, design: String, fixed_parent: Node3D = null) -> void:
	var basis := model.basis
	var scale3 := basis.get_scale()
	var group := fixed_parent if fixed_parent else (model.get_parent() as Node3D)
	var height := clampf(model.get_aabb().size.y * scale3.y, .22, .96)
	for area: Rect2 in FOOT.profile(design, model.mesh):
		var center := area.get_center()
		var at := model.transform * Vector3(center.x, 0, center.y)
		var body := _solid(group, "Footprint", at + Vector3.UP * height * .5,
				Vector3(area.size.x * scale3.x, height, area.size.y * scale3.z))
		body.rotation.y = model.rotation.y


func _add_contact_shadow(parent: Node3D, w: float, d: float) -> MeshInstance3D:
	return contact_shadow(parent, w, d, .012)


static func contact_shadow(parent: Node3D, w: float, d: float, y_offset: float) -> MeshInstance3D:
	# The same soft ground effect as moving actors. This is never a sprite,
	# an occluder or a solid part of the object.
	var shadow := MeshInstance3D.new()
	shadow.name = "ContactShadow"
	var plane := PlaneMesh.new()
	plane.size = Vector2(w, d)
	plane.material = preload("res://levels/village_contact.tres")
	shadow.mesh = plane
	shadow.position.y = y_offset
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(shadow)
	return shadow


func _textured_box(parent: Node3D, part_name: String, center: Vector3, size: Vector3, tex_file: String, solid: bool, yaw_deg: float) -> Node3D:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	part.material_override = _tiled_mat(tex_file, size)
	if solid:
		var body := _solid(parent, part_name, center, size)
		body.rotation_degrees.y = yaw_deg
		body.add_child(part)
		return body
	part.name = part_name
	part.position = center
	part.rotation_degrees.y = yaw_deg
	parent.add_child(part, true)
	return part


func _tiled_mat(tex_file: String, _size: Vector3) -> StandardMaterial3D:
	# Tile the terrain materials at 128 px per metre.
	var key := tex_file
	if not mat_cache.has(key):
		var m := StandardMaterial3D.new()
		var tex := _load_block1_tex(tex_file)
		m.albedo_texture = tex
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3(1.0, 1.0, 1.0) # 128px texture covers 1.0u = 128 px/u
		m.roughness = 0.95
		mat_cache[key] = m
	return mat_cache[key]


func _load_block1_tex(file_name: String) -> Texture2D:
	if not texture_cache.has(file_name):
		var path := "res://art/village_v2/block1_sw/" + file_name
		texture_cache[file_name] = load(path) as Texture2D
	return texture_cache[file_name]


func _group(parent: Node3D, group_name: String, center: Vector3) -> Node3D:
	var group := Node3D.new()
	group.name = group_name
	group.position = center
	parent.add_child(group, true)
	return group


func _solid(parent: Node3D, body_name: String, center: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.position = center
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body, true)
	return body
