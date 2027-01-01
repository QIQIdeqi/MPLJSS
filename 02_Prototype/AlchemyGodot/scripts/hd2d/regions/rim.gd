extends RefCounted
## In the three finite expeditions, the generator owns the floor. Move a
## landmark as a unit onto the nearest sealed shoulder, including its lights.
## Never cut new holes in a saved route or create an extra collision world.
const FOOT := preload("res://scripts/hd2d/model_footprint.gd")
const DIRECTIONS := [Vector2.UP, Vector2(-1, -1), Vector2(1, -1),
		Vector2.LEFT, Vector2.RIGHT, Vector2(-1, 1), Vector2(1, 1), Vector2.DOWN]


static func _collect(node: Node3D, parent: Transform3D, pixels: float, out: Array[Rect2]) -> void:
	var pose := parent * node.transform
	if node is MeshInstance3D:
		var mesh := node as MeshInstance3D
		if mesh.has_meta(&"voxel_id"):
			var plane := FOOT.planar(pose, pixels)
			for box: Rect2 in FOOT.profile(String(mesh.get_meta(&"voxel_id")), mesh.mesh):
				out.append(plane * box)
		else:
			# Procedural stones can have world coordinates baked into vertices.
			# Include their low courses but leave suspended lintels and roofs out.
			var bounds: AABB = pose * mesh.get_aabb()
			if bounds.position.y <= .28 and bounds.size.y > .01:
				out.append(Rect2(Vector2(bounds.position.x, bounds.position.z) * pixels,
						Vector2(bounds.size.x, bounds.size.z) * pixels))
		return # Never count shadow shells.
	for child in node.get_children():
		if child is Node3D:
			_collect(child, pose, pixels, out)


static func parts(node: Node3D, unit: float) -> Array[Rect2]:
	var out: Array[Rect2] = []
	_collect(node, Transform3D.IDENTITY, 1.0 / unit, out)
	return out


static func _clear(boxes: Array[Rect2], shift: Vector2, overlaps: Callable) -> bool:
	for box in boxes:
		if overlaps.call(Rect2(box.position + shift, box.size)):
			return false
	return true


static func _shift(boxes: Array[Rect2], overlaps: Callable) -> Vector2:
	if _clear(boxes, Vector2.ZERO, overlaps):
		return Vector2.ZERO
	# Both layouts start at (0, 0). Even a densely connected room has a
	# finite upper bound on this search. Most pieces need just one or two steps.
	var north := 0.0
	for box in boxes:
		north = maxf(north, box.end.y)
	for radius in range(12, ceili(north) + 13, 12):
		for direction: Vector2 in DIRECTIONS:
			var shift := direction * float(radius)
			if _clear(boxes, shift, overlaps):
				return shift
	return Vector2.UP * (north + 1.0)


static func place(root: Node3D, first: int, unit: float, overlaps: Callable, end := -1) -> void:
	var stop := end if end >= 0 else root.get_child_count()
	var boxes: Array[Rect2] = []
	for i in range(first, stop):
		_collect(root.get_child(i) as Node3D, Transform3D.IDENTITY, 1.0 / unit, boxes)
	for i in boxes.size():
		boxes[i] = boxes[i].grow(1.0)
	var shift := _shift(boxes, overlaps)
	if shift == Vector2.ZERO:
		return
	var delta := Vector3(shift.x * unit, 0.0, shift.y * unit)
	for i in range(first, stop):
		var member := root.get_child(i) as Node3D
		member.position += delta
