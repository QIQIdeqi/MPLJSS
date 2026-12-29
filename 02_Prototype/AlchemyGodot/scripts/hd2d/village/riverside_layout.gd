extends RefCounted
## The prefetch worker builds these footprints and paths before the village is mounted.
## Loading models, lights and shaders is deferred to bind_outdoor().

const FULL := preload("res://scripts/village_v2_full_layout.gd")
const LOOKOUT := Vector3(10.219, 0.7, 1.1765)
const DECK_Y := 0.125
const SPRING := Vector3(-11.8491, 1.73, -10.4902)
const PRACTICE := Rect2(8.8,-7.15,4.8,2.60)
const TARGETS := [Vector3(9.6594, 1.4662, -7.1569), Vector3(11.1679, 1.4662, -7.1569), Vector3(12.7007, 1.4662, -7.1569)]

var full: FULL
var district: Node3D
var pieces: Array[Node3D] = []
var targets: Array[Node3D] = []


func build(layout: FULL) -> void:
	full = layout
	district = full.host._group(full, "Riverside", Vector3.ZERO)
	for row: Dictionary in full.layout.props:
		var at:=FULL.vec(row.at)
		var model:=str(row.model).trim_prefix("greyford/")
		var owner:=_place(model,at,Vector2(row.foot[0],row.foot[1]),row.yaw,row.scale)
		if row.has("span"):owner.set_meta("model_span", FULL.vec(row.span))
		if row.has("crest"):
			owner.set_meta("crest", row.crest)
		if model.begins_with("straw_"):targets.append(owner)


func _place(model: String, at: Vector3, footprint := Vector2.ZERO, yaw := 0.0, size := 1.0) -> Node3D:
	var group: Node3D = full.host._group(district, model.get_file().to_pascal_case(), at)
	group.rotation_degrees.y = yaw
	group.set_meta(&"design", model)
	group.set_meta(&"model_scale", size)
	if footprint != Vector2.ZERO:
		_solid(group, Vector2.ZERO, footprint * size)
	pieces.append(group)
	return group


func _solid(owner: Node3D, center: Vector2, span: Vector2) -> void:
	full.host._solid(owner, "Footprint", Vector3(center.x,0.23,center.y), Vector3(span.x,0.46,span.y))
