extends RefCounted
## Each visible offer keeps its own world-space prop even if another site
## becomes closer. The nearest usable offer still exclusively owns F.
const VOXEL := preload("res://scripts/hd2d/voxel.gd")
const PROJECTION := preload("res://scripts/projected_scenery/world_projection.gd")
const VOXEL_MOTION := preload("res://shaders/hd2d/route_landmark.gdshader")
const FLAT_MOTION := preload("res://shaders/route_landmark.gdshader")
const STONE := preload("res://art/regions/pilgrimage_04/prop_a.png")
const VERGE := preload("res://art/bush.png")
const REGIONS := [&"greyford_01", &"trade_road_02", &"manor_03", &"pilgrimage_04", &"capital_05"]
const SCATTER := ["chaff", "chips", "petals", "needles", "leaves", "leaves"]
const TINT := ["bc934c", "ad7d58", "cb7886", "848557", "b16842", "9c803e"]
const WILDS := 5

class Placement:
	var root: Node
	var pose := ShaderMaterial.new()
	var wind := Vector2.ZERO

	func lean(offset: Vector2) -> void:
		if wind != offset:
			wind = offset
			pose.set_shader_parameter("gust", offset)

var _projection := PROJECTION.new()
var _sites: Dictionary[String, Placement] = {}
var _drift: Node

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
			if view and (not is_instance_valid(view.root) or (view.root is Node3D) != is_instance_valid(world)):
				_retire(key)
				view = null
			if not view:
				view = _place(field, world, site.position)
				_sites[key] = view
			var animate: bool = target.is_finite() and int(cue.kind) >= 0 and target.distance_squared_to(site.position) < 1.0
			view.lean(gust(cue) if animate else Vector2.ZERO)
	elif runtime.state == runtime.State.ACTIVE and not runtime.uses_large_objectives() \
			and not is_instance_valid(runtime.objective_art) and not REGIONS.has(field.level_id):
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
		if previous.root is Node3D:
			_projection.remove_scope(previous.root)
		previous.root.queue_free()
	_sites.erase(key)

func _place(field: Node2D, world: Node3D, point: Vector2) -> Placement:
	var site := Placement.new()
	var kind := _style(field)
	site.pose.shader = VOXEL_MOTION if world else FLAT_MOTION
	site.pose.set_shader_parameter("object_type", kind)
	if world:
		var anchor := Node3D.new()
		anchor.name = "RoadsideLandmark"
		anchor.position = world.surface_at(point)
		world.add_child(anchor)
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
	else:
		var prop: Sprite2D
		if kind == WILDS:
			var stone: Sprite2D = field.make_sprite(STONE, point, Vector2(56,56), .49)
			prop = Sprite2D.new()
			prop.texture = VERGE
			prop.position = Vector2(20,-8) / stone.scale
			prop.scale = Vector2(36,30) / VERGE.get_size() / stone.scale
			stone.add_child(prop)
			site.root = stone
		else:
			var texture := load("res://art/world_event_sites/%s.png" % field.level_id) as Texture2D
			prop = field.make_sprite(texture, point, Vector2(48,48), 44.0 / 96.0)
			site.root = prop
		prop.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		prop.material = site.pose
	return site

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
	if is_instance_valid(_drift) and (_drift is Node3D) != is_instance_valid(world):
		_drift.queue_free()
		_drift = null
	if not is_instance_valid(_drift):
		var style := _style(field)
		if world:
			_drift = VOXEL.create("regions/" + SCATTER[style])
			world.add_child(_drift)
		else:
			_drift = Node2D.new()
			field.actors.add_child(_drift)
			for i in 5:
				var leaf := Polygon2D.new()
				leaf.polygon = PackedVector2Array([Vector2(-4,0), Vector2(0,-2), Vector2(4,0), Vector2(0,2)])
				leaf.color = Color(TINT[style]).lightened(.06 * i)
				leaf.position = Vector2(i * 8 - 16, 8 * sin(3.8 * i))
				leaf.rotation = i * .85
				_drift.add_child(leaf)
		_drift.name = "WindblownLitter"
	_drift.visible = strength > .01
	if world:
		var bits := _drift as MeshInstance3D
		bits.position = world.surface_at(at) + Vector3.UP * (.01 + strength * .072)
		bits.scale = Vector3.ONE * maxf(.01, strength * 1.38)
		bits.rotation = Vector3(sin(t * TAU) * .22, t * 1.65, strength * .12)
	else:
		var bits := _drift as Node2D
		bits.position = at
		bits.rotation = t * .95
		bits.scale = Vector2.ONE * maxf(.01, strength)
