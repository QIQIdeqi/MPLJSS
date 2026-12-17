extends RefCounted
## Rune type, independent of tier or instance UID. The last two marks belong
## to the original practice set and never enter the reward catalog.

const DIRECTION := preload("res://scripts/hd2d/art_direction.gd")
const SPELLS := preload("res://scripts/hd2d/spell_icons.gd")
const BOLT := "res://art/hd2d/runes/bolt.png"
const SHEET := "res://art/hd2d/runes/runes.png"
const CHAIN := preload("res://art/hd2d/runes/kill_chain.svg")
const ORDER := [
	"split", "quick", "film", "gather",
	"concentrate", "slowfield", "stride", "link",
	"extract", "overflow", "burst", "bounce",
	"pierce", "reversal", "follow", "decoy",
	"focus", "pin", "store", "trap",
	"reserve_damage", "gild", "damage_up", "area_up",
	"heal_up", "control_time", "cast_range", "zone_time",
	"push_distance", "shot_speed", "echo", "reserve",
]
static var _cache: Dictionary[StringName, Texture2D] = {}
static var _bolt: Texture2D


static func host_texture(id: StringName, fallback: Texture2D = null) -> Texture2D:
	# The independent basic attack can hold runes but has no workshop recipe.
	if id != &"magic_bolt":
		return SPELLS.texture(id, fallback)
	if not DIRECTION.enabled():
		return fallback
	if not _bolt and ResourceLoader.exists(BOLT, "Texture2D"):
		_bolt = load(BOLT) as Texture2D
	return _bolt if _bolt else fallback


static func texture(id: StringName, fallback: Texture2D = null) -> Texture2D:
	if not DIRECTION.enabled():
		return fallback
	if _cache.has(id):
		return _cache[id]
	if id == &"kill_chain":
		# Keep the legacy atlas indices stable, including the practice marks.
		var pixels := CHAIN.get_image()
		for y in pixels.get_height():
			for x in pixels.get_width():
				var c := pixels.get_pixel(x,y)
				c.a = 1.0 if c.a > 0.48 else 0.0
				pixels.set_pixel(x,y,c)
		pixels.fix_alpha_edges()
		_cache[id] = ImageTexture.create_from_image(pixels)
		return _cache[id]
	var index := ORDER.find(String(id))
	if index < 0 or not ResourceLoader.exists(SHEET, "Texture2D"):
		return fallback
	var glyph := AtlasTexture.new()
	glyph.atlas = load(SHEET) as Texture2D
	if not glyph.atlas:
		return fallback
	glyph.region = Rect2i(index % 4 * 48, index / 4 * 48, 48, 48)
	glyph.filter_clip = true
	_cache[id] = glyph
	return glyph
