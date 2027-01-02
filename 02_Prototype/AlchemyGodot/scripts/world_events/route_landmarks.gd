extends RefCounted
## Each visible offer keeps its own world-space prop even if another site
## becomes closer. The nearest usable offer still exclusively owns F.
const VOXEL := preload("res://scripts/hd2d/voxel.gd")
const PROJECTION := preload("res://scripts/projected_scenery/world_projection.gd")
const VOXEL_MOTION := preload("res://shaders/hd2d/route_landmark.gdshader")
const REGIONS := [&"greyford_01", &"trade_road_02", &"manor_03", &"pilgrimage_04", &"capital_05"]
const SCATTER := ["chaff", "chips", "petals", "needles", "leaves", "leaves"]
const WILDS := 5

class Placement:
	var root: Node3D
	var pose := ShaderMaterial.new()
	var wind := Vector2.ZERO

	func lean(offset: Vector2) -> void:
		if wind != offset:
			wind = offset
			pose.set_shader_parameter("gust", offset)

var _projection := PROJECTION.new()
var _sites: Dictionary[String, Placement] = {}
var _drift: MeshInstance3D

static func gust(cue: Dictionary) -> Vector2:
	if cue.is_empty():
		return Vector2.ZERO
	var age := clampf(float(cue.progress), 0.0, 1.0)
	var direction: Vector2 = cue.direction
	# One push, a lighter return, then settle. No looping or lighting changes.
	var pulse := sin(PI * smoothstep(0.0, .64, age)) - .28 * sin(PI * smoothstep(.57, 1.0, age))
	return direction.normalized() * pulse * float(cue.get("strength", 1.0))

func sync(runtime: RefCounted, quiet: bool, delta: float) -> void:
	var field: Node2D = runtime.field
	var world: Node3D = field.hd_view.world_view if is_instance_valid(field.hd_view) else null
	var host: Node = world if world else field
	var cue: Dictionary = field.route_cue
	if not cue.is_empty() and cue.kind < 0:
		_sweep(field, world, cue)
	elif is_instance_valid(_drift):
		_drift.hide()
	if not quiet and _sites.is_empty():
		return
	var target: Vector2 = cue.get("position", Vector2.INF)
	var keep := {}
	if quiet:
		for site: Dictionary in runtime.revealed_sites():
			if site.major:
				continue
			var key := String(site.id)
			keep[key] = true
			var view: Placement = _sites.get(key)
			if view and (not is_instance_valid(view.root) or view.root.get_parent() != host):
				_retire(key)
				view = null
			if not view:
				view = _place(field, world, site.position)
				_sites[key] = view
			var animate: bool = target.is_finite() and int(cue.kind) >= 0 and target.distance_squared_to(site.position) < 1.0
			view.lean(gust(cue) if animate else Vector2.ZERO)
	elif runtime.state == runtime.State.ACTIVE and not runtime.uses_large_objectives() \
			and not runtime.defending_site() and not REGIONS.has(field.level_id):
		# Wilds has no regional model of its own. Keep the stone for the return journey.
		var active: String = runtime.talent_site_key()
		if _sites.has(active):
			keep[active] = true
			_sites[active].lean(Vector2.ZERO)
	for key: String in _sites.keys():
		if not keep.has(key):
			_retire(key)
	if is_instance_valid(world) and not _sites.is_empty():
		_projection.update_battle(world.camera.get_camera_transform().origin, world.surface_at(field.player.position), .64, delta)

func _retire(key: String) -> void:
	var previous: Placement = _sites[key]
	if is_instance_valid(previous.root):
		_projection.remove_scope(previous.root)
		previous.root.queue_free()
	_sites.erase(key)

func _place(field: Node2D, world: Node3D, point: Vector2) -> Placement:
	var site := Placement.new()
	var kind := _style(field)
	site.pose.shader = VOXEL_MOTION
	site.pose.set_shader_parameter("object_type", kind)
	var host: Node = world if world else field
	var anchor := Node3D.new()
	anchor.name = "RoadsideLandmark"
	anchor.position = _at(world, point)
	host.add_child(anchor)
	var part: MeshInstance3D
	if kind == WILDS:
		anchor.add_child(VOXEL.create("regions/stele", .73))
		part = VOXEL.create("regions/reed", .49)
		part.position = Vector3(.22, 0, .12)
	else:
		part = VOXEL.create("campaign_v5/%s/event" % field.level_id)
	part.material_override = site.pose
	anchor.add_child(part)
	_projection.register_mesh_group(anchor, VOXEL.FADE)
	site.root = anchor
	return site

func _at(world: Node3D, point: Vector2) -> Vector3:
	# Headless map probes and the live viewport use the same geometry.
	return world.surface_at(point) if world else Vector3(point.x, 0, point.y) * .01

func _style(field: Node2D) -> int:
	var index := REGIONS.find(field.level_id)
	return index if index >= 0 else WILDS

## At a plain crossing (no event) stir one handful of the region's own
## ground cover. It sits on the walkable seam and has no interaction.
func _sweep(field: Node2D, world: Node3D, cue: Dictionary) -> void:
	var strength := clampf(float(cue.strength), 0.0, 1.0)
	var t := float(cue.progress)
	var direction: Vector2 = cue.direction
	var at: Vector2 = cue.position + direction * (smoothstep(0.0, 1.0, t) - .5) * 57.0
	at += direction.orthogonal() * sin(TAU * t) * 5.0
	var host: Node = world if world else field
	if is_instance_valid(_drift) and _drift.get_parent() != host:
		_drift.queue_free()
		_drift = null
	if not is_instance_valid(_drift):
		_drift = VOXEL.create("regions/" + SCATTER[_style(field)])
		_drift.name = "WindblownLitter"
		host.add_child(_drift)
	_drift.visible = strength > .01
	_drift.position = _at(world, at) + Vector3.UP * (.01 + strength * .072)
	_drift.scale = Vector3.ONE * maxf(.01, strength * 1.38)
	_drift.rotation = Vector3(sin(t * TAU) * .22, t * 1.65, strength * .12)
