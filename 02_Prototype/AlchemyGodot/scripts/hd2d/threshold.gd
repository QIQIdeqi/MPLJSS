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


func seek(age: float) -> void:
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
	var steps := maxi(1, ceili(a.distance_to(b) / 4.0))
	for i in range(1, steps + 1):
		if blocks_feet(a.lerp(b, float(i) / steps), radius):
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
