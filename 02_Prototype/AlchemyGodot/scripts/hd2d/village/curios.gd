extends Node3D
## A single F press plays a local vignette. No item, task, collision or save state.
const SHOW := preload("res://scripts/hd2d/village/curio_show.gd")
const MAP := preload("res://scripts/village_v2_gameplay_runtime.gd")
const DOCK := preload("res://scripts/village_v2_dock_reflection.gd")
var spots: Array[Dictionary] = []


func setup(world: Node3D) -> void:
	name = "VillageCurios"
	world.add_child(self)
	var map: MAP = world.mapping
	for owner: Node3D in world.scenery.riverside.pieces:
		var design: String = owner.get_meta("design")
		if design not in ["fruit_cart", "village/trough"]:
			continue
		var model := owner.get_node_or_null(design.get_file()) as MeshInstance3D
		if not model:
			continue
		var height := model.get_aabb().end.y
		var cart := design == "fruit_cart"
		# The spout flows into the middle of the stone bowl at eight 2 cm voxels.
		var source := model.to_global(Vector3.UP * (height if cart else 0.16))
		_add(design, map.to_pixel(owner.global_position), 82.0 if cart else 92.0,
				model.to_global(Vector3.UP * height), source, model)
	var layout = world.scenery.full_layout
	var pier := layout.get_node_or_null("FishingHut/Landing") as Node3D
	var paths: Dictionary = map.layout.get("paths", {})
	if not pier or paths.get("north_bank", []).size() < 2 or paths.get("south_bank", []).size() < 2:
		return
	var tip := pier.to_global(Vector3(-0.66, 0.033, 0.63))
	# Read this landing's cross-section from the surveyed banks rather than
	# spawning a fish on the pier, which is set back on the grassy bank.
	var west: float = layout._shore_x(layout.points(paths.north_bank), tip.z)
	var east: float = layout._shore_x(layout.points(paths.south_bank), tip.z)
	var river := Vector3(lerpf(west, east, 0.55), DOCK.WATER_Y + 0.03, tip.z)
	_add("fishing", map.to_pixel(tip), 84.0, tip + Vector3.UP * 0.25, river, null)


func _add(kind: String, at: Vector2, reach: float, anchor: Vector3, source: Vector3, model: MeshInstance3D) -> void:
	spots.append({"type":kind, "position":at, "reach":reach, "anchor":anchor,
			"source":source, "model":model, "active":null})


func nearest(at: Vector2) -> Dictionary:
	var best := INF
	var choice := -1
	for i in spots.size():
		var spot := spots[i]
		var distance := at.distance_to(spot.position)
		if distance < spot.reach and distance < best:
			choice = i
			best = distance
	if choice < 0 or is_instance_valid(spots[choice].active):
		return {}
	var spot := spots[choice]
	return {"kind":"curio", "id":choice, "position":spot.position, "distance":best,
			"anchor":spot.anchor, "prompt":""}


func play(id: int) -> void:
	if id < 0 or id >= spots.size() or is_instance_valid(spots[id].active):
		return
	var spot := spots[id]
	var beat := SHOW.new()
	spot.active = beat
	add_child(beat)
	beat.global_position = spot.source
	beat.begin(spot.type, spot.model)
