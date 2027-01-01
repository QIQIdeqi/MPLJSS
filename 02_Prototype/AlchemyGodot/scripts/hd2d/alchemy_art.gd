extends RefCounted
## The same silhouettes appear in the inventory, trays, drag preview and loot.
## Runtime lookup follows the art sheet, independently of the catalog's sort.

const FOLIO := preload("res://scripts/hd2d/folio.gd")
const ROOT := "res://art/hd2d/alchemy/"
const MATERIALS := [
	"fire_powder", "dew", "magic_shard", "wind_crystal",
	"earth_core", "poison_sac", "ember_core", "slag",
	"nitrate_frost", "mist_moss", "shale_flake", "glow_mycelium",
	"copper_filings", "shell_lime", "mica_flake", "gel_bead",
]
const TOOLS := [
	"star", "tide", "crystal", "aether", "tray", "bag", "book", "pot",
	"failure", "sealed", "fire", "laurel",
]
const TINTS := [
	"ff9954", "62dcff", "e0a5ff", "87f9da",
	"ffd486", "b5ec5b", "ff7543", "f8a976",
	"beedff", "b8e575", "95b5da", "4aedd8",
	"fca070", "ffedbf", "efb2fd", "7df8c7",
]
static var _cache: Dictionary[String, Texture2D] = {}


static func sheet(name: String) -> Texture2D:
	if not _cache.has(name):
		_cache[name] = load(ROOT + name + ".png") as Texture2D
	return _cache[name]


static func _cell(name: String, index: int, size: Vector2i) -> Texture2D:
	if index < 0:
		return null
	var key := name + str(index)
	if not _cache.has(key):
		var sprite := AtlasTexture.new()
		sprite.atlas = sheet(name)
		sprite.region = Rect2i(Vector2i(index % 4, index / 4) * size, size)
		sprite.filter_clip = true
		_cache[key] = sprite
	return _cache[key]


static func ingredient(id: String, plated := false) -> Texture2D:
	if HARVEST.has(id):
		if not _cache.has(id):
			_cache[id] = _pixel_icon(HARVEST[id].palette,HARVEST[id].pixels)
		return _cache[id]
	return _cell("trays", MATERIALS.find(id), Vector2i(56, 44)) if plated else _cell(
		"ingredients", MATERIALS.find(id), Vector2i(32, 32))


static func instrument(id: String) -> Texture2D:
	return _cell("instruments", TOOLS.find(id), Vector2i(48, 48))


static func tint(id: String) -> Color:
	if HARVEST.has(id):
		return Color(HARVEST[id].palette[3])
	var index := MATERIALS.find(id)
	return Color(TINTS[index]) if index >= 0 else Color.TRANSPARENT

# Tiny pixel drawings shared by the workshop and the victory fountain.
# Draw the outline after decoding so adjacent leaves share a continuous edge.
const HARVEST := {
	"husk_gold": {
		"palette":["3c1e23","8c4120","ce7426","ffba35","ffe285","ffffd0"],
		"pixels":[
			"...............4....",
			"............4.4..4..",
			"............3.4.4...",
			"........4...35443...",
			"........43..45432...",
			"........343.3432..4.",
			".....4..353.23.443..",
			".....3..3432345432..",
			".....43.232334322...",
			".....453.23.11......",
			"..4..34323.5544433..",
			"..3...332.3433222...",
			"..43..2322221.......",
			"..343.33.544433.....",
			"...3423.332222......",
			"....332111..........",
			"....43.4333.........",
			"...43.3322..........",
			"..43................",
			".32.................",
		]},
	"twine_vine": {
		"palette":["17262a","235047","398557","65ca74","b7ed75","fffbab"],
		"pixels":[
			"..................4.",
			"...............4443.",
			".....3443....345432.",
			"...3544332..354332..",
			"..443...32.343322...",
			"..32..3.32.432......",
			"..32..322.43..2333..",
			"..232.....32.354432.",
			"...234444432343..32.",
			".....222343332..432.",
			"...34434321.223432..",
			"..443243......22....",
			".343.43..44.........",
			".32..32..343...222..",
			".32..232.33344432...",
			".232..222.223332....",
			"..232.4332..........",
			"...233332...........",
			"....443.............",
			"...32...............",
		]},
	"chime_seed": {
		"palette":["391733","783452","bc4265","ff7661","ffc864","fff5ab"],
		"pixels":[
			"..........44........",
			".........4.43.......",
			".........4.43...5...",
			"........3432...454..",
			"......434334....4...",
			".....453..343.......",
			"....5432...343......",
			"...443323344453.....",
			"..43323455433323....",
			"..332345433333223...",
			".4323454322333322...",
			".322344322.2333221..",
			".32233322...233221..",
			"..212222..4.22211...",
			"..11211..454.211....",
			"...11....343.11.....",
			".........232........",
			"....5.....1....4....",
			"...454..............",
			"....4...............",
		]},
}

# Gold fittings identify a modifier even beside a skill flask. Each body
# carries the same mark as its selector (circle, diamond or triangle).
const VIAL_STOPPER := [
	"..............133331..............",
	".............14ccb831.............",
	"............14fcba9871............",
	"............24fca98761............",
	"............139a987621............",
	"............1128886211............",
	"..........23322333223221..........",
	"..........35544433333221..........",
	"...........123321133221...........",
	"............dfe6777eed............",
	"............4fe76667e2............",
]
const VIAL_FOOT := [
	"..........12334433332221..........",
	".........2345544333332221.........",
	".........1112222222222111.........",
]
const VIALS := {
	"shape": {
		"liquid":["143049","105867","008484","08bcaa","45edca","8dffdf","e0fff4"],
		"body":[
			"..........ddd66666666ddd........4.",
			"........ffeddd777777ddd7ee.....454",
			"......ff5ddd7777777777ddd7ee....4.",
			".....ff55ddd7777777777dddd7ee.....",
			"....fb55dddd7777777777dddd876d....",
			"...fb55ccccd7777777777dbbbb876d...",
			"...fb58aaaaccccccbbbbbbaaaa876d...",
			"..fb5899999aaaa1111aaaa99999876d..",
			"..fb98999999914554431999c9998b6d..",
			"..fb9899988815411114318c5c888b6d..",
			"..fb98999881418888881318c8888b6d..",
			"..fb989998815188888814188888876d..",
			"..eb988887715177cc7713177777876d..",
			"...eb988b8714177ba771317777876d...",
			"...eb98b5b7131777777131777787ad...",
			"....eb98a6661416666131666687ad....",
			".....eb98666613444431666687ad.....",
			"......eb9a66666111166666a7ad......",
			".......eb9866666666666687ad.......",
			".........eb986666666687ad.........",
		]},
	"mechanism": {
		"liquid":["391c58","522a80","773cb9","9b5aed","bd83ff","e1b6ff","f9eaff"],
		"body":[
			"...........dd66666666dd.........4.",
			".........ffedd777777dd7ee......454",
			".......ff5dd7777777777dd7ee.....4.",
			".....ff55ddd7777777777dddd7ee.....",
			"...2542ddddd7777777777ddddd2432...",
			"...4255ccccd7777777777dbbbb8731...",
			"...4258aaaaccccccbbbbbbaaaa8731...",
			"...42589999aaaaa11aaaaa99998731...",
			"...429899999999145199999c998b31...",
			"...42989998888154431888c5c88b31...",
			"...429899988815188131888c888b31...",
			"...4298999881418888131888888731...",
			"...4298888715177557714177778731...",
			"...42988b8771417447131777778731...",
			"...4298b5b777141771317777778731...",
			"...42986a6666613443166666668731...",
			"...2429866666661341666666687232...",
			".....eb9a6666666116666666a7ad.....",
			"......eb986666666666666687ad......",
			"........eb98666666666687ad........",
		]},
	"trigger": {
		"liquid":["591f36","8f2722","cb3d1d","f96422","ff9a3c","ffcd69","fffee2"],
		"body":[
			"........43ddd66666666ddd32......4.",
			".....43edddddd777777dddddd732..454",
			"...435dddddd7777777777dddddd732.4.",
			"..24543ddddd7777777777ddddd24432..",
			".4355ddddddd7777777777ddddddd8732.",
			".4355ccccccd7777777777dbbbbbb8732.",
			".4358aaaaaaccccc11bbbbbaaaaaa8732.",
			".4358999999aaaa1551aaaa9999998732.",
			"..fb98999999999144199999c9998b6d..",
			"..342899988888153341888c5c888231..",
			"...fb9899988881411418888c888b6d...",
			"....fb98999881418814188888876d....",
			".....eb988887141771317777876d.....",
			"......eb9888141777713177876d......",
			".......eb9881411111131787ad.......",
			"........eb91544444444317ad........",
			".........eb111111111111ad.........",
			"..........3b9a666666a7a3..........",
			"...........3b98666687a3...........",
			"............3b986687a3............",
		]},
}

static func modifier_vial(kind: String) -> Texture2D:
	if not VIALS.has(kind):
		return null
	var key := "modifier_" + kind
	if not _cache.has(key):
		var spec: Dictionary = VIALS[kind]
		var palette: Array = ["211424","6b301c","b9662f","e69d42","ffda70","ffffe0"] + spec.liquid + ["585578","99b1c3","e3fcff"]
		_cache[key] = _pixel_icon(palette,VIAL_STOPPER + spec.body + VIAL_FOOT)
	return _cache[key]

static func _pixel_icon(palette: Array, pixels: Array) -> Texture2D:
	var image := Image.create_empty(pixels[0].length()+2,pixels.size()+2,false,Image.FORMAT_RGBA8)
	var ink := Color(palette[0])
	for y in pixels.size():
		var row: String = pixels[y]
		for x in row.length():
			if row[x] == ".":
				continue
			var pixel := Vector2i(x+1,y+1)
			for direction in [Vector2i.UP,Vector2i.LEFT,Vector2i.DOWN,Vector2i.RIGHT]:
				var edge: Vector2i = pixel + direction
				if image.get_pixelv(edge).a == 0:
					image.set_pixelv(edge,ink)
			image.set_pixelv(pixel,Color(palette[row[x].hex_to_int()]))
	return ImageTexture.create_from_image(image)


static func icon(image: Texture2D, extent: int) -> TextureRect:
	var widget := TextureRect.new()
	widget.mouse_filter = Control.MOUSE_FILTER_IGNORE
	widget.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	widget.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	widget.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	widget.texture = image
	widget.custom_minimum_size = Vector2.ONE * extent
	widget.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return widget


static func heading(label: Label, mark: String, size: int) -> void:
	var pad := StyleBoxEmpty.new()
	pad.content_margin_left = size + 9
	label.add_theme_stylebox_override("normal", pad)
	label.add_theme_font_override("font", FOLIO.display_font())
	label.add_theme_color_override("font_color", FOLIO.GOLD)
	var badge := icon(instrument(mark), size)
	label.add_child(badge)
	align_icon(badge, size)


static func align_icon(badge: TextureRect, extent: int) -> void:
	# Label layout runs after its children have entered the tree.
	badge.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	badge.offset_top = -floorf(extent * 0.5)
	badge.offset_bottom = badge.offset_top + extent
	badge.offset_right = extent


static func brass_rule(separator: Separator, vertical := false) -> void:
	var style := StyleBoxLine.new()
	style.color = Color(FOLIO.LINE, 0.7)
	style.vertical = vertical
	separator.add_theme_stylebox_override("separator", style)


static func decorate_panel(panel: Panel) -> void:
	var size := panel.size
	panel.draw_rect(Rect2(Vector2.ONE * 5, size - Vector2.ONE * 10), Color(FOLIO.LINE, 0.45), false)
	for edge: Vector2 in [Vector2(11, 11), Vector2(size.x - 11, 11),
			Vector2(11, size.y - 11), size - Vector2.ONE * 11]:
		diamond(panel, edge, 4, FOLIO.GOLD)


static func diamond(target: CanvasItem, center: Vector2, radius: float, tint_color: Color) -> void:
	target.draw_colored_polygon(PackedVector2Array([center + Vector2.UP * radius, center + Vector2.RIGHT * radius,
		center + Vector2.DOWN * radius, center + Vector2.LEFT * radius]), tint_color)
