extends RefCounted
## Scoping, material reuse and occlusion updates for village and world chunks.
## Gameplay continues to use original placement and collision objects.

const MESH_GROUP := preload("res://scripts/projected_scenery/mesh_occluder.gd")
const BATTLE_CARD_TILT := deg_to_rad(-27.0)
const BATTLE_UP := Vector3(0.0, cos(BATTLE_CARD_TILT), sin(BATTLE_CARD_TILT))

var occluded_coverage := preload("res://scripts/projected_object_fade.gd").OCCLUDED_COVERAGE
var mesh_groups: Array[MESH_GROUP] = []


func register_mesh_group(anchor: Node3D, translucent: Shader) -> void:
	var group := MESH_GROUP.new()
	group.group_fade.occluded_coverage = occluded_coverage
	group.setup(anchor, translucent)
	mesh_groups.append(group)


func remove_scope(scope: Node) -> void:
	for i in range(mesh_groups.size() - 1, -1, -1):
		var anchor := mesh_groups[i].anchor
		if not is_instance_valid(anchor) or anchor == scope or scope.is_ancestor_of(anchor):
			mesh_groups.remove_at(i)


func update_battle(eye: Vector3, feet: Vector3, height: float, delta: float) -> void:
	_update_coverage(eye, feet, height, delta, BATTLE_UP)


func update(eye: Vector3, feet: Vector3, height: float, delta: float) -> void:
	_update_coverage(eye, feet, height, delta, Vector3.UP)


func _update_coverage(eye: Vector3, feet: Vector3, height: float, delta: float, actor_up: Vector3) -> void:
	if delta <= 0.0:
		return
	var samples: Array[Vector3] = [feet + Vector3.UP * height * 0.84,
		feet + Vector3(-0.12, height * 0.54, 0), feet + Vector3(0.12, height * 0.54, 0)]
	if not mesh_groups.is_empty():
		# Two successive crowns or a rail on a downhill approach can mask just
		# the skirt and feet. Check each solid independently, also below the
		# shoulders. Non-voxel details retain the shoulder rays.
		var solid: Array[Vector3]
		# At a low camera angle the tilted head projects above the vertical
		# probes. Keep the two shoulder rays and follow the actual card axis.
		if actor_up == Vector3.UP:
			solid = [samples[0], samples[1], samples[2], feet + Vector3.UP * height * 0.36,
				feet + Vector3.UP * height * 0.14, feet + Vector3.UP * height * 0.58]
		else:
			var rise := actor_up * height
			solid = [feet + rise * 0.89, samples[1], samples[2], feet + rise * 0.34,
				feet + rise * 0.15, feet + rise * 0.52, feet + rise * 0.73]
		# Every test segment lies inside this box. Reject distant scenery before
		# computing inverse transforms, but let recovering fades finish.
		var sight := AABB(eye, Vector3.ZERO)
		for point in solid:
			sight = sight.expand(point)
		sight = sight.grow(0.001)
		for group in mesh_groups:
			if not group.overlaps_sight(sight):
				if group.group_fade.coverage < 1.0:
					group.group_fade.update(false, delta)
				continue
			var blocked := group.blocks(eye, solid if group.has_voxels() else samples)
			group.group_fade.update(blocked, delta)
