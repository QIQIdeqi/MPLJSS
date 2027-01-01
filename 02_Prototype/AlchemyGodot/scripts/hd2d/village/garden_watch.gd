extends RefCounted
## One silent reaction per visit. Use the actual voxel faces of the scarecrow;
## its pole, collision, materials and the shared model on disk are not animated.
const REACH := .85
var body: MeshInstance3D
var head: MeshInstance3D
var hat: MeshInstance3D
var reacted := false
var _neck: Vector3
var _brim: Vector3


func mount(model: MeshInstance3D) -> void:
	# tools/hd2d/village.py bakes the scarf seam at row 23, hat at 29.
	# Split the index buffer before occlusion is registered: all three parts
	# still fade together, with the original palette, snow, normals and shadows.
	var source := model.mesh
	var cell := float(source.get_meta("grid_unit"))
	var data := source.surface_get_arrays(0)
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var groups := [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
	for i in range(0, index.size(), 3):
		var y := (vertices[index[i]].y + vertices[index[i+1]].y + vertices[index[i+2]].y) / (3.0 * cell)
		var part := 0 if y <= 23.01 else 1 if y < 28.99 else 2
		groups[part].append_array(index.slice(i, i + 3))
	body = model
	head = _piece("WatchHead")
	hat = _piece("WatchHat")
	_neck = Vector3(.5, 23, .5) * cell
	_brim = Vector3(.5, 29, .5) * cell
	for piece: MeshInstance3D in [body, head, hat]:
		data[Mesh.ARRAY_INDEX] = groups.pop_front()
		var skin := ArrayMesh.new()
		skin.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data, [], {},
				Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		piece.mesh = skin


func _piece(label: String) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.name = label
	piece.transform = body.transform
	piece.material_override = body.material_override
	body.get_parent().add_child(piece)
	return piece


func near(point: Vector3) -> bool:
	return is_instance_valid(body) and body.global_position.distance_squared_to(point) <= REACH * REACH


func peek(point: Vector3) -> void:
	reacted = true
	var local := body.to_local(point)
	var yaw := clampf(atan2(local.x, maxf(.12, local.z)), -.46, .46)
	var motion := body.create_tween()
	motion.tween_method(_pose.bind(yaw), 0.0, 2.35, 2.35)


func _pose(t: float, yaw: float) -> void:
	# Follow the last flying vegetable, then discover the empty patch. The
	# hat slips a beat later and stays slightly crooked after the wobble.
	var glance := smoothstep(.13, .40, t)
	var bow := smoothstep(.54, .87, t)
	var settle := smoothstep(1.62, 2.35, t)
	var pitch := -.19 * glance + .91 * bow - .55 * settle
	var tilt := .47 * smoothstep(.75, 1.0, t) - .26 * smoothstep(1.0, 1.19, t) + .11 * smoothstep(1.19, 1.37, t)
	var look := Basis(Vector3.UP, yaw * (glance - .7 * settle)) * Basis(Vector3.RIGHT, pitch)
	var slip := Basis(Vector3.BACK, tilt)
	head.transform = body.transform * Transform3D(look, _neck - look * _neck - Vector3.UP * .03 * bow)
	hat.transform = head.transform * Transform3D(slip, _brim - slip * _brim)
