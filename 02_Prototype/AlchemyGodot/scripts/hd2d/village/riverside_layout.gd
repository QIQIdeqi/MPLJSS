extends RefCounted
## The worker only records poses and authored pass-through exceptions.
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

static func blocks(row: Dictionary) -> bool:
	# Older saved editor surveys used a zero-width foot for decorations.
	if row.has("solid"):
		return bool(row.solid)
	if row.has("foot"):
		return float(row.foot[0]) > 0 and float(row.foot[1]) > 0
	return true


func build(layout: FULL) -> void:
	full = layout
	district = full.host._group(full, "Riverside", Vector3.ZERO)
	for row: Dictionary in full.layout.props:
		var model := str(row.model).trim_prefix("greyford/")
		var owner: Node3D = full.host._group(district, model.get_file().to_pascal_case(), FULL.vec(row.at))
		owner.rotation_degrees.y = float(row.get("yaw", 0.0))
		owner.set_meta(&"design", model)
		owner.set_meta(&"model_scale", float(row.get("scale", 1.0)))
		owner.set_meta(&"survey", row)
		if row.has("crest"):
			owner.set_meta("crest", row.crest)
		if model.begins_with("straw_"):
			targets.append(owner)
		pieces.append(owner)


## Retain the surveyed centre when a designer fits a model to an explicit
## span. The story map and both cameras use exactly this local transform.
static func fit(row: Dictionary, box: AABB) -> Transform3D:
	var size := Vector3.ONE * float(row.get("scale", 1.0))
	var origin := Vector3.ZERO
	if row.has("span"):
		size = Vector3(row.span[0], row.span[1], row.span[2]) / box.size.max(Vector3.ONE * .0001)
		origin = -Vector3(box.get_center().x, box.position.y, box.get_center().z) * size
	origin.y += float(row.get("model_y_offset", 0.0))
	return Transform3D(Basis.from_scale(size), origin)
