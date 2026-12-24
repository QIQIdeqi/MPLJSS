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
# Center of the existing tailrace inlet (MillForecourt/ WheelTailrace).
# The inlet is a fixed feature of this authored mill, not a camera-space anchor.
const TAILRACE_INLET := Vector3(-7.22, 0.134, 3.14)

var pixel_size: float
const WHEEL := preload("res://scripts/village_v2_waterwheel.gd")
var wheel: WHEEL
var wheel_bearing_center: Vector3
var wheel_axle_direction: Vector3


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

	# Take the real side-wall direction from the same seam coordinates the
	# painted faces use. The axle must be horizontal and perpendicular to it.
	var front_corner := from_pixel(Vector2(103, 218), 0.03)
	var rear_corner := from_pixel(Vector2(223, 218), -0.71)
	var along := Vector3(rear_corner.x - front_corner.x, 0.0, rear_corner.z - front_corner.z).normalized()
	wheel_axle_direction = along.cross(Vector3.UP).normalized()
	var xf: Transform3D=layout.host.chain_xform(self)
	var inlet: Vector3 = xf.affine_inverse() * TAILRACE_INLET
	if layout.layout.has("height_bands"):
		# The moved mill faces the river. Feed the drum on its actual outer wall,
		# not from a coordinate on the archived illustration's old river.
		inlet = front_corner + along * .54 + wheel_axle_direction * .39
		inlet.y=-.177
	var distance_along := clampf((inlet - front_corner).dot(along), 0.13,
			Vector2(front_corner.x, front_corner.z).distance_to(Vector2(rear_corner.x, rear_corner.z)) - 0.13)
	wheel_bearing_center = front_corner + along * distance_along
	wheel_bearing_center.y = inlet.y + WHEEL.RADIUS_PX * pixel_size - 0.032
	# Fit the outer part of the drum across the inlet and leave an axle sleeve
	# between the stone wall and the inner rim.
	var inlet_depth := (inlet - wheel_bearing_center).dot(wheel_axle_direction)
	wheel = WHEEL.new()
	wheel.name = "Waterwheel"
	add_child(wheel)
	wheel.transform = Transform3D(Basis(along, Vector3.UP, wheel_axle_direction), wheel_bearing_center)
	wheel.build(layout, pixel_size, inlet_depth, inlet.y - wheel_bearing_center.y)
	for piece: MeshInstance3D in wheel.find_children("*", "MeshInstance3D", true, false):
		object_fade.register_piece(piece)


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


func extra_occluder_blocks(eye: Vector3, target: Vector3) -> bool:
	return wheel.blocks(eye, target)
