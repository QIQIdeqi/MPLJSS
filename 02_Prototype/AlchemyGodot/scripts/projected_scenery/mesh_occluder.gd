extends RefCounted
## Static, multi-surface scenery. One transition per object; no physics bodies,
## no per-frame triangle scans. Each streamed scope owns its own instances.
const FADE := preload("res://scripts/projected_object_fade.gd")
const GRID := preload("res://scripts/hd2d/solid_grid.gd")
var group_fade := FADE.new()
var anchor: Node3D
var _bounds: AABB
var _parts: Array[MeshInstance3D] = []
var _surfaces: Array[Surface] = [] # Retain adapters; Callable receivers are weak.
var _trees: Dictionary[MeshInstance3D, TriangleMesh] = {}
var _grids: Dictionary[MeshInstance3D, GRID] = {}


func setup(owner: Node3D, translucent: Shader) -> void:
	anchor = owner
	for child in owner.get_children():
		var part := child as MeshInstance3D
		if not part or not part.mesh or not part.material_override is ShaderMaterial \
				or part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		var local := part.transform * part.get_aabb()
		_bounds = local if _parts.is_empty() else _bounds.merge(local)
		_parts.append(part)
		if part.mesh.has_meta("solid_cells"):
			_grids[part] = GRID.new(part.mesh)
		var surface := Surface.new()
		surface.part = part
		surface.original = part.material_override
		surface.variant = translucent
		_surfaces.append(surface)
		group_fade.register_piece(part, surface.apply)


func has_voxels() -> bool:
	return not _grids.is_empty()


func overlaps_sight(volume: AABB) -> bool:
	return is_instance_valid(anchor) and volume.intersects(anchor.global_transform * _bounds)


func blocks(eye: Vector3, samples: Array[Vector3]) -> bool:
	if not is_instance_valid(anchor) or not anchor.is_visible_in_tree():
		return false
	var inverse := anchor.global_transform.affine_inverse()
	var start := inverse * eye
	for sample in samples:
		var end := inverse * sample
		if _bounds.intersects_segment(start, end) == null:
			continue
		for part in _parts:
			if not is_instance_valid(part) or not part.visible:
				continue
			var transform := part.transform.affine_inverse()
			var a := transform * start
			var b := transform * end
			var entry: Variant = part.get_aabb().intersects_segment(a, b)
			if entry == null:
				continue
			if _grids.has(part):
				if _grids[part].blocks(entry, b):
					return true
				continue
			if not _trees.has(part):
				_trees[part] = part.mesh.generate_triangle_mesh()
			var tree := _trees[part]
			if tree and not tree.intersect_segment(a, b).is_empty():
				return true
	return false


class Surface extends RefCounted:
	var part: MeshInstance3D
	var original: ShaderMaterial
	var variant: Shader
	var faded: ShaderMaterial
	var shadow: MeshInstance3D
	var casting: GeometryInstance3D.ShadowCastingSetting

	func apply(opacity: float) -> void:
		if opacity >= 1.0:
			if faded:
				part.material_override = original
				if shadow:
					shadow.hide()
					part.cast_shadow = casting
			return
		if not faded:
			faded = ShaderMaterial.new()
			faded.shader = variant
			for entry in original.shader.get_shader_uniform_list():
				var value: Variant = original.get_shader_parameter(entry.name)
				if value != null:
					faded.set_shader_parameter(entry.name, value)
			casting = part.cast_shadow
			if casting != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				shadow = MeshInstance3D.new()
				shadow.name = "StableShadow"
				shadow.mesh = part.mesh
				shadow.layers = part.layers
				shadow.material_override = original
				shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				part.add_child(shadow)
		if shadow:
			shadow.show()
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.material_override = faded
		faded.set_shader_parameter("card_opacity", opacity)
