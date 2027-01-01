extends StaticBody2D
## Own the opening in the same stream scope as the event / Wilds gate.
## An outdoor excursion can be detached without freeing its simulation.
## The render tree is recreated at that exact pose on return.
const FOOT := preload("res://scripts/hd2d/model_footprint.gd")
const DOOR := preload("res://scripts/hd2d/double_door.gd")
const PROPS := preload("res://scripts/hd2d/regions/props.gd")
const FRAME := "regions/gate"
const SCALE := 1.46 / 1.77
const CENTER := Vector3(.015, 0, .015)
const PIXELS := 1.0 / PROPS.UNIT
var door := DOOR.new()
var projection := PROPS.PROJECTION.new()
var arch: Node3D
var _start_open := false
var _pending: Array[CollisionShape2D] = []
var _parts: Array[CollisionShape2D] = []
var _initial := true
var _elapsed := 0.0
var _checked_pose := -1.0


func build(source: Node2D, age: float, player_at: Vector2) -> void:
	name = "Threshold"
	var frame_pose := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * SCALE), -CENTER * SCALE)
	FOOT.mount(self, FRAME, null, frame_pose, PIXELS)
	door.build(.81 * SCALE, .96 * SCALE)
	door.bind_body(self, PIXELS)
	# The quest can resolve under the player. Never sweep a newly spawned
	# leaf through their feet or force them out of the interaction radius.
	var relative := player_at - source.position
	_start_open = Rect2(-51, -53, 102, 74).has_point(relative)
	seek(age)
	source.add_child(self)
	_parts.assign(get_children())
	for node in _parts:
		var extent: Rect2 = node.transform * node.shape.get_rect()
		if extent.grow(16.0).has_point(relative):
			node.disabled = true
	set_physics_process(true)


## Only the field's unpaused simulation advances a new entrance. Restored
## surfaces and already discovered chunks mount directly at the final pose.
func advance(delta: float) -> void:
	if door.fraction < 1.0:
		seek(_elapsed + delta)


func seek(age: float) -> void:
	_elapsed = age
	door.seek(1.0 if _start_open else smoothstep(.12, .94, age))
	if _checked_pose != door.fraction:
		set_physics_process(true)


func _physics_process(_delta: float) -> void:
	# Resolve spawn overlap per part, once. A player beside a pier doesn't
	# disable the other pier. Check both player (2) and enemy (4) layers.
	if _initial or _checked_pose != door.fraction:
		for part in _parts:
			if (_initial or part.name in [&"WestLeaf", &"EastLeaf"]) and not _pending.has(part):
				_pending.append(part)
		_initial = false
		_checked_pose = door.fraction
	if _pending.is_empty():
		return
	var query := PhysicsShapeQueryParameters2D.new()
	query.collision_mask = 2 | 4
	var space := get_world_2d().direct_space_state
	for i in range(_pending.size() - 1, -1, -1):
		var part := _pending[i]
		query.shape = part.shape
		query.transform = part.global_transform
		var overlap := not space.intersect_shape(query, 1).is_empty()
		if part.disabled != overlap:
			part.disabled = overlap
		if not overlap:
			_pending.remove_at(i)
	if _pending.is_empty():
		set_physics_process(false)


## The V5 walk mask is immutable and shared with prefetch. Sample the
## few moving parts only where that mask cannot prove a path is clear.
func touches_box(lo: Vector2, hi: Vector2) -> bool:
	var at: Vector2 = get_parent().position
	return lo.x < at.x + 62.0 and hi.x > at.x - 62.0 and lo.y < at.y + 16.0 and hi.y > at.y - 36.0


func blocks_feet(at: Vector2, radius: float) -> bool:
	var offset: Vector2 = at - get_parent().position
	if absf(offset.x) > 62.0 + radius or absf(offset.y) > 36.0 + radius:
		return false
	for part in _parts:
		if part.disabled:
			continue
		var local := part.transform.inverse() * offset
		var half := (part.shape as RectangleShape2D).size * .5
		if local.distance_squared_to(local.clamp(-half, half)) <= radius * radius:
			return true
	return false


func allows_sweep(a: Vector2, b: Vector2, radius: float) -> bool:
	var pad := Vector2.ONE * radius
	if not touches_box(a.min(b) - pad, a.max(b) + pad):
		return true
	# A disc swept against a box produces two bands and four round caps.
	# Test in the leaf's own coordinates, including at a diagonal hinge pose.
	# Even a near-tangent dash cannot jump over the outer tip between probes.
	var pivot: Vector2 = get_parent().position
	for part in _parts:
		if part.disabled:
			continue
		var inv := part.transform.inverse()
		var p := inv * (a - pivot)
		var q := inv * (b - pivot)
		var half := (part.shape as RectangleShape2D).size * .5
		if not clears_part(p, q, half, radius):
			return false
	return true


## Shared by moving leaves and the static stone arches on finite maps.
static func clears_part(p: Vector2, q: Vector2, half: Vector2, radius: float) -> bool:
	# An actor already brushing a jamb must be able to slide off the
	# extra navigation margin. The tangent plane is a supporting line
	# of this convex part, so the rest of this segment cannot re-enter.
	var outward := p - p.clamp(-half, half)
	if outward.length_squared() > 0.0 and outward.length_squared() <= radius * radius \
			and outward.dot(q - p) >= 0.0 and p != q:
		return true
	if _crosses(p, q, half + Vector2(radius, 0)) or _crosses(p, q, half + Vector2(0, radius)):
		return false
	if p == q:
		if p.distance_squared_to(p.clamp(-half, half)) <= radius * radius:
			return false
		return true
	for corner: Vector2 in [half, -half, Vector2(half.x, -half.y), Vector2(-half.x, half.y)]:
		var near := Geometry2D.get_closest_point_to_segment(corner, p, q)
		if corner.distance_squared_to(near) <= radius * radius:
			return false
	return true


static func _crosses(p: Vector2, q: Vector2, half: Vector2) -> bool:
	var enter := 0.0
	var leave := 1.0
	for axis in 2:
		var travel := q[axis] - p[axis]
		if is_zero_approx(travel):
			if absf(p[axis]) > half[axis]:
				return false
		else:
			var u := (-half[axis] - p[axis]) / travel
			var v := (half[axis] - p[axis]) / travel
			enter = maxf(enter, minf(u, v))
			leave = minf(leave, maxf(u, v))
			if enter > leave:
				return false
	return true


## Apply a short-lived obstacle only for the synchronous path query.
## Restore exactly these cells so other widths and unload remain independent.
func mark_route(finder: AStarGrid2D, space: RefCounted, radius: float, start: Vector2i,
		changed: Array[Vector2i]) -> void:
	var at: Vector2 = get_parent().position
	var reach := Vector2(62, 36) + Vector2.ONE * radius
	var lo: Vector2i = space.point_cell(at - reach)
	var hi: Vector2i = space.point_cell(at + reach)
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			var cell := Vector2i(x, y)
			if cell == start or not finder.region.has_point(cell) or finder.is_point_solid(cell):
				continue
			if blocks_feet(space.cell_center(cell), radius):
				finder.set_point_solid(cell, true)
				changed.append(cell)


func project(host: Node3D, at: Vector3) -> void:
	if not is_instance_valid(arch):
		arch = Node3D.new()
		arch.name = "BossThreshold"
		host.add_child(arch, true)
		var masonry := PROPS.VOX.create(FRAME)
		masonry.scale = Vector3.ONE * SCALE
		masonry.position = -CENTER * SCALE
		arch.add_child(masonry)
		door.mount(arch)
		projection.register_mesh_group(arch, PROPS.VOX.FADE)
	arch.position = at


func _exit_tree() -> void:
	if is_instance_valid(arch):
		projection.remove_scope(arch)
		arch.hide()
		arch.queue_free()
		arch = null
