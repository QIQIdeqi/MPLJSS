@tool
extends MeshInstance3D
## Keep the surveyed foot (and its children) unrotated when the mesh has
## a local hinge, landing or different scale. Only the pose is serialized.
const SURVEY := preload("res://scripts/village_v2_full_layout.gd")
const HOUSE := preload("res://scripts/hd2d/village/landmarks.gd")
const MILL := preload("res://scripts/village_v2_watermill.gd")
const WOOD := preload("res://levels/village_preview.tres")

@export var source: ArrayMesh
@export var height := 0.
@export var width := 0.
@export var yaw := 0.


func _ready() -> void:
	if not source:
		return
	var size := source.get_aabb().size.max(Vector3.ONE * .0001)
	var stretch := Vector3.ONE * (height / size.y if height > 0. else 1.)
	if width > 0.:
		stretch.x = width / size.x
	var local := Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)).scaled_local(stretch), Vector3.ZERO)
	var batch := SurfaceTool.new()
	batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	if get_parent().name == &"Buildings":
		var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SURVEY.DATA))
		for row: Dictionary in plan.buildings:
			if String(row.id) != String(name):
				continue
			local = Transform3D(Basis(Vector3.UP, deg_to_rad(HOUSE.yaw(row))), HOUSE.anchor(row))
			if row.id == "Watermill":
				var inlet := global_transform.affine_inverse() * MILL.TAILRACE_INLET
				var joint := MILL.wheel_frame(float(row.height), inlet, false)
				var depth := maxf((inlet - joint.origin).dot(joint.basis.z) + .035,
						MILL.WHEEL.WALL_CLEARANCE + MILL.WHEEL.DRUM_DEPTH)
				var bracket := joint.scaled_local(Vector3(1, 1, (depth + .064) / .4))
				var wheel := joint.translated_local(Vector3.BACK * depth)
				wheel = wheel.scaled_local(Vector3(MILL.WHEEL.RADIUS / .4272, MILL.WHEEL.RADIUS / .4272,
						MILL.WHEEL.DRUM_DEPTH / .267))
				batch.append_from(preload("res://art/hd2d/models/village/mill_mount.res"), 0, bracket)
				batch.append_from(preload("res://art/hd2d/models/village/rotor.res"), 0, wheel)
				local = MILL.house_frame(joint)
			break
	if local.is_equal_approx(Transform3D.IDENTITY):
		mesh = source
	else:
		batch.append_from(source, 0, local)
		mesh = batch.commit()
	material_override = WOOD


func _validate_property(property: Dictionary) -> void:
	if property.name in [&"mesh", &"material_override"]:
		property.usage = PROPERTY_USAGE_NONE
