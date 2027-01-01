extends RefCounted
## A mesh per design and a shared material, independent transforms per placement.
## Model coordinates are in metres. Local origin = foot, attachment or axle pivot.

const OPAQUE := preload("res://shaders/hd2d/voxel.gdshader")
const FADE := preload("res://shaders/hd2d/voxel_fade.gdshader")
const DIR := "res://art/hd2d/models/"
# The menu and bind_outdoor() create visual instances on the main thread.
# The V2 prefetch worker builds the shared layout only, before this cache is used.
static var _models: Dictionary[String, ArrayMesh] = {}
static var _surface: ShaderMaterial


static func mesh(id: String) -> ArrayMesh:
	if not _models.has(id):
		var resource := load(DIR + id + ".res") as ArrayMesh
		if resource == null:
			push_error("Missing voxel model " + id)
			return null
		_models[id] = resource
	return _models[id]


static func material() -> ShaderMaterial:
	if _surface == null:
		_surface = ShaderMaterial.new()
		_surface.shader = OPAQUE
	return _surface


## Missing X/Z spans retain the model's proportions at the authored height.
static func fit(id: String, size: Vector3) -> Vector3:
	var extent := mesh(id).get_aabb().size.max(Vector3.ONE * .0001)
	var result := Vector3.ONE * (size.y / extent.y if size.y > 0.0 else 1.0)
	if size.x > 0.0:
		result.x = size.x / extent.x
	if size.z > 0.0:
		result.z = size.z / extent.z
	return result


static func create(id: String, height: float = 0.0) -> MeshInstance3D:
	var result := MeshInstance3D.new()
	result.name = id.get_file()
	result.set_meta("voxel_id", id)
	result.mesh = mesh(id)
	result.material_override = material()
	if height > 0.0 and result.mesh != null:
		result.scale = Vector3.ONE * height / maxf(result.get_aabb().size.y, 0.0001)
	if result.mesh != null and result.mesh.has_meta(&"shadow_shell"):
		# The caster has the same faces but no seams for pigment or light.
		# Parent it to the real object so the straw's recoil also moves its shadow.
		var shell := MeshInstance3D.new()
		shell.name = "Silhouette"
		shell.mesh = result.mesh.get_meta(&"shadow_shell")
		shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		result.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		result.add_child(shell)
	return result
