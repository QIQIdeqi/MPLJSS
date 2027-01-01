@tool
extends RefCounted
## Solid model profiles live in LOCAL metres, +Y up. Convert XZ to the
## gameplay plane once, including pivot offsets, mirrored and non-uniform
## instances. Never generate a second physics world in the HD viewport.
##
## This adapter is opt-in at placement. Floors, trails already on sealed
## grid cells, inaccessible scenery, ground cover and FX do not call it.
## A new solid defaults to its occupied foot band, or its AABB when the
## model has no baked grid. Recipes are cached by asset, never by position.

const HOUSE_BASES := {
	"village/granary": Rect2(-1.37, -1.04, 3.10, 2.16),
	"village/smithy": Rect2(-1.16, -1.26, 2.35, 1.97),
	"village/mill": Rect2(-.65, -.78, 1.30, .89),
	"village/fishing": Rect2(-.58, -.72, 1.16, .87),
	"village/north": Rect2(-.54, -.67, 1.08, .93),
	"village/riverside": Rect2(-.63, -.76, 1.45, 1.02),
	"village/east": Rect2(-.67, -.86, 1.34, 1.21),
	"village/se1": Rect2(-.50, -.65, 1.0, .77),
	"village/se2": Rect2(-.45, -.63, .90, .75),
	"village/se3": Rect2(-.38, -.51, .76, .62),
	"village/bank": Rect2(-.54, -.74, 1.28, .87),
	"village/corner": Rect2(-.85, -.92, 1.70, 1.19),
}
# Measured below branches. Roots, crowns, lantern heads and loose cloth
# deliberately do not push actors away from the foot of a model.
const STEM_DIAMETER := {
	"common/oak": .38, "common/oak_b": .38, "common/pine": .26,
	"common/pine_b": .24, "common/pine_c": .28,
	"greyford/apple": .25, "greyford/goldleaf": .30, "greyford/apricot": .30,
	"regions/maple": .30, "regions/burnt": .24,
}
# Interior joins a walkable slab, two counters and open portal into one mesh.
# The 25 mm courses are authored in village_shops.interior. Take only the
# cabinet/shelf runs. The floor, rug, sills and suspended lamps stay open.
const CABINETS := [
	Rect2(-.95, -1.05, .65, .525), # shelving and the living book's desk
	Rect2(.45, -1.05, .60, .20),   # herb rack and back counter
]
const FIXED := {
	"carpentry/well": Rect2(-.31, -.31, .62, .62),
	"village/apothecary": Rect2(-.80, -1.0, 2.275, 1.325), # standalone exterior only
	# The lamp pole is four voxels west of the anchor. The hanging glass,
	# rope tails of the mooring and scarecrow sleeves are not foot solids.
	"common/lantern": Rect2(-.147, -.063, .126, .126),
	"regions/lamp": Rect2(-.138, -.138, .299, .299),
	"greyford/mooring": Rect2(-.125, -.125, .275, .275),
	# Full swept rim measured at its stationary axle, including blade tips.
	"village/rotor": Rect2(-.4272, -.2848, .8544, .3382),
	"village/mill_mount": Rect2(-.22, -.02, .44, .52),
	"greyford/blue_standard": Rect2(-.10, -.10, .225, .225),
	"greyford/red_standard": Rect2(-.10, -.10, .225, .225),
	"village/scarecrow": Rect2(-.023, -.023, .069, .069),
	"greyford/stockade": Rect2(-1.50, -.08, 3.0, .33),
	"greyford/rail": Rect2(-.5, -.05, 1.025, .125),
}
const ROUND := ["carpentry/well", "common/barrel", "common/lantern", "regions/urn", "regions/lamp",
		"regions/stump", "village/rain_barrel", "greyford/mooring"]
const PASS := ["common/flowers", "common/foxglove", "common/sunflower", "regions/fern",
		"regions/chaff", "regions/needles", "regions/leaves", "regions/chips", "regions/petals",
		"regions/dry", "regions/reed", "regions/rose", "regions/lavender", "regions/granary_wheat",
		"greyford/buttercup", "greyford/rushes", "greyford/meadow", "greyford/waterlily", "greyford/garland",
		"village/carrot_top", "village/sprout", "village/cabbage", "village/lettuce", "village/herb",
		"village/staked_tomato", "village/laundry", "quick_alchemy/moon"]
# village_shops.gate uses two 27-cell masonry bases at 1/32 m per cell.
# Preserve the asymmetric 31-cell passage, independent of the mist effect.
const VILLAGE_GATE := [
	Rect2(-1.3125, -.21875, .84375, .4375),
	Rect2(.5, -.21875, .84375, .4375),
]
# regions.gate has 11-cell piers at x = +/-19 with a 27-cell centre.
const JAMB := [Rect2(-.72, -.15, .33, .33), Rect2(.42, -.15, .33, .33)]
static var _cache := {}


## The three finite expedition prototypes build their stonework from
## primitives. Keep the plinth origin and dimensions shared with the mesh.
static func stone_post(first_survey: bool, boss: bool, side: float) -> Rect2:
	var half_span := (.59 if boss else .43) if first_survey else (.51 if boss else .36)
	var depth := -.12 if first_survey else -.08
	var size := Vector2(.36, .34) if first_survey else Vector2(.30, .29)
	return Rect2(Vector2(side * half_span, depth) - size * .5, size)


static func profile(id: String, mesh: Mesh) -> Array:
	if id in PASS or id.begins_with("greyford/crest_") or id.begins_with("regions/site_"):
		return []
	if id == "village/interior":
		return CABINETS
	if id == "village/gate":
		return VILLAGE_GATE
	if id == "regions/gate":
		return JAMB
	if id in HOUSE_BASES:
		return [HOUSE_BASES[id]]
	if id in FIXED:
		return [FIXED[id]]
	if id in STEM_DIAMETER:
		var span: float = STEM_DIAMETER[id]
		return [Rect2(-span * .5, -span * .5, span, span)]
	if mesh == null:
		return []
	var key := mesh.get_instance_id()
	if not _cache.has(key):
		_cache[key] = [_band(mesh)]
	return _cache[key]


static func _band(mesh: Mesh) -> Rect2:
	var box := mesh.get_aabb()
	var base := Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z))
	if not mesh.has_meta(&"solid_cells"):
		return base
	var grid: Vector3i = mesh.get_meta(&"grid_size")
	var origin: Vector3 = mesh.get_meta(&"grid_origin")
	var unit: float = mesh.get_meta(&"grid_unit")
	var cells: PackedByteArray = mesh.get_meta(&"solid_cells")
	var lo := Vector2i(grid.x, grid.z)
	var hi := Vector2i.ZERO
	# Include axles and lower rails. Exclude the crown and roof. Grid order
	# is x, y, z, with the low bit first (same as solid_grid.gd).
	var foot := (maxf(box.position.y, 0.0) - origin.y) / unit
	var start := clampi(floori(foot + .04 * box.size.y / unit), 0, grid.y - 1)
	var stop := clampi(ceili(foot + .43 * box.size.y / unit), start + 1, grid.y)
	for x in grid.x:
		for y in range(start, stop):
			var row := (x * grid.y + y) * grid.z
			for z in grid.z:
				var index := row + z
				if cells[index >> 3] & (1 << (index & 7)):
					lo = lo.min(Vector2i(x, z))
					hi = hi.max(Vector2i(x + 1, z + 1))
	if hi.x <= lo.x or hi.y <= lo.y:
		return base
	return Rect2(Vector2(origin.x, origin.z) + Vector2(lo) * unit, Vector2(hi - lo) * unit)


static func planar(pose: Transform3D, pixels: float) -> Transform2D:
	var x := pose.basis.x
	var z := pose.basis.z
	return Transform2D(Vector2(x.x, x.z) * pixels, Vector2(z.x, z.z) * pixels,
			Vector2(pose.origin.x, pose.origin.z) * pixels)


static func corners(box: Rect2, plane: Transform2D) -> PackedVector2Array:
	return PackedVector2Array([plane * box.position, plane * Vector2(box.end.x, box.position.y),
			plane * box.end, plane * Vector2(box.position.x, box.end.y)])


static func outline(box: Rect2, plane: Transform2D, round_base: bool) -> PackedVector2Array:
	if not round_base:
		return corners(box, plane)
	var points := PackedVector2Array()
	for i in 12:
		points.append(plane * (box.get_center() + Vector2.from_angle(i * TAU / 12.0) * box.size * .5))
	return points


## Symmetric allowance for the layout generator. Never reserve less
## than the actual rotated solid when checking protected lanes.
static func allowance(id: String, mesh: Mesh, plane: Transform2D) -> Vector2:
	var radius := Vector2.ZERO
	for box: Rect2 in profile(id, mesh):
		var rect := plane * box
		radius = radius.max(rect.position.abs()).max(rect.end.abs())
	return radius * 2.0


static func mount(body: StaticBody2D, id: String, mesh: Mesh, pose: Transform3D, pixels: float) -> void:
	var plane := planar(pose, pixels)
	for part: Rect2 in profile(id, mesh):
		add_part(body, part, plane, id in STEM_DIAMETER or id in ROUND)


static func add_part(body: StaticBody2D, box: Rect2, plane: Transform2D,
		round_base := false, label := "") -> CollisionShape2D:
	var node := CollisionShape2D.new()
	var span := Vector2(plane.x.length(), plane.y.length()) * box.size
	var orthogonal := absf(plane.x.normalized().dot(plane.y.normalized())) < .0001
	if round_base and orthogonal and is_equal_approx(span.x, span.y):
		var disk := CircleShape2D.new()
		disk.radius = span.x * .5
		node.shape = disk
		node.position = plane * box.get_center()
	elif not round_base and orthogonal:
		var rect := RectangleShape2D.new()
		rect.size = span
		node.shape = rect
		move_box(node, box, plane)
	else:
		var hull := ConvexPolygonShape2D.new()
		hull.points = outline(box, plane, round_base)
		node.shape = hull
	if not label.is_empty():
		node.name = label
	body.add_child(node, not label.is_empty())
	return node


## Position is independent of scale. The shape itself owns its dimensions.
static func move_box(node: CollisionShape2D, box: Rect2, plane: Transform2D) -> void:
	node.transform = Transform2D(plane.x.angle(), plane * box.get_center())


## Conservative broad phase for spawn / rain / placement only. Motion and
## rays use each original oriented shape, never this enclosing rectangle.
static func bounds(body: StaticBody2D) -> Rect2:
	if body.has_meta(&"fixed_model_bounds"):
		var local: Rect2 = body.get_meta(&"fixed_model_bounds")
		return body.transform * local
	return body.transform * local_bounds(body)


static func local_bounds(body: StaticBody2D) -> Rect2:
	var result := Rect2()
	for child in body.get_children():
		if child is CollisionShape2D and child.shape and not child.disabled:
			var rect: Rect2 = child.transform * child.shape.get_rect()
			result = result.merge(rect) if result.has_area() else rect
	return result
