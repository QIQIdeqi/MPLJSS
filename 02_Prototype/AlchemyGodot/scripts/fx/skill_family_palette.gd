extends RefCounted
## The same baked PixelFX sheet is used on canvas, billboards, and textured ground.
const DATA := preload("res://data/skills/skill_data.gd")
const ROOT := "res://art/vfx/family/"
const FOLDERS := {
	DATA.ATTRIBUTE_STARFIRE: "starfire", DATA.ATTRIBUTE_TIDE: "tide",
	DATA.ATTRIBUTE_CRYSTAL_CORE: "crystal", DATA.ATTRIBUTE_AETHER: "aether"
}
# Dark outline, shadow, body, lit face, and the small hottest highlight.
const RAMPS := {
	DATA.ATTRIBUTE_STARFIRE: [Color("#271a22"), Color("#863c30"), DATA.COLOR_STARFIRE, Color("#ffbf77"), Color("#fff7da")],
	DATA.ATTRIBUTE_TIDE: [Color("#102b34"), Color("#245e63"), DATA.COLOR_TIDE, Color("#93dfd2"), Color("#e6fff8")],
	DATA.ATTRIBUTE_CRYSTAL_CORE: [Color("#1b2439"), Color("#435774"), DATA.COLOR_CRYSTAL_CORE, Color("#bdcee6"), Color("#f6f8ff")],
	DATA.ATTRIBUTE_AETHER: [Color("#271e39"), Color("#604770"), DATA.COLOR_AETHER, Color("#d3bee7"), Color("#f7f1ff")],
}

static var _attributes: Dictionary = {}
static var _textures: Dictionary = {}


static func attribute_for(skill_id: String) -> String:
	if FOLDERS.has(skill_id):
		return skill_id
	if skill_id.begins_with("pr1_"):
		return String(DATA.by_id(skill_id).get("attribute",""))
	if not _attributes.has(skill_id):
		var row := DATA.by_id(skill_id)
		_attributes[skill_id] = String(row.get("attribute", ""))
	return _attributes[skill_id]

static func main_color(skill_id: String, fallback := Color.WHITE) -> Color:
	var family := attribute_for(skill_id)
	return RAMPS[family][2] if RAMPS.has(family) else fallback

static func light_color(skill_id: String, fallback := Color.WHITE) -> Color:
	var family := attribute_for(skill_id)
	return RAMPS[family][3] if RAMPS.has(family) else fallback

static func texture_for(source: Texture2D, skill_id: String) -> Texture2D:
	if source == null:
		return null
	var family := attribute_for(skill_id)
	if not FOLDERS.has(family) or source.resource_path.is_empty():
		return source
	if not _textures.has(family):
		_textures[family] = {}
	var cache: Dictionary = _textures[family]
	if not cache.has(source):
		var path := ROOT.path_join(FOLDERS[family]).path_join(source.resource_path.get_file())
		cache[source] = load(path) if ResourceLoader.exists(path, "Texture2D") else source
	return cache[source]
