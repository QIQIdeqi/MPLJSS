extends RefCounted
## Resolve a revealed base skill. The caller owns discovery and sealed slots.
## The sheet uses stable recipe numbers, independent of catalog iteration order.

const DIRECTION := preload("res://scripts/hd2d/art_direction.gd")
const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const SHEET := "res://art/hd2d/spells/spells.png"
const FAMILIES := ["star", "tide", "crystal", "aether"]
const GRID := Vector2i(4, 3)
const CELL := Vector2i(48, 48)
static var _sheet: Texture2D
static var _cache: Dictionary[StringName, Texture2D] = {}


static func texture(id: StringName, fallback: Texture2D = null) -> Texture2D:
	if not DIRECTION.enabled():
		return fallback
	if _cache.has(id):
		return _cache[id]
	var school := FAMILIES.find(CATALOG.family(id))
	var index := CATALOG.recipe_index(id) - 1
	if school < 0 or index < 0 or index >= GRID.x * GRID.y:
		return fallback
	if not _sheet:
		if not ResourceLoader.exists(SHEET, "Texture2D"):
			return fallback
		_sheet = load(SHEET) as Texture2D
		if not _sheet:
			return fallback
	var icon := AtlasTexture.new()
	icon.atlas = _sheet
	icon.region = Rect2i(Vector2i(index % GRID.x, school * GRID.y + index / GRID.x) * CELL, CELL)
	icon.filter_clip = true
	_cache[id] = icon
	return icon
