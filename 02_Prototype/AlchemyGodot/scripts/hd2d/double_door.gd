extends RefCounted
## Both styles share the same solid leaves. A barn slides on a lintel rail.
## A trail entrance swings away from the path about two fixed pivots.
const FOOT := preload("res://scripts/hd2d/model_footprint.gd")
const TIMBER := preload("res://scripts/hd2d/timber.gd")
const WING := 0.9
const HEIGHT := 1.5
const THICKNESS := 0.092
const BRASS := Color("#d3974c")
const IRON := Color("#393344")
const HEART := Color("#57323a")
const OAK := [Color("#874438"), Color("#9c5841"), Color("#764039"), Color("#854737")]
var leaves: Array[MeshInstance3D] = []
var fraction := -1.0
var _sliding := false
var _width: float
var _scale: Vector3
var _shapes: Array[CollisionShape2D] = []
var _pixels: float


func build(width: float, height: float, sliding := false) -> void:
	_width = width * 0.5
	_scale = Vector3(_width / WING, height / HEIGHT, minf(1.0, height / HEIGHT))
	_sliding = sliding
	seek(0.0)


func mount(root: Node3D) -> void:
	leaves.clear()
	if _sliding:
		var frame := TIMBER.piece(root, &"GranaryTrack", _track)
		frame.scale = Vector3(_scale.x, _scale.y, 1.0)
	for i in 2:
		var leaf := TIMBER.piece(root, &"WestLeaf" if i == 0 else &"EastLeaf",
				_planks.bind(-1.0 if i == 0 else 1.0))
		leaf.transform = _pose(i)
		leaves.append(leaf)


## The owning gameplay body sits at the threshold, in map pixels. Both
## leaves stay solid at full travel. The HD view can be mounted later.
func bind_body(body: StaticBody2D, pixels_per_metre: float) -> void:
	_pixels = pixels_per_metre
	for i in 2:
		var shape := FOOT.add_part(body, _bounds(i), FOOT.planar(_pose(i), _pixels))
		shape.name = "WestLeaf" if i == 0 else "EastLeaf"
		_shapes.append(shape)


func seek(amount: float) -> void:
	var t := clampf(amount, 0.0, 1.0)
	if fraction == t:
		return
	fraction = t
	for i in 2:
		var pose := _pose(i)
		if i < leaves.size() and is_instance_valid(leaves[i]):
			leaves[i].transform = pose
		if i < _shapes.size() and is_instance_valid(_shapes[i]):
			FOOT.move_box(_shapes[i], _bounds(i), FOOT.planar(pose, _pixels))


func _bounds(index: int) -> Rect2:
	return Rect2(0.0 if index == 0 else -WING, -THICKNESS * .5, WING, THICKNESS)


func _pose(index: int) -> Transform3D:
	# Local origin is the outer edge. A +Y rotation sweeps the left leaf
	# (+X from the hinge pin) into -Z, away from the approaching player.
	var side := -1.0 if index == 0 else 1.0
	var x := side * _width * (1.0 + 1.022 * fraction if _sliding else 1.0)
	var yaw := 0.0 if _sliding else -side * fraction * PI * 0.5
	return Transform3D(Basis(Vector3.UP, yaw).scaled_local(_scale), Vector3(x, 0, 0))


static func _planks(st: SurfaceTool, side: float) -> void:
	# Coordinates face +Z. Keep a small seam at the meeting stiles.
	for i in 6:
		var x := -side * (i + 0.5) * 0.15
		TIMBER.box(st, Vector3(x, .75, 0), Vector3(.147, 1.49, THICKNESS), OAK[i % 4])
		TIMBER.box(st, Vector3(x - side * .063, .75, .047), Vector3(.009, 1.31, .009), HEART)
	for y: float in [.087, 1.415]:
		TIMBER.box(st, Vector3(-side * .45, y, .056), Vector3(.89, .123, .048), HEART)
		TIMBER.box(st, Vector3(-side * .45, y + .048, .081), Vector3(.88, .017, .014), OAK[1])
	for dir: float in [-1.0, 1.0]:
		TIMBER.box(st, Vector3(-side * .45, .75, .053 + .006 * dir),
				Vector3(.084, 1.42, .038), OAK[2] if dir < 0 else OAK[1], dir * .55)
	for y: float in [.24, 1.26]:
		TIMBER.box(st, Vector3(-side * .153, y, .089), Vector3(.31, .061, .029), IRON, 0, Vector3.UP, true)
		TIMBER.box(st, Vector3(0, y, .065), Vector3(.054, .134, .082), BRASS, 0, Vector3.UP, true)
		for pin: float in [.065, .247]:
			TIMBER.box(st, Vector3(-side * pin, y, .11), Vector3(.026, .026, .024), BRASS, 0, Vector3.UP, true)
	var latch := Vector3(-side * .799, .745, .071)
	TIMBER.box(st, latch, Vector3(.093, .113, .042), IRON, PI * .25, Vector3.BACK, true)
	TIMBER.box(st, latch + Vector3.BACK * .034, Vector3(.04, .04, .081), BRASS, 0, Vector3.UP, true)
	for i in 8:
		var a := TAU * i / 8.0
		var at := latch + Vector3(cos(a) * .051, sin(a) * .051 - .046, .075)
		TIMBER.box(st, at, Vector3(.018, .044, .02), BRASS, a, Vector3.BACK, true)


static func _track(st: SurfaceTool) -> void:
	# A recessed dark lining masks the fixed relief on the baked facade.
	# The two moving panels run in front of the recess, below the eye emblem.
	TIMBER.box(st, Vector3(0, .75, -.089), Vector3(1.89, 1.53, .044), Color("#211b30"))
	TIMBER.box(st, Vector3(0, .021, -.019), Vector3(1.86, .04, .18), HEART)
	TIMBER.box(st, Vector3(0, 1.55, .024), Vector3(3.73, .093, .12), IRON, 0, Vector3.UP, true)
	for side: float in [-1.0, 1.0]:
		TIMBER.box(st, Vector3(side * .973, .77, -.088), Vector3(.118, 1.53, .065), HEART)
		for i in 3:
			TIMBER.box(st, Vector3(side * (.62 + .58 * i), 1.55, .099),
					Vector3(.052, .057, .045), BRASS, 0, Vector3.UP, true)
