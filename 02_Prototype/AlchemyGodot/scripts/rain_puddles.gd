extends Node3D

## surface_height(world XZ) returns the visible ground height, or NAN on
## bridges, water, buildings and other surfaces that cannot hold a puddle.
const CELL := 2.35
const RADIUS := 3
const POINTS := 24
const REFLECTED := 1 << 16
const MIRROR := Vector3(1, -1, 1)
const SHADER := preload("res://shaders/rain_puddle.gdshader")
const GrassField := preload("res://scripts/interactive_grass_field.gd")
const MASK_SIZE := 384

var wetness := 0.0
var reflection_quality := 1.0:
	set(value):
		reflection_quality = clampf(value,0.0,1.0)
		if is_instance_valid(_mirror_view) and reflection_quality == 0.0:
			_mirror_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_material.set_shader_parameter("reflection_enabled",_mirror_view != null and reflection_quality > 0.0)
var _clock := 0.0
var _storm := 0
var _seed := 0
var _camera: Camera3D
var _surface: Callable
var _center := Vector2i.MAX
var _cells: Dictionary[Vector2i, MeshInstance3D] = {}
var _material := ShaderMaterial.new()
var _mirror_view: SubViewport
var _mirror_camera: Camera3D
var _previous_step := Vector3(0, 0, -100)
var _grass_mask: ImageTexture
var _mask_bounds := Rect2()

func setup(camera: Camera3D, surface_height: Callable, seed_value: int) -> void:
	_camera = camera
	_surface = surface_height
	_seed = seed_value
	_material.shader = SHADER
	_material.render_priority = -2
	if DisplayServer.get_name() == "headless":
		return
	_mirror_view = SubViewport.new()
	_mirror_view.name = "PuddleReflection"
	_mirror_view.world_3d = camera.get_world_3d()
	_mirror_view.gui_disable_input = true
	_mirror_view.canvas_cull_mask = 0
	_mirror_view.positional_shadow_atlas_size = 0
	_mirror_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_mirror_view)
	_mirror_camera = Camera3D.new()
	# Layer 2 is the combat avatar's dedicated lighting layer.
	_mirror_camera.cull_mask = REFLECTED | 2
	_mirror_camera.current = true
	_mirror_view.add_child(_mirror_camera)
	_material.set_shader_parameter("scene_reflection", _mirror_view.get_texture())
	_material.set_shader_parameter("reflection_enabled", reflection_quality > 0.0)
	var rig := camera.get_parent()
	for node in rig.find_children("*", "VisualInstance3D", true, false):
		_mark_reflector(node)
	get_tree().node_added.connect(_mark_reflector)

func _mark_reflector(node: Node) -> void:
	if not node is VisualInstance3D or not is_instance_valid(_camera) or not _camera.get_parent().is_ancestor_of(node) or is_ancestor_of(node):
		return
	if node is Light3D:
		node.layers |= REFLECTED
	elif node is GeometryInstance3D and node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
		# Most scenery and actors are cutout sprites. Include upright solid
		# building parts too. Flat roads/soil would hide the mirrored scene.
		if node is Sprite3D or node.has_meta("projected_world_card") or (node is MeshInstance3D and node.mesh
				and not node.mesh is QuadMesh and (node.global_transform * node.get_aabb()).size.y > 0.18):
			node.layers |= REFLECTED

func update_weather(feet: Vector3, rain: float, delta: float) -> void:
	if not _surface.is_valid():
		return
	_clock += delta
	var was_dry := wetness <= 0.0
	wetness = move_toward(wetness, clampf(rain, 0.0, 1.0), delta * (0.16 if rain > wetness else 0.066))
	if wetness <= 0.0:
		if not was_dry:
			_clear_cells()
		return
	if was_dry:
		_storm += 1
	var center := Vector2i((Vector2(feet.x, feet.z) / CELL).floor())
	if center != _center:
		_center = center
		_update_cells()
	var scale_xz := _spread()
	for patch: MeshInstance3D in _cells.values():
		if patch:
			patch.scale = Vector3(scale_xz, 1.0, scale_xz)
	_material.set_shader_parameter("wetness", wetness)
	_material.set_shader_parameter("rain_amount", rain)
	_material.set_shader_parameter("clock", _clock)
	if _mirror_view and reflection_quality > 0.0:
		_update_reflection(feet)

func invalidate_layout(seed_value: int) -> void:
	if _seed != seed_value:
		_seed = seed_value
		_storm = 1 if wetness > 0.0 else 0
	_clear_cells()
	_previous_step = Vector3(0, 0, -100)
	_material.set_shader_parameter("latest_step", _previous_step)
	_material.set_shader_parameter("older_step", _previous_step)

func _clear_cells() -> void:
	for patch: MeshInstance3D in _cells.values():
		if patch:
			patch.hide()
			patch.queue_free()
	_cells.clear()
	_center = Vector2i.MAX
	_mask_bounds = Rect2()
	if _mirror_view:
		_mirror_view.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _update_cells() -> void:
	for cell in _cells.keys():
		if maxi(absi(cell.x - _center.x), absi(cell.y - _center.y)) > RADIUS:
			if _cells[cell] != null:
				_cells[cell].queue_free()
			_cells.erase(cell)
	for z in range(-RADIUS, RADIUS + 1):
		for x in range(-RADIUS, RADIUS + 1):
			var cell := _center + Vector2i(x,z)
			if not _cells.has(cell):
				_cells[cell] = _build_puddle(cell)
	_bake_grass_mask()

func apply_to_grass(field: GrassField) -> void:
	var spread := _spread() if wetness > 0.0 and _mask_bounds.has_area() else 0.0
	field.set_puddle_mask(_grass_mask, _mask_bounds, spread)

func _bake_grass_mask() -> void:
	# Store 1 at each pool's centre and 0 at its authored outline. Varying
	# water levels then need just a shader threshold until the cell set changes.
	var span := CELL * (2 * RADIUS + 2)
	_mask_bounds = Rect2((Vector2(_center) - Vector2.ONE * (RADIUS + 0.5)) * CELL, Vector2.ONE * span)
	var texels_per_meter := MASK_SIZE / span
	var pixels := PackedByteArray()
	pixels.resize(MASK_SIZE * MASK_SIZE)
	for patch: MeshInstance3D in _cells.values():
		if not patch:
			continue
		var foot := Vector2(patch.global_position.x, patch.global_position.z)
		var center := (foot - _mask_bounds.position) * texels_per_meter
		var polygon: PackedVector2Array = patch.get_meta(&"outline")
		for i in polygon.size():
			var a := polygon[i] * texels_per_meter
			var b := polygon[(i + 1) % polygon.size()] * texels_per_meter
			var inv_area := 1.0 / a.cross(b)
			var low := Vector2i((center + a.min(b).min(Vector2.ZERO)).floor()).max(Vector2i.ZERO)
			var high := Vector2i((center + a.max(b).max(Vector2.ZERO)).ceil()).min(Vector2i.ONE * MASK_SIZE)
			for y in range(low.y, high.y):
				for x in range(low.x, high.x):
					var p := Vector2(x + 0.5, y + 0.5) - center
					var wa := p.cross(b) * inv_area
					var wb := a.cross(p) * inv_area
					if wa >= 0.0 and wb >= 0.0 and wa + wb <= 1.0:
						var index := y * MASK_SIZE + x
						pixels[index] = maxi(pixels[index], roundi(255.0 * (1.0 - wa - wb)))
	var data := Image.create_from_data(MASK_SIZE, MASK_SIZE, false, Image.FORMAT_R8, pixels)
	if _grass_mask == null:
		_grass_mask = ImageTexture.create_from_image(data)
	else:
		_grass_mask.update(data)

func _build_puddle(cell: Vector2i) -> MeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector4i(cell.x, cell.y, _seed, _storm))
	if rng.randf() > 0.65:
		return null
	for attempt in 3:
		var at := (Vector2(cell) + Vector2(rng.randf_range(0.24, 0.76), rng.randf_range(0.24, 0.76))) * CELL
		var ground: float = _surface.call(at)
		if not is_finite(ground):
			continue
		var radii := Vector2(rng.randf_range(0.40, 0.78), rng.randf_range(0.24, 0.48))
		var orientation := rng.randf_range(0.0, PI)
		var phase := rng.randf_range(0.0, TAU)
		var polygon := PackedVector2Array()
		for i in POINTS:
			var angle := TAU * i / POINTS
			var curve := 0.91 + 0.12 * sin(3.0 * angle + phase) + 0.07 * cos(5.0 * angle - phase)
			var offset := (Vector2.from_angle(angle) * radii * curve).rotated(orientation)
			var edge_y: float = _surface.call(at + offset)
			if not is_finite(edge_y) or absf(edge_y - ground) > 0.018:
				break
			polygon.append(offset)
		if polygon.size() != POINTS:
			continue
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in POINTS:
			for idx: int in [-1, i, (i + 1) % POINTS]:
				var p := Vector2.ZERO if idx < 0 else polygon[idx]
				surface.set_uv(Vector2.ZERO if idx < 0 else Vector2.from_angle(TAU * idx / POINTS))
				surface.add_vertex(Vector3(p.x, 0, p.y))
		surface.index()
		var patch := MeshInstance3D.new()
		patch.name = "Puddle_%d_%d" % [cell.x, cell.y]
		patch.mesh = surface.commit()
		patch.material_override = _material
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		patch.set_meta(&"outline", polygon)
		add_child(patch)
		patch.global_position = Vector3(at.x, ground + 0.006, at.y)
		return patch
	return null

func _spread() -> float:
	return lerpf(0.08, 1.0, sqrt(wetness))

func contains_point(feet: Vector3) -> bool:
	if wetness < 0.08:
		return false
	# A long pool can extend over the edge of its generating cell.
	var at := Vector2(feet.x, feet.z)
	var cell := Vector2i((at / CELL).floor())
	for z in range(-1, 2):
		for x in range(-1, 2):
			var patch := _cells.get(cell + Vector2i(x, z)) as MeshInstance3D
			if patch == null or absf(feet.y - patch.global_position.y) > 0.15:
				continue
			var p := patch.to_local(feet)
			if Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), patch.get_meta(&"outline")):
				return true
	return false

func step_at(feet: Vector3) -> bool:
	if not contains_point(feet):
		return false
	_material.set_shader_parameter("older_step", _previous_step)
	_previous_step = Vector3(feet.x, feet.z, _clock)
	_material.set_shader_parameter("latest_step", _previous_step)
	return true

func _update_reflection(feet: Vector3) -> void:
	var main_size := _camera.get_viewport().get_visible_rect().size
	var size_px := Vector2i((main_size * reflection_quality * minf(0.375, 512.0 / maxf(1.0, main_size.x))).round()).max(Vector2i(2,2))
	if _mirror_view.size != size_px:
		_mirror_view.size = size_px
	# All pools near the actor share this capture. Choose the nearest wet
	# surface instead of following the actor's height on an adjacent bridge.
	var closest := INF
	var level := 0.0
	for patch: MeshInstance3D in _cells.values():
		if patch:
			var distance := feet.distance_squared_to(patch.global_position)
			if distance < closest:
				closest = distance
				level = patch.global_position.y
	if not is_finite(closest) or wetness < 0.015:
		_mirror_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	_mirror_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var main := _camera.get_camera_transform()
	_mirror_camera.global_transform = Transform3D(Basis(main.basis.x * MIRROR, -main.basis.y * MIRROR,
		main.basis.z * MIRROR), main.origin * MIRROR + Vector3.UP * 2.0 * level)
	_mirror_camera.projection = _camera.projection
	_mirror_camera.fov = _camera.fov
	_mirror_camera.size = _camera.size
	_mirror_camera.keep_aspect = _camera.keep_aspect
	_mirror_camera.near = _camera.near
	_mirror_camera.far = _camera.far
