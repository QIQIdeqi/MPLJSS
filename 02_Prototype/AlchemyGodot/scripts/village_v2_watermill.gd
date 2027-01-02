extends Node3D
## The axle comes out of the stone wall at local z=0. Use the original
## survey in metres, independent of the camera or texture dimensions.
const VOX := preload("res://scripts/hd2d/voxel.gd")
const CRESTS := preload("res://scripts/hd2d/village/door_crests.gd")
const WHEEL := preload("res://scripts/village_v2_waterwheel.gd")
const TAILRACE_INLET := Vector3(-7.22, .134, 3.14)
const FRONT := Vector3(-.061220657, 0, .03)
const REAR := Vector3(.857089202, 0, -.71)
const SURVEY_HEIGHT := 1.63

var assembly: Dictionary
var wheel: WHEEL
var wheel_bearing_center: Vector3
var plant: MeshInstance3D
var support: MeshInstance3D
var rotor: MeshInstance3D
var crest: MeshInstance3D
var unit: Node3D


static func wheel_frame(height: float, inlet: Vector3, on_river: bool) -> Transform3D:
	var ratio := height / SURVEY_HEIGHT
	var start := Vector3(FRONT.x * ratio, 0, FRONT.z)
	var end := Vector3(REAR.x * ratio, 0, REAR.z)
	var along := start.direction_to(end)
	var axle := along.cross(Vector3.UP).normalized()
	if on_river:
		inlet = start + along * .54 + axle * .39
		inlet.y = -.177
	var offset := clampf((inlet - start).dot(along), .13, start.distance_to(end) - .13)
	var bearing := start + along * offset
	bearing.y = inlet.y + WHEEL.RADIUS * ratio - .032
	return Transform3D(Basis(along, Vector3.UP, axle), bearing)


static func house_frame(drive: Transform3D) -> Transform3D:
	var bearing := drive.origin
	return Transform3D(drive.basis, Vector3(bearing.x, 0, bearing.z) - drive.basis.x * .25)


## The playable rig, static layout handles and story map share the same
## templates. The rim's footprint stays on the axle as the blades turn.
static func survey(height: float, inlet: Vector3, on_river: bool) -> Dictionary:
	var joint := wheel_frame(height, inlet, on_river)
	var depth := .39 if on_river else (inlet - joint.origin).dot(joint.basis.z)
	var section := WHEEL.measure(height / SURVEY_HEIGHT, depth)
	var support_frame := joint.scaled_local(Vector3(1, 1, float(section.support) / .40))
	var rim := joint.translated_local(Vector3.BACK * float(section.outer)).scaled_local(section.rotor_scale)
	return {"joint": joint, "section": section, "house": house_frame(joint),
			"support": support_frame, "rim": rim}


func build_mill(layout: Node3D, height: float) -> void:
	var frame: Transform3D = layout.host.chain_xform(self)
	var inlet := frame.affine_inverse() * TAILRACE_INLET
	var on_river: bool = layout.layout.has("height_bands")
	wheel = WHEEL.new()
	wheel.name = "Waterwheel"
	add_child(wheel)
	assembly = survey(height, inlet, on_river)
	wheel.transform = assembly.joint
	wheel_bearing_center = wheel.position
	wheel.build(assembly.section)


## Attach render resources on the main thread only. The fixed axle and the
## rotating cage each use their own local transform and never share a pivot.
func mount(root: Node3D) -> void:
	plant = VOX.create("village/mill")
	plant.transform = assembly.house
	root.add_child(plant)
	crest = CRESTS.hang(plant)
	support = VOX.create("village/mill_mount")
	support.transform = assembly.support
	root.add_child(support)
	unit = Node3D.new()
	unit.name = "WheelCarpentry"
	wheel.rotor.add_child(unit)
	rotor = VOX.create("village/rotor")
	rotor.scale = assembly.section.rotor_scale
	unit.add_child(rotor)
