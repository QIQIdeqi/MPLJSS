extends Node3D

const SPEED := 26.0 # Degrees per second.
const RADIUS := .428544601
const DRUM_DEPTH := .28314554
const WALL_CLEARANCE := 0.085

var rotor := Node3D.new()
var axle := Node3D.new()
var rim_radius := 0.0
var inner_rim_z := 0.0
var outer_rim_z := 0.0
var support_z := 0.0


static func measure(ratio: float, inlet_depth: float) -> Dictionary:
	var radius := RADIUS * ratio
	var depth := DRUM_DEPTH * ratio
	var outer := maxf(inlet_depth + .035, WALL_CLEARANCE + depth)
	return {"radius": radius, "inner": outer - depth, "outer": outer, "support": outer + .064,
			"rotor_scale": Vector3(radius / .4272, radius / .4272, depth / .267)}


func build(section: Dictionary) -> void:
	rim_radius = section.radius
	outer_rim_z = section.outer
	inner_rim_z = section.inner
	support_z = section.support

	# The mill places this wheel in a wall-authored basis: +Z outward from the
	# stonework, +Y vertical. Only the drum rotates around the axle.
	axle.name = "AxlePlane"
	add_child(axle)
	axle.position.z = outer_rim_z
	rotor.name = "Rotor"
	axle.add_child(rotor)

func _process(delta: float) -> void:
	rotor.rotate_z(-deg_to_rad(SPEED) * delta)

func blocks(eye: Vector3, target: Vector3) -> bool:
	var start := to_local(eye)
	var end := to_local(target)
	for rim in [inner_rim_z, outer_rim_z]:
		var intersection: Variant = Plane(Vector3.BACK, rim).intersects_segment(start, end)
		if intersection != null:
			var p: Vector3 = intersection
			if Vector2(p.x, p.y).length_squared() <= rim_radius * rim_radius:
				return true
	return false
