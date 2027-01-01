extends RefCounted
## Per-visit garden. Animate the same voxel instance the player saw in the bed;
## picking never changes the shared mesh, inventory, story or following visit.
const MAP := preload("res://scripts/village_v2_gameplay_runtime.gd")
const REACH := 62.0
const ACTIONS := {
	"village/carrot_top":"拔胡萝卜", "village/cabbage":"拔包菜",
	"village/lettuce":"拔生菜", "village/herb":"拔香草",
	"village/sprout":"拔菜苗", "village/staked_tomato":"拔番茄",
}

class Crop:
	var model: String
	var batch: MultiMesh
	var slot: int
	var pose: Transform3D
	var origin: Vector3
	var picked := false

var crops: Array[Crop] = []
var watch := preload("res://scripts/hd2d/village/garden_watch.gd").new()


func register_batch(model: String, group: MultiMeshInstance3D, poses: Array) -> void:
	if not ACTIONS.has(model):
		return
	# Use submitted transforms, not a GPU readback, including in headless mode.
	for i in poses.size():
		var crop := Crop.new()
		crop.batch = group.multimesh
		crop.slot = i
		crop.model = model
		crop.pose = poses[i]
		crop.origin = group.to_global(crop.pose.origin)
		crops.append(crop)


func nearest_crop(feet: Vector2, map: MAP) -> Dictionary:
	var best := -1
	var limit := REACH * REACH
	for i in crops.size():
		var crop := crops[i]
		if crop.picked:
			continue
		var gap := feet.distance_squared_to(map.to_pixel(crop.origin))
		if gap <= limit:
			best = i
			limit = gap
	if best < 0:
		return {}
	var chosen := crops[best]
	return {"kind":"crop", "id":best, "prompt":ACTIONS[chosen.model],
		"anchor":chosen.origin + Vector3.UP * .18,
		"position":map.to_pixel(chosen.origin), "distance":sqrt(limit)}


func pull(index: int, feet: Vector2, map: MAP, bed: Node3D) -> void:
	var crop := crops[index]
	if crop.picked:
		return
	crop.picked = true
	# Lean away from Lilita so the arc clears her silhouette, even at the root.
	var side := 1.0 if map.to_pixel(crop.origin).x > feet.x else -1.0
	bed.create_tween().tween_method(_hop.bind(crop, side), 0.0, 1.0, .78)
	if not watch.reacted and watch.near(crop.origin):
		for other in crops:
			if not other.picked and watch.near(other.origin):
				return
		watch.peek(crop.origin)


static func _hop(t: float, crop: Crop, side: float) -> void:
	var frame := crop.pose
	if t < .1:
		var press := t * 10.0
		frame.basis = frame.basis.scaled_local(Vector3(1.0 + .12 * press, 1.0 - .30 * press, 1.0 + .12 * press))
	else:
		var flight := (t - .1) / .9
		var lift := 4.0 * flight * (1.0 - flight)
		var pop := smoothstep(0.0, .13, flight)
		var size := lerpf(1.0 + .23 * lift, .001, smoothstep(.67, 1.0, flight))
		frame.origin += Vector3(side * .41 * sin(flight * PI * .5), .86 * lift - .045 * flight, .09 * flight)
		frame.basis = frame.basis.rotated(Vector3.FORWARD, side * sin(flight * PI * 1.5) * .48)
		frame.basis = frame.basis.scaled_local(Vector3(1.12 - .12 * pop, .70 + .30 * pop, 1.12 - .12 * pop) * size)
	crop.batch.set_instance_transform(crop.slot, frame)
