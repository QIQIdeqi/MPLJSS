extends RefCounted
## One small painted relief per visible chunk. The HUD retains the instrument,
## projection, contacts and pins. Evict with the streamer, never generate a
## neighbouring chunk or consume its RNG merely to show it through the lens.
const BRUSH := preload("res://scripts/hd2d/regions/catalog.gd")
const GRANARY := preload("res://scripts/hd2d/abandoned_granary.gd")
const F := preload("res://scripts/hd2d/folio.gd")
const PLATES := [
	# field, path, masonry, canopy, crown light
	[Color("#738452"), Color("#c8a06a"), Color("#9b9b7b"), Color("#163b37"), Color("#629057")],
	[Color("#93805a"), Color("#c5955f"), Color("#aaa082"), Color("#563a30"), Color("#b17746")],
	[Color("#55785e"), Color("#c69272"), Color("#999292"), Color("#233f43"), Color("#a16056")],
	[Color("#638273"), Color("#aaa46e"), Color("#8b94aa"), Color("#1a3844"), Color("#537e77")],
	[Color("#656e59"), Color("#ab7e59"), Color("#818ca4"), Color("#342f43"), Color("#98574c")],
]
var pages := {}


func draw(hud: Control) -> void:
	var node: Control = hud.terrain_ink
	var world: Node2D = hud.field
	var window: Rect2 = hud.map_bounds
	var theme: int = BRUSH.theme_for(world.layout_preset).surface
	node.draw_rect(Rect2(Vector2.ZERO, node.size), F.INK)
	if world.is_infinite_field() and world.infinite_layout:
		var chunks: Dictionary = world.infinite_layout.active_chunks
		for key: Vector2i in pages.keys():
			if not chunks.has(key):
				pages.erase(key)
		for key: Vector2i in chunks:
			var chunk: Dictionary = chunks[key]
			if not window.intersects(chunk.bounds):
				continue
			if not pages.has(key) or not is_same(pages[key].tiles, chunk.tiles):
				pages[key] = _paint(chunk.tiles, chunk.props, chunk.bounds, theme)
			_project(hud, pages[key], window)
	else:
		if not pages.has(Vector2i.ZERO) or not is_same(pages[Vector2i.ZERO].tiles, world.tiles):
			var room := GRANARY.bounds_for(world)
			if room.has_area():
				var image := GRANARY.survey(room, window)
				pages[Vector2i.ZERO] = {"picture": ImageTexture.create_from_image(image), "tiles": world.tiles, "bounds": window}
			else:
				pages[Vector2i.ZERO] = _paint(world.tiles, world.props, window, theme)
		_project(hud, pages[Vector2i.ZERO], window)
		var play: Rect2 = world.player.movement_bounds.intersection(window)
		if play.has_area():
			node.draw_rect(Rect2(hud.map_point(play.position), play.size * hud._map_scale()), F.GOLD, false)
	glass(node)


static func glass(node: Control) -> void:
	var p := node.size * 0.5
	var r := minf(p.x, p.y)
	# Recess the print into the original brass instrument. Contacts and
	# bearings are drawn on top of this edge, not darkened by the glass.
	node.draw_arc(p, r - 3.5, 0.0, TAU, 80, Color("#04142059"), 8.0, true)
	node.draw_arc(p, r - 1.8, 0.0, TAU, 80, Color("#04142089"), 4.0, true)
	node.draw_arc(p, r - 6.0, PI * 1.08, PI * 1.52, 30, Color("#fff2c956"), 1.2, true)


static func _project(hud: Control, page: Dictionary, window: Rect2) -> void:
	var area: Rect2 = page.bounds
	var crop := area.intersection(window)
	var image: Texture2D = page.picture
	var scale := image.get_size() / area.size
	var from := Rect2((crop.position - area.position) * scale, crop.size * scale)
	var to := Rect2(hud.map_point(crop.position), crop.size * hud._map_scale())
	hud.terrain_ink.draw_texture_rect_region(image, to, from)


static func _paint(tiles: Array, props: Array, bounds: Rect2, theme: int) -> Dictionary:
	var colors: Array = PLATES[theme]
	var tile_size: Vector2 = tiles[0].rect.size if not tiles.is_empty() else bounds.size
	var grid := Vector2i((bounds.size / tile_size).round()).max(Vector2i.ONE)
	var image := Image.create_empty(grid.x, grid.y, false, Image.FORMAT_RGBA8)
	image.fill(colors[0])
	var dyes := {}
	for tile: Dictionary in tiles:
		var texture: Texture2D = tile.texture
		if not dyes.has(texture):
			var weight := BRUSH.ground_weights(texture, 0)
			dyes[texture] = colors[0] if weight.a > 0 else (colors[0] * weight.r
					+ colors[1] * weight.g + colors[2] * weight.b)
		var p := Vector2i(((tile.rect.position - bounds.position) / tile_size).round())
		var k := posmod(hash(Vector2i(tile.rect.position.round())), 7)
		image.set_pixelv(p, Color(dyes[texture] * (0.94 + k * 0.02), 1.0))
	# Expand first so the soft transition occupies just a fraction of a cell.
	image.resize(grid.x * 3, grid.y * 3, Image.INTERPOLATE_NEAREST)
	var size := Vector2i((bounds.size / 5.0).round()).clamp(Vector2i.ONE, Vector2i(512, 512))
	image.resize(size.x, size.y, Image.INTERPOLATE_BILINEAR)
	var units := Vector2(size) / bounds.size
	for tile: Dictionary in tiles:
		var p := Vector2i(((tile.rect.get_center() - bounds.position) * units).floor())
		var seed_ := posmod(hash(Vector2i(tile.rect.position.round())), 113)
		var c := image.get_pixelv(p)
		_stamp(image, p + Vector2i(seed_ % 5 - 2, seed_ % 3 - 1), 3, 1, c.lightened(0.14))
		_stamp(image, p + Vector2i(1 - seed_ % 4, 3 - seed_ % 2), 2, 1, c.darkened(0.12))
	for prop in props:
		var role: String = BRUSH.BRUSHES.get(prop.texture.resource_path, "stone")
		var at := Vector2i(((prop.position - bounds.position) * units).round())
		var solid: bool = prop.collision != Vector2.ZERO if prop is Dictionary else role != "bush"
		_symbol(image, colors, at, role, solid)
	return {"picture": ImageTexture.create_from_image(image), "tiles": tiles, "bounds": bounds}


static func _stamp(page: Image, p: Vector2i, w: int, h: int, tint: Color) -> void:
	var region := Rect2i(p - Vector2i(w >> 1, h >> 1), Vector2i(w, h))
	page.fill_rect(region.intersection(Rect2i(Vector2i.ZERO, page.get_size())), tint)


static func _symbol(page: Image, colors: Array, p: Vector2i, role: String, solid: bool) -> void:
	var shadow := Color("#182d32")
	if not solid:
		_stamp(page, p, 5, 3, colors[0].darkened(0.39))
		_stamp(page, p + Vector2i(1,-1), 2, 2, colors[4])
		return
	match role:
		"oak":
			_stamp(page, p + Vector2i(1,2), 11, 8, shadow)
			_stamp(page, p, 13, 6, colors[3])
			_stamp(page, p + Vector2i.UP, 8, 11, colors[3])
			_stamp(page, p - Vector2i(1,2), 7, 4, colors[4])
			_stamp(page, p - Vector2i(2,4), 3, 3, colors[4].lightened(0.27))
		"fence", "hedge", "brick", "ruin":
			_stamp(page, p, 15, 5, shadow)
			_stamp(page, p + Vector2i.UP, 13, 2, colors[4] if role == "hedge" else Color("#895e43"))
			for dx: int in [-6, 6]:
				_stamp(page, p + Vector2i(dx,-1), 2, 3, F.BRASS)
		_:
			_stamp(page, p + Vector2i.DOWN, 9, 8, shadow)
			_stamp(page, p + Vector2i.UP, 6, 5, Color("#965e42"))
			_stamp(page, p + Vector2i(-1,-3), 5, 2, F.GOLD)
