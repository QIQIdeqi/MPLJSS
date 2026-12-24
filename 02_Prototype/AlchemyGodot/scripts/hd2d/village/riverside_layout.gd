extends RefCounted
## The prefetch worker builds these footprints and paths before the village is mounted.
## Loading models, lights and shaders is deferred to bind_outdoor().

const FULL := preload("res://scripts/village_v2_full_layout.gd")
const LOOKOUT := Vector3(-12.04, 0, 2.34)
const DECK_Y := 0.125
const SPRING := Vector3(-14.99,0,-1.07)
const PRACTICE := Rect2(10.54, -2.08, 2.90, 2.14)
const TARGETS := [Vector3(10.92, 0, -2.24), Vector3(11.98, 0, -2.10), Vector3(13.04, 0, -2.24)]

var full: FULL
var district: Node3D
var pieces: Array[Node3D] = []
var targets: Array[Node3D] = []


func build(layout: FULL) -> void:
	full = layout
	district = full.host._group(full, "Riverside", Vector3.ZERO)
	_paths()
	_lookout()
	_square()
	_yard()
	_groves()


func _paths() -> void:
	_path("PierLane", [Vector2(-3.39,-1.32), Vector2(-3.05,-0.38), Vector2(-3.17,0.46),
			Vector2(-3.33,1.28), Vector2(-3.42,1.99)], 0.88)
	_path("LookoutLane", [Vector2(-10.59,2.34), Vector2(-9.97,2.27), Vector2(-9.25,2.33)], 0.97)
	_path("OrchardLane", [Vector2(-12.03,3.06), Vector2(-11.82,3.89), Vector2(-10.29,4.57),
			Vector2(-9.44,5.48), Vector2(-8.79,6.58), Vector2(-7.28,6.86), Vector2(-5.11,7.16),
			Vector2(-3.05,6.84), Vector2(-1.37,6.43), Vector2(-0.64,5.62), Vector2(-0.52,5.06)], 0.87)
	_path("MillLane", [Vector2(-9.43,2.44), Vector2(-9.86,3.52), Vector2(-10.00,4.53)], 0.74, 0.008)
	_path("BelfryLane", [Vector2(2.40,1.33), Vector2(2.26,0.41), Vector2(2.05,-0.65),
			Vector2(1.87,-1.59), Vector2(2.51,-1.91), Vector2(3.69,-1.51), Vector2(4.77,-0.90)], 0.97)
	_path("SmithLane", [Vector2(8.38,0.10), Vector2(9.86,-0.05), Vector2(10.8,-0.46),
			Vector2(11.91,-0.57)], 0.88)
	_path("DrillApproach", [Vector2(12.01,-0.10), Vector2(11.96,0.69), Vector2(11.55,1.18),
			Vector2(10.95,1.33)], 1.08, 0.008)
	# Round the end of the surveyed eastern road into a threshing circle.
	var apron := PackedVector2Array()
	for i in 14:
		var a := i * TAU / 14.0
		apron.append(Vector2(12.41,1.28) + Vector2.from_angle(a)*Vector2(1.08,0.82))
	_dirt("ThreshingCircle", apron, 0.009)
	_path("WeaversLane", [Vector2(8.08,0.42), Vector2(7.36,1.61), Vector2(7.16,2.43),
			Vector2(7.56,3.54), Vector2(8.14,4.39), Vector2(8.22,5.49), Vector2(7.41,6.24)], 0.76)
	var court := PackedVector2Array([Vector2(10.3,-2.85), Vector2(10.69,-3.32),
		Vector2(13.30,-3.29), Vector2(13.77,-2.80), Vector2(13.76,-0.39),
		Vector2(13.46,0.25), Vector2(12.36,0.77), Vector2(11.44,0.69), Vector2(10.49,0.23),
		Vector2(10.04,-0.59)])
	_dirt("TrainingSand", court, 0.014)


func _path(id: String, points: Array, width: float, y := 0.011) -> void:
	var path := PackedVector3Array()
	for p: Vector2 in points:
		path.append(Vector3(p.x,0,p.y))
	_dirt(id, full.ground_outline(full.ribbon(path, width)), y)


func _dirt(id: String, outline: PackedVector2Array, y: float) -> void:
	full.build_dirt_surface(outline, full.host._tiled_mat("tile_dirt_road.png", Vector3.ONE), y, id, id+"Edge")


func _place(model: String, at: Vector3, footprint := Vector2.ZERO, yaw := 0.0, size := 1.0) -> Node3D:
	var group: Node3D = full.host._group(district, model.to_pascal_case(), at)
	group.rotation_degrees.y = yaw
	group.set_meta(&"design", model)
	group.set_meta(&"model_scale", size)
	if footprint != Vector2.ZERO:
		_solid(group, Vector2.ZERO, footprint * size)
	pieces.append(group)
	return group


func _solid(owner: Node3D, center: Vector2, span: Vector2) -> void:
	full.host._solid(owner, "Footprint", Vector3(center.x,0.23,center.y), Vector3(span.x,0.46,span.y))


func _floor(owner: Node3D, id: String, center: Vector2, span: Vector2, y: float) -> void:
	var slab: StaticBody3D = full.host._solid(owner, id,
		Vector3(center.x, y*0.5, center.y), Vector3(span.x, y, span.y))
	slab.set_meta(&"timber_walk", true)


func _lookout() -> void:
	_place("spring", SPRING, Vector2(1.94,1.19))
	var base := _place("lookout", LOOKOUT)
	_floor(base, "ViewingDeck", Vector2.ZERO, Vector2(3.2,1.6), DECK_Y)
	_floor(base, "BridgeStep", Vector2(1.70,0), Vector2(0.2,0.6), 0.05)
	_floor(base, "OrchardStep", Vector2(0,0.90), Vector2(1.0,0.2), 0.05)
	var canopy := _place("wisteria", LOOKOUT + Vector3.UP*DECK_Y)
	_solid(canopy, Vector2(-1.33,0), Vector2(0.35,1.36))
	for side in [-1.0,1.0]:
		_solid(canopy, Vector2(-1.14,0.66*side), Vector2(0.78,0.12))
	# The two front openings align with the boardwalk steps. A waist-high rail
	# marks the water's edge without turning the landing into an enclosed room.
	for x in [-0.28,0.67]:
		_place("rail", LOOKOUT + Vector3(x,DECK_Y,-0.735), Vector2(0.97,0.105))
	_place("rail", LOOKOUT + Vector3(1.04,DECK_Y,0.735), Vector2(0.97,0.105))
	_place("mooring", LOOKOUT + Vector3(1.40,DECK_Y,-0.67), Vector2(0.24,0.24), 180)
	_place("falls_sign", Vector3(-10.29,0,2.96), Vector2(0.26,0.22), 20)
	_place("mooring", Vector3(-2.24,0.16,3.52), Vector2(0.21,0.21), 174, 0.82)


func _square() -> void:
	_place("terrace_pier", Vector3(-11.21,0,-1.49), Vector2(0.29,0.27), -3)
	_place("terrace_pier", Vector3(-8.55,0,-1.56), Vector2(0.29,0.27), 3)
	_place("bell_tower", Vector3(2.81,0,-2.69), Vector2(1.1,1.06), -12, 0.83)
	_place("herb_awning", Vector3(3.13,0,-0.53), Vector2(1.25,0.68), -20)
	_place("fruit_awning", Vector3(5.90,0,1.48), Vector2(1.25,0.68), -22,0.89)
	# Street bunting has no invisible wall across its span.
	var west := _place("garland", Vector3(-4.54,0,-1.27), Vector2.ZERO, 70)
	var east := _place("garland", Vector3(7.67,0,0.79), Vector2.ZERO, 75)
	for span in [west,east]:
		for side in [-1.0,1.0]:
			_solid(span, Vector2(1.40*side,0), Vector2(0.16,0.16))


func _yard() -> void:
	_place("yard_sign", Vector3(13.07,0,0.93), Vector2(0.26,0.22), -18)
	_place("stockade", Vector3(11.98,0,-3.03), Vector2(3.0,0.22))
	for i in TARGETS.size():
		var straw := _place("straw_captain" if i == 1 else "straw_guard", TARGETS[i],
			Vector2(0.39,0.32), 14.0*(1-i), 1.13 if i == 1 else 0.96)
		targets.append(straw)
	for side in [-1,1]:
		_place("red_standard", Vector3(11.98+side*1.48,0,-2.80), Vector2(0.24,0.24), -22*side)
		_place("blue_standard", Vector3(11.98+side*1.42,0,0.05), Vector2(0.24,0.24), 12*side, 0.86)
	_place("shield_rack", Vector3(10.48,0,-1.80), Vector2(0.78,0.29), 83)
	_place("hay", Vector3(13.56,0,-1.89), Vector2(0.80,0.31), -85)
	_place("rail", Vector3(13.60,0,-0.89), Vector2(0.98,0.11), 90)
	_place("rail", Vector3(10.95,0,0.13), Vector2(0.97,0.11), -10, 0.77)
	_place("rail", Vector3(13.05,0,0.13), Vector2(0.97,0.11), 10, 0.77)


func _groves() -> void:
	# Only the trunks are solid. Alternate bough heights to leave pockets of sky.
	for row in [
		["apricot",-12.78,-3.20,1.00], ["goldleaf",-8.19,-4.92,1.13],
		["apricot",-5.77,-3.65,0.90], ["goldleaf",-2.91,-2.76,0.96],
		["apricot",0.44,-3.22,1.24], ["goldleaf",4.15,-3.67,1.04],
		["apricot",7.49,-3.54,1.24], ["apple",9.71,-3.64,0.86],
		["goldleaf",13.31,-4.62,1.15], ["apricot",9.74,3.22,0.85],
		["apple",7.79,3.14,0.65], ["goldleaf",8.64,5.81,0.71],
		["apple",-11.55,4.94,0.72], ["apple",-13.41,5.58,0.82],
		["apple",-10.73,5.38,0.81], ["apple",-11.88,6.96,0.85],
		["apricot",-7.57,8.53,0.76], ["goldleaf",-3.07,8.61,0.78],
		["apple",1.85,7.60,0.81], ["apricot",3.64,8.38,0.96]]:
		_place(row[0], Vector3(row[1],0,row[2]), Vector2(0.21,0.21), pieces.size()*41.0,row[3])
	_place("fruit_cart", Vector3(-6.08,0,6.46), Vector2(0.84,0.48), -12)
	_place("fruit_cart", Vector3(6.88,0,1.22), Vector2(0.84,0.48), -4, 0.73)
	# Stack parallel to the old angled fences. Keep the side passages by
	# the corner house and the stone trough wider than a pair of feet.
	_place("hay", Vector3(-9.33,0,4.91), Vector2(0.84,0.36), -20.6, 0.89)
	_place("hay", Vector3(-2.92,0,5.44), Vector2(0.84,0.36), 33.92, 0.78)
