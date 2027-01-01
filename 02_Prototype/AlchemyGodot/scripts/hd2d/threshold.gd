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
var _initial := true
var _checked_pose := -1.0


func build(source: Node2D, age: float, player_at: Vector2) -> void:
	name = "Threshold"
	add_to_group(&"hd_world_threshold")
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
	for node: CollisionShape2D in get_children():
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
		for part: CollisionShape2D in get_children():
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
