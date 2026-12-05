extends "res://scripts/village_v2_faceted_landmark.gd"

# The four faces meet on the ridge, eaves and front corner picked on the 222×217
# painting. Reprojecting those shared edges keeps the painted silhouette in street
# view while giving the high view real depth between roof, doorway and wheel.
const CANVAS := Vector2(222, 217)
const FOOT_Y := 213.0
const PITCH := deg_to_rad(27.0)
const FRONT_RIDGE := Vector2(50, 44)
const BACK_RIDGE := Vector2(166, -2)
const LEFT_EAVE := Vector2(-2, 98)
const RIGHT_EAVE := Vector2(103, 101)
const FAR_EAVE := Vector2(223, 65)
const WHEEL_CENTER := Vector2(172, 155)

var pixel_size: float
var wheel: Node3D
var wheel_meshes: Array[Node]


func build_mill(layout: Node3D, height: float) -> void:
	pixel_size = height / FOOT_Y
	painted_face(layout, "FrontWall", [LEFT_EAVE, FRONT_RIDGE, RIGHT_EAVE,
		Vector2(103, 218), Vector2(-2, 218)], [-0.14, -0.06, 0.03, 0.03, -0.14], Vector3.BACK)
	painted_face(layout, "WheelWall", [RIGHT_EAVE, FAR_EAVE, Vector2(223, 218),
		Vector2(103, 218)], [0.03, -0.71, -0.71, 0.03], Vector3.RIGHT)
	painted_face(layout, "NearRoof", [FRONT_RIDGE, BACK_RIDGE, FAR_EAVE, RIGHT_EAVE],
		[-0.06, -0.80, -0.71, 0.03], Vector3.UP)
	# The illustration shows the near pitch. Project its tiles onto the rear
	# pitch too, so a higher camera can look over the ridge.
	painted_face(layout, "FarRoof", [LEFT_EAVE, FRONT_RIDGE, BACK_RIDGE, Vector2(114, 52)],
		[-0.14, -0.06, -0.80, -0.88], Vector3.UP,
		[RIGHT_EAVE, FRONT_RIDGE, BACK_RIDGE, FAR_EAVE])

	wheel = preload("res://scripts/village_v2_waterwheel.gd").new()
	wheel.name = "Waterwheel"
	add_child(wheel)
	wheel.position = from_pixel(WHEEL_CENTER, 0.055)
	wheel.rotation.x = -PITCH
	wheel.build(layout, pixel_size)
	wheel_meshes = wheel.find_children("*", "MeshInstance3D", true, false)


func from_pixel(pixel: Vector2, depth: float) -> Vector3:
	var screen_y := (FOOT_Y - pixel.y) * pixel_size
	return Vector3((pixel.x - CANVAS.x * 0.5) * pixel_size,
		screen_y / cos(PITCH) + depth * tan(PITCH), depth)


func painted_face(layout: Node3D, part: String, pixels: PackedVector2Array,
		depths: PackedFloat32Array, outward: Vector3, painted_pixels := PackedVector2Array()) -> void:
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	for i in pixels.size():
		vertices.append(from_pixel(pixels[i], depths[i]))
		# add_face normally samples the padded texture interior. These points
		# already address the source canvas, including its transparent margin.
		var source := pixels[i] if painted_pixels.is_empty() else painted_pixels[i]
		uv.append((source - Vector2(4.5, 4.5)) / (CANVAS - Vector2(9, 9)))
	var normal := (vertices[1] - vertices[0]).cross(vertices[2] - vertices[0]).normalized()
	if normal.dot(outward) < 0.0:
		normal = -normal
	add_face(vertices, range(vertices.size()), uv, normal, "mill_body_clean", layout)
	layers.back().node.name = part


func update_fade(eye: Vector3, feet: Vector3, dt: float) -> void:
	var blocked := false
	if global_position.distance_squared_to(feet) <= 25.0:
		var origin := to_local(eye)
		for rise in [0.67, 0.43]:
			var target: Vector3 = feet + Vector3.UP * rise
			for layer in layers:
				if hit(layer, origin, to_local(target)):
					blocked = true
					break
			if blocked or wheel_blocks(eye, target):
				blocked = true
				break
	var previous: float = layers[0].coverage
	for layer in layers:
		set_coverage(layer, 0.25 if blocked else 1.0, dt)
	var coverage: float = layers[0].coverage
	if coverage != previous:
		for mesh: MeshInstance3D in wheel_meshes:
			mesh.set_instance_shader_parameter("card_opacity", coverage)


func wheel_blocks(eye: Vector3, target: Vector3) -> bool:
	var intersection: Variant = Plane(Vector3.BACK, 0.0).intersects_segment(
		wheel.to_local(eye), wheel.to_local(target))
	if intersection == null:
		return false
	var p: Vector3 = intersection
	var radial := Vector2(p.x / (42.0 * pixel_size), p.y / (57.0 * pixel_size))
	return radial.length_squared() <= 1.0
