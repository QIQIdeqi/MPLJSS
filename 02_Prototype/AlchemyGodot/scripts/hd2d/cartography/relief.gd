extends RefCounted
## One texel per real V5 cell, with the same contours and portal mouths as
## the original survey. Lighting and engraved elevation bands are baked once
## on first visit. The small and large maps then sample the same page.
const SURVEY := preload("res://scripts/expedition_rebuild/survey_terrain_v5.gd")
const TERRAIN := preload("res://scripts/hd2d/regions/relief.gd")
const LAND := {
	"plain": Color("#708457"), "valley": Color("#568281"),
	"maze": Color("#43745c"), "fishbone": Color("#99774f"),
	"three_yards": Color("#907254"), "reinforcement_keep": Color("#82657b"),
}
const LOW := Color("#436674")
const HIGH := Color("#d7be83")


static func court(area: Vector2, identity: int) -> Image:
	# Same three paving sets and broken bronze bands as the real open
	# chamber in regions/wilds.gd and regions_field.gdshader.
	var n := Vector2i((area / 6.0).round()).clamp(Vector2i(4, 4), Vector2i(220, 220))
	var step := area / Vector2(n)
	var slate: Color = [Color("#6e5d58"), Color("#655970"), Color("#485f66")][posmod(identity, 3)]
	var plate := Image.create_empty(n.x, n.y, false, Image.FORMAT_RGBA8)
	for y in n.y:
		for x in n.x:
			var p := Vector2i(x, y)
			var rim := mini(mini(x, y), mini(n.x - x - 1, n.y - y - 1))
			var brick := x + (4 if y & 4 else 0)
			var value := posmod(hash(Vector2i(brick >> 3, y >> 2)), 9) * 0.014
			var c := slate.lightened(value)
			if brick % 8 == 0 or y % 4 == 0:
				c = c.darkened(0.09)
			var d := ((Vector2(p) + Vector2.ONE * 0.5) * step - area * 0.5).abs()
			var band := absf(d.length() - 306.0)
			var spoke := minf(minf(d.x, d.y), absf(d.x - d.y) * 0.7071)
			if d.length() > 322.0:
				c = c.darkened(0.19)
			if band < 17.0:
				c = c.darkened(0.33)
				if (absf(band - 11.0) < 3.1 and spoke > 11.0) or band + spoke < 10:
					c = c.lerp(Color("#d89954"), 0.72)
			if rim == 0 or rim == 3:
				c = Color("#b89768")
			elif rim < 3:
				c = slate.darkened(0.55)
			plate.set_pixelv(p, c)
	return plate


static func capture(chunk: Dictionary, fallback: Color) -> Dictionary:
	var grid: Dictionary = chunk.get("grid", {})
	var n: Vector2i = grid.get("size", Vector2i.ZERO)
	var cell := float(grid.get("cell_size", 24.0))
	var origin: Vector2 = grid.get("origin", Vector2.ZERO)
	var mask: PackedByteArray = grid.get("open", PackedByteArray())
	if n.x < 1 or n.y < 1 or mask.size() != n.x * n.y or cell <= 0.0:
		return {}
	var ground: Color = LAND.get(chunk.get("biome", ""), fallback)
	var page := SURVEY.raster(chunk, ground, mask, n, origin, cell)
	var banks := _landmarks(page, chunk, mask, n, origin, cell)
	# The same mask drives the real, sloped plank bridge and the survey.
	# For the high gorge the original grid already includes the deck.
	if not banks.is_empty() and chunk.has("bridge_axis") and chunk.has("paths"):
		var ford := TERRAIN.ford_grid(chunk, banks)
		if not ford.is_empty():
			grid = ford
	_engrave(page, grid, mask, n, chunk.get("canyon", false))
	return {
		"picture": ImageTexture.create_from_image(page), "world": Rect2(origin, Vector2(n) * cell),
		"label": String(chunk.get("label", "封闭试炼场")), "landmarks": chunk.get("terrain_marks", []),
		"edges": SURVEY.contours(mask, n), "open": mask,
	}


static func landmark_at(page: Dictionary, world: Vector2) -> String:
	# Hit-test a visited obstacle against the same cell used to draw it.
	# No new event information, physics lookups or neighbouring chunk loads.
	if page.is_empty() or not page.has("open") or not page.world.has_point(world):
		return ""
	var size: Vector2 = page.picture.get_size()
	var point := Vector2i(((world - page.world.position) / page.world.size * size).floor())
	if not Rect2i(Vector2i.ZERO, Vector2i(size)).has_point(point):
		return ""
	if page.open[point.x + point.y * int(size.x)]:
		return ""
	for mark: Dictionary in page.landmarks:
		var area: Rect2 = mark.bounds
		if area.has_area() and ((world - area.get_center()) / (area.size * 0.5)).length_squared() <= 1.24:
			return String(mark.get("label", ""))
	return ""


# A miniature copperplate oak at the landmark's native grid resolution.
# A dark ground separates unwalkable features from fields and paths.
const OAK := [
	"0000000000000000000000000",
	"0000000000555500000000000",
	"0000000005544441000000000",
	"0000000554433444110000000",
	"0000055344433443334100000",
	"0000554433332233443210000",
	"0005443332122333322110000",
	"0054432443311211443321000",
	"0033433432211213333221000",
	"0043322221611762221211000",
	"0011221167766766112110000",
	"0001111116787616611100000",
	"0000000000677600000000000",
	"0000000000677600000000000",
	"0000000006877660000000000",
	"0000000068876766100000000",
	"0000001787676677660000000",
	"0000117766766111666100000",
	"0000011016611100111100000",
	"0000000000000000000000000",
	"0000000000000000000000000",
]
const WOOD := [
	Color("#142f34"), Color("#143c38"), Color("#21604a"), Color("#3f8260"), Color("#75a15f"),
	Color("#baba6e"), Color("#603e32"), Color("#a97549"), Color("#d29957"),
]


static func _landmarks(page: Image, chunk: Dictionary, mask: PackedByteArray,
		n: Vector2i, origin: Vector2, cell: float) -> PackedFloat32Array:
	var banks := PackedFloat32Array()
	for mark: Dictionary in chunk.get("terrain_marks", []):
		var area: Rect2 = mark.bounds
		if not area.has_area() or mark.kind not in ["giant_tree", "woods", "ridge", "river"]:
			continue
		var center := (area.get_center() - origin) / cell
		var radius := area.size / (2.0 * cell)
		if mark.kind == "river" and banks.is_empty():
			banks.resize(mask.size())
		var first := Vector2i((center - radius * 1.16).floor()).max(Vector2i.ZERO)
		var last := Vector2i((center + radius * 1.16).ceil()).min(n)
		for y in range(first.y, last.y):
			for x in range(first.x, last.x):
				if mask[x + y * n.x]:
					continue
				var p := (Vector2(x + 0.5, y + 0.5) - center) / radius
				if p.length_squared() > 1.32:
					continue
				var c := Color("#142f34")
				match mark.kind:
					"giant_tree":
						# Keep the oak upright when a generated sector rotates.
						var ix := roundi(p.x * 12.0 + 12.0)
						var iy := roundi(p.y * 10.0 + 10.0)
						if ix >= 0 and ix < 25 and iy >= 0 and iy < OAK.size():
							c = WOOD[OAK[iy].unicode_at(ix) - 48]
					"woods":
						var row := posmod(y, 6)
						var flank := posmod(x + (floori(y / 6.0) & 1) * 3, 5) - 2
						if absi(flank) <= (row >> 1) and row < 5:
							c = WOOD[3 if flank <= 0 else 2]
							if row == 0 or (row == 2 and flank == -1):
								c = WOOD[4]
					"ridge":
						var flank := p.x + 0.18 if p.x < 0.15 else p.x - 0.36
						var rise := p.y + (0.76 if p.x < 0.15 else 0.39)
						c = Color("#25343d")
						if rise > absf(flank) * 1.9 and p.y < 0.58:
							c = Color("#817967") if flank < 0.0 else Color("#49505d")
							if rise < 0.38 and flank < 0.06:
								c = Color("#c0ad84")
					"river":
						# Only the wet, closed-side samples of scenery_v5._ground_arrays()
						# are required here. Avoid a second full terrain preparation.
						if not area.has_point(Vector2(x + 0.5, y + 0.5) * cell + origin):
							continue
						var edge := mini(mini(x, y), mini(n.x - 1 - x, n.y - 1 - y))
						var depth := 0.83 * (1.0 - smoothstep(0.66, 1.12, p.length())) * smoothstep(1.0, 8.0, edge)
						var i := x + y * n.x
						if depth <= banks[i]:
							continue
						banks[i] = depth
						c = Color("#24607a") if (x + 2 * y) % 9 else Color("#428098")
						c.a = clampf(depth * 3.0, 0.0, 1.0)
				page.set_pixel(x, y, c)
	return banks


static func _engrave(page: Image, grid: Dictionary, mask: PackedByteArray, n: Vector2i, canyon: bool) -> void:
	var height: PackedFloat32Array = grid.get("height_px", PackedFloat32Array())
	if height.size() != mask.size():
		return
	var gorge: PackedByteArray = grid.get("gorge", PackedByteArray())
	var bridge: PackedByteArray = grid.get("bridge", PackedByteArray())
	for y in n.y:
		for x in n.x:
			var i := x + y * n.x
			if not mask[i]:
				if i < gorge.size() and gorge[i]:
					var river := Color("#173c53") if canyon else Color("#215b71")
					if (x + 3 * y) % 17 == 0:
						river = river.lightened(0.15)
					page.set_pixel(x, y, river)
				continue
			if i < bridge.size() and bridge[i]:
				page.set_pixel(x, y, Color("#d89e54") if (x+y) % 3 else Color("#f1bf6a"))
				continue
			var ink := page.get_pixel(x, y)
			var h := height[i]
			var up := height[i - n.x] if y > 0 and mask[i - n.x] else h
			var west := height[i - 1] if x > 0 and mask[i - 1] else h
			var ramp := clampf((h * 2.0 - up - west) * 0.018, -0.16, 0.16)
			var relief := clampf(h / 96.0, -1.0, 1.0)
			ink = ink.lerp(HIGH if h > 0 else LOW, absf(relief) * 0.38)
			var band := floori(h / 28.0)
			if band != floori(up / 28.0) or band != floori(west / 28.0):
				ramp += 0.085 if ramp > 0.0 else -0.095
			ink = ink.lightened(ramp) if ramp > 0 else ink.darkened(-ramp)
			page.set_pixel(x, y, ink)
