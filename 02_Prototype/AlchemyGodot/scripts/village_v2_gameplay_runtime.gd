extends RefCounted

## The village controller runs in pixels. Register its existing cottage interior
## against the Alchemy building so the door, bench, and story triggers stay together.
const DATA := "res://art/greyford_high_gate/layout.json"
const PIXELS_PER_METER := 100.0
const COTTAGE_ART_ANCHOR := Vector2(327, 230)
# 灰驿堡 V2 坐标表 distinguishes this playable doorstep from the original
# illustration anchor (-6.44, 5.96). The latter covers a trough and crop aisle.
const SOUTHWEST_DOOR := Vector3(-7.74, 0.0, 6.02)
const COTTAGE := preload("res://scripts/cottage_interior.gd")
const WALK_HULL := [Vector2(-17.9,-11.9),Vector2(17.9,-11.9),Vector2(17.9,11.9),Vector2(-17.9,11.9)]

var layout: Dictionary
const FOOT := preload("res://scripts/hd2d/model_footprint.gd")
var _model_body: StaticBody2D
var anchors: Dictionary[String, Vector3] = {}
var floor_triangles: Array[Dictionary] = []
var floor_cells: Dictionary = {}
const FLOOR_CELL := 1.8
var stair_outlines: Array[PackedVector2Array] = []

var practice_targets: Array[Vector3] = []
var practice_rect:=Rect2()
func _init(document:Dictionary={}) -> void:
	layout = document if not document.is_empty() else JSON.parse_string(FileAccess.get_file_as_string(DATA))
	for row: Dictionary in layout.buildings:
		anchors[row.id] = vec(row.position)
	for row:Dictionary in layout.props:
		if str(row.model).trim_prefix("greyford/").begins_with("straw_"):practice_targets.append(vec(row.at))
	var r:Array=layout.practice_bounds
	practice_rect=Rect2(r[0],r[1],r[2],r[3])

func story_point(id:String)->Vector3:
	var row:Dictionary=layout.story_attachments.get(id,{})
	return anchors[row.anchor]+vec(row.offset) if not row.is_empty() else vec(layout.story[id])

func place_story(source:Resource)->Resource:
	# Leave inspection/editor resources and other scenes untouched; use a room-local copy.
	var plan:Resource=source.duplicate(true)
	for npc:Dictionary in plan.npcs:
		if npc.id=="npc_villager_01":npc.position=to_pixel(story_point("v02"))
		if npc.id=="npc_guard_stay":npc.position=to_pixel(story_point("soldier"))
	for avg:Dictionary in plan.avgs:
		for step:Dictionary in avg.steps:
			if step.id=="V02":step.position=to_pixel(story_point("v02"))
			if step.id=="V03":step.position=to_pixel(story_point("v03"))
	return plan


static func vec(p: Array) -> Vector3:
	return Vector3(p[0], p[1], p[2])

static func xz(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)

func to_pixel(v: Vector3) -> Vector2:
	return COTTAGE_ART_ANCHOR + (xz(v) - xz(anchors["Alchemy"])) * PIXELS_PER_METER

func sample_rendered_floor(world: Vector3) -> float:
	return height_on_plane(floor_plane_at(world), world)

static func height_on_plane(plane: Plane, world: Vector3) -> float:
	return (plane.d - plane.normal.x * world.x - plane.normal.z * world.z) / plane.normal.y

func floor_plane_at(world: Vector3) -> Plane:
	var point := xz(world)
	var highest := -INF
	var top := Plane(Vector3.UP, 0)
	for face: Dictionary in floor_cells.get(Vector2i((point/FLOOR_CELL).floor()),[]):
		var bounds: Rect2 = face.bounds
		if not bounds.has_point(point):
			continue
		if Geometry2D.point_is_inside_triangle(point, face.a, face.b, face.c):
			var plane: Plane = face.plane
			var height := height_on_plane(plane, world)
			if height > highest:
				top = plane
				highest = height
	return top

func floor_edge_cuts(start: Vector3, finish: Vector3) -> PackedFloat32Array:
	var a := xz(start)
	var b := xz(finish)
	var extent := Rect2(a, Vector2.ZERO).expand(b).grow(0.0001)
	var fractions := PackedFloat32Array([0.0, 1.0])
	for face: Dictionary in floor_triangles:
		if not extent.intersects(face.bounds):
			continue
		var vertices := PackedVector2Array([face.a, face.b, face.c])
		for i in 3:
			var hit: Variant = Geometry2D.segment_intersects_segment(a, b, vertices[i], vertices[(i+1)%3])
			if hit is Vector2:
				fractions.append(clampf((hit-a).dot(b-a) / a.distance_squared_to(b), 0, 1))
	fractions.sort()
	return fractions

func register_floor(full: Node3D) -> void:
	for item in full.get_children():
		if not item is MeshInstance3D or not item.has_meta("high_gate_floor"):
			continue
		var tile := item as MeshInstance3D
		var faces := tile.mesh.get_faces()
		for i in range(0,faces.size(),3):
			add_floor_face(tile.to_global(faces[i]),tile.to_global(faces[i+1]),tile.to_global(faces[i+2]))


func add_floor_face(a: Vector3, b: Vector3, c: Vector3) -> void:
	var plane := Plane(a, b, c)
	if absf(plane.normal.y) >= 0.01:
		var bounds := Rect2(xz(a), Vector2.ZERO).expand(xz(b)).expand(xz(c)).grow(0.0001)
		var face:={"a": xz(a), "b": xz(b), "c": xz(c), "plane": plane, "bounds": bounds}
		floor_triangles.append(face)
		var lo:=Vector2i((bounds.position/FLOOR_CELL).floor());var hi:=Vector2i((bounds.end/FLOOR_CELL).floor())
		for j in range(lo.y,hi.y+1):
			for i in range(lo.x,hi.x+1):
				var k:=Vector2i(i,j)
				if not floor_cells.has(k):floor_cells[k]=[]
				floor_cells[k].append(face)

func world_at(pixel: Vector2) -> Vector3:
	var point := xz(anchors["Alchemy"]) + (pixel - COTTAGE_ART_ANCHOR) / PIXELS_PER_METER
	var world := Vector3(point.x, 0, point.y)
	# Inside, feet stand on the room floor even where its masonry supports
	# extend down past the terrace. Outdoors, follow the visible mesh.
	if Rect2(215, 115, 235, 148).has_point(pixel):
		world.y = anchors["Alchemy"].y
		for outline in stair_outlines:
			if Geometry2D.is_point_in_polygon(point, outline):
				world.y = sample_rendered_floor(world)
				break
	else:
		world.y = sample_rendered_floor(world)
	return world

func setup_targets(field) -> void:
	# Story NPC positions are authored in the story workbench. Only the
	# independent fog-gate interaction follows the scenery anchor here.
	field.GATE = to_pixel(anchors["Runegate"] + Vector3(0, 0, 0.20))

## The walkable approach south of the landmark, inside interaction range.
func fog_gate_return_spawn() -> Vector2:
	return to_pixel(story_point("return"))

## Surveyed in metres. The story map uses the same river cutout, deck and
## two rail faces as gameplay so placing an actor cannot put it on a beam.
static func bridge_survey(bridge: Dictionary) -> Dictionary:
	var a := xz(vec(bridge.a))
	var b := xz(vec(bridge.b))
	var axis := (b - a).normalized()
	var side := axis.orthogonal() * float(bridge.width) * .5
	var inner := axis.orthogonal() * float(bridge.get("clear_width", bridge.width - .06)) * .5
	var rails: Array[PackedVector2Array] = []
	for sign_side: float in [-1.0, 1.0]:
		var inside := inner * sign_side
		var outside := side * sign_side
		rails.append(PackedVector2Array([a + inside, b + inside, b + outside, a + outside]))
	return {"opening": PackedVector2Array([a - axis - side, b + axis - side, b + axis + side, a - axis + side]),
			"deck": PackedVector2Array([a - inner, b - inner, b + inner, a + inner]), "rails": rails}


static func wall_outline(a: Vector2, b: Vector2, width: float) -> PackedVector2Array:
	var side := (b - a).normalized().orthogonal() * width * .5
	return PackedVector2Array([a - side, b - side, b + side, a + side])


static func wall_survey(plan: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for group: String in ["walls", "masonry"]:
		for edge: Dictionary in plan.get(group, []):
			if group == "masonry" and not edge.has("stair") and edge.id not in ["HerbApproach", "HerbApproachRight"]:
				continue
			var points: Array = edge.points
			var width := .18 if group == "walls" else .184
			for i in range(1, points.size()):
				var outline := wall_outline(xz(vec(points[i - 1])), xz(vec(points[i])), width)
				result.append({"id": edge.id, "outline": outline})
	return result


func build_collision(boundaries: StaticBody2D, full: Node3D) -> void:
	register_floor(full)
	var body := StaticBody2D.new()
	body.name = "V2Collision"
	boundaries.add_child(body)
	_model_body = body
	var fishing_deck := full.get_node("FishingHut/Landing")
	var shore_step := full.get_node("FishingHut/ShoreStep")
	var water_openings: Array[PackedVector2Array] = []
	for shape in full.find_children("*", "CollisionShape3D", true, false):
		var collider := shape as CollisionShape3D
		if collider.disabled or not collider.shape is BoxShape3D or collider.get_parent().collision_layer == 0:
			continue
		# Low support slabs are walkable surfaces. Feet collide with their rails,
		# solid buildings, trunks, farm fences and props instead.
		var size: Vector3 = collider.shape.size
		if collider.get_parent() == fishing_deck or collider.get_parent() == shore_step \
				or collider.get_parent().has_meta(&"timber_walk"):
			# Follow the placed plank slab exactly, in both the river cutout and the foot height.
			var corners := PackedVector3Array()
			var outline := PackedVector2Array()
			for corner: Vector2 in [Vector2(-1,-1), Vector2(1,-1), Vector2(1,1), Vector2(-1,1)]:
				var top := collider.to_global(Vector3(corner.x, 1, corner.y) * size * 0.5)
				corners.append(top)
				outline.append(xz(top))
			add_floor_face(corners[0], corners[1], corners[2])
			add_floor_face(corners[0], corners[2], corners[3])
			if collider.get_parent() == fishing_deck:
				water_openings.append(outline)
			continue
		if size.y < 0.15 or collider.get_parent().get_parent().name == &"Landing":
			continue
		var points := PackedVector2Array()
		for corner: Vector2 in [Vector2(-1,-1), Vector2(1,-1), Vector2(1,1), Vector2(-1,1)]:
			points.append(to_pixel(collider.to_global(Vector3(corner.x * size.x * 0.5, 0, corner.y * size.z * 0.5))))
		var shape_name := str(collider.get_parent().name)
		polygon(body, shape_name, points)
	# The footbridge corridors cross the water; the fishing deck ends within it.
	var river := PackedVector2Array()
	for p: Array in layout.paths.north_bank:
		river.append(xz(vec(p)))
	for i in range(layout.paths.south_bank.size() - 1, -1, -1):
		river.append(xz(vec(layout.paths.south_bank[i])))
	var water: Array[PackedVector2Array] = [river]
	for bridge: Dictionary in layout.bridges:
		var survey := bridge_survey(bridge)
		water_openings.append(survey.opening)
		for rail: PackedVector2Array in survey.rails:
			polygon(body, "V2%sRails" % bridge.id, map_outline(rail))
	for opening in water_openings:
		var remainder: Array[PackedVector2Array] = []
		for piece in water:
			remainder.append_array(Geometry2D.clip_polygons(piece, opening))
		water = remainder
	for piece in water:
		if Geometry2D.is_polygon_clockwise(piece):
			piece.reverse()
		polygon(body, "River", map_outline(piece))
	for edge: Dictionary in wall_survey(layout):
		polygon(body, edge.id, map_outline(edge.outline))
	# Preserve the actual cutaway room walls and open doorway. This room remains
	# in its native player-pixel frame; the exterior survey is registered to it.
	var shell := PackedVector2Array([Vector2(COTTAGE.DOOR_LEFT,COTTAGE.EXIT_Y),
		Vector2(COTTAGE.FOOTPRINT_LEFT,COTTAGE.EXIT_Y),Vector2(COTTAGE.FOOTPRINT_LEFT,129),
		Vector2(COTTAGE.FOOTPRINT_RIGHT,153),Vector2(COTTAGE.FOOTPRINT_RIGHT,COTTAGE.EXIT_Y),
		Vector2(COTTAGE.DOOR_RIGHT,COTTAGE.EXIT_Y)])
	var segments := PackedVector2Array()
	for i in range(1,shell.size()):
		segments.append(shell[i-1]); segments.append(shell[i])
	var cottage_wall := CollisionShape2D.new();cottage_wall.name="CottageWalls"
	var wall_segments:=ConcavePolygonShape2D.new();wall_segments.segments=segments
	cottage_wall.shape=wall_segments;body.add_child(cottage_wall)
	var limits := PackedVector2Array(WALK_HULL)
	for i in limits.size():
		var outline := wall_outline(limits[i], limits[(i + 1) % limits.size()], .08)
		polygon(body, "VillageEdge", map_outline(outline))

func is_in_walk_area(at: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(xz(world_at(at)), PackedVector2Array(WALK_HULL))

func map_outline(world: PackedVector2Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for p in world:
		result.append(to_pixel(Vector3(p.x, 0, p.y)))
	return result

## Called exactly once at model placement, after the parent, yaw, span and
## mesh-local origin are final. The GPU geometry and the 2D solver share the
## same silhouette at foot level. Decoration never enters the physics world.
func bind_model(model: MeshInstance3D, label := "Footprint", design := "",
		fixed_parent: Node3D = null) -> Array[PackedVector2Array]:
	var outlines: Array[PackedVector2Array] = []
	if not is_instance_valid(_model_body):
		return outlines
	if design.is_empty():
		design = str(model.get_meta("voxel_id"))
	# Rotating parts may pass their stationary axle, even if a prebuilt rig
	# has already animated the mesh by the time this flat outline is bound.
	var pose := fixed_parent.global_transform * model.transform if fixed_parent else model.global_transform
	var plane := FOOT.planar(pose, PIXELS_PER_METER)
	plane.origin = to_pixel(pose.origin)
	var world := FOOT.planar(pose, 1.0)
	var round_base := design in FOOT.STEM_DIAMETER or design in FOOT.ROUND
	var solids: Array[CollisionShape2D] = []
	for part: Rect2 in FOOT.profile(design, model.mesh):
		var shape := FOOT.add_part(_model_body, part, plane, round_base, label)
		shape.set_meta(&"design", design)
		solids.append(shape)
		outlines.append(FOOT.outline(part, world, round_base))
	if not solids.is_empty():
		model.set_meta(&"movement_shapes", solids)
		model.set_meta(&"grass_exclusions", outlines)
	return outlines


func polygon(body: StaticBody2D, label: String, outline: PackedVector2Array) -> CollisionPolygon2D:
	var shape := CollisionPolygon2D.new()
	shape.name = label
	shape.polygon = outline
	body.add_child(shape, true)
	return shape
