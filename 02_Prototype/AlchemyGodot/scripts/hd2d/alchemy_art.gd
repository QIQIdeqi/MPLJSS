extends RefCounted
## The same silhouettes appear in the inventory, trays, drag preview and loot.
## Runtime lookup follows the art sheet, independently of the catalog's sort.

const DIRECTION := preload("res://scripts/hd2d/art_direction.gd")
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


static func enabled() -> bool:
	return DIRECTION.enabled()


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
	return _cell("trays", MATERIALS.find(id), Vector2i(56, 44)) if plated else _cell(
		"ingredients", MATERIALS.find(id), Vector2i(32, 32))


static func instrument(id: String) -> Texture2D:
	return _cell("instruments", TOOLS.find(id), Vector2i(48, 48))


static func tint(id: String) -> Color:
	var index := MATERIALS.find(id)
	return Color(TINTS[index]) if index >= 0 else Color.TRANSPARENT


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
