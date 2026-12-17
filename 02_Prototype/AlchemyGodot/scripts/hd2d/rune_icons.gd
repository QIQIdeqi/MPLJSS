extends RefCounted

const DIRECTION := preload("res://scripts/hd2d/art_direction.gd")
const SPELLS := preload("res://scripts/hd2d/spell_icons.gd")
const BOLT := "res://art/hd2d/runes/bolt.png"
const INK := Color("#fff1cf")

# Keep the original practice indices stable. All views share one single-ink mark per rune.
const ORDER := [
	"split", "quick", "film", "gather",
	"concentrate", "slowfield", "stride", "link",
	"extract", "overflow", "burst", "bounce",
	"pierce", "reversal", "follow", "decoy",
	"focus", "pin", "store", "trap",
	"reserve_damage", "gild", "damage_up", "area_up",
	"heal_up", "control_time", "cast_range", "zone_time",
	"push_distance", "shot_speed", "kill_chain",
	"rapid", "volley", "spread", "orbit", "pull",
	"shatter", "retort", "imbue", "crit_chance", "crit_damage",
]

# 64-unit silhouettes with round terminals. Leave room for the stone rim at 18px.
const CUTS := {
	"split":"M32 56 V33 L11 12 M11 26 V12 H25 M32 33 L53 12 M39 12 H53 V26",
	"quick":"M17 20 A21 21 0 1 1 20 49 M35 22 V34 L45 40 M6 27 H20 M10 38 H22",
	"film":"M11 14 Q25 14 32 7 Q39 14 53 14 V27 Q52 46 32 57 Q12 46 11 27 Z M22 31 H42",
	"gather":"M11 11 H24 V34 A8 8 0 0 0 40 34 V11 H53 V34 A21 21 0 0 1 11 34 Z M11 22 H24 M40 22 H53",
	"concentrate":"M22 8 H42 M26 8 V25 L10 48 Q7 55 15 55 H49 Q57 55 54 48 L38 25 V8 M19 36 Q26 30 33 36 T45 36",
	"slowfield":"M11 18 Q21 10 32 18 T53 18 M8 32 Q20 24 32 32 T56 32 M11 46 Q21 38 32 46 T53 46",
	"stride":"M29 10 H46 L40 33 Q55 37 56 48 H20 L24 31 M7 18 H18 M8 29 H14 M18 56 H51",
	"link":"M29 21 L35 15 Q45 5 54 14 Q63 23 51 34 L44 41 M35 43 L29 49 Q19 59 10 50 Q1 41 13 30 L20 23 M21 42 L43 20",
	"extract":"M32 6 Q13 28 13 38 A19 19 0 1 0 51 38 Q51 28 32 6 Z M32 28 V45 M24 37 H40",
	"overflow":"M10 18 H42 V36 Q40 51 26 52 Q12 51 10 36 Z M10 29 Q20 22 30 29 T50 29 Q56 29 56 36 V47 M50 43 L56 50 61 43",
	"burst":"M32 5 L38 21 51 13 44 27 59 32 44 37 51 51 37 44 32 59 27 44 13 51 20 37 5 32 20 27 13 13 26 21 Z",
	"bounce":"M8 17 L26 48 54 12 M39 14 L54 12 55 27 M14 56 H39",
	"pierce":"M11 53 L53 11 M38 11 H53 V26 M14 38 A19 19 0 0 1 38 14 M50 26 A19 19 0 0 1 26 50",
	"reversal":"M24 10 L9 25 24 40 M9 25 H42 A14 14 0 0 1 42 53 H23",
	"follow":"M26 29 A8 8 0 1 0 42 29 A8 8 0 1 0 26 29 M20 53 Q34 32 48 53 M54 21 C40 1 12 10 10 34 M5 27 L10 36 19 30",
	"decoy":"M11 19 H42 V36 Q42 48 27 55 Q11 48 11 36 Z M20 30 L25 33 M34 30 L31 33 M22 9 H53 V32 L49 40",
	"focus":"M13 32 A19 19 0 1 1 51 32 A19 19 0 1 1 13 32 M32 6 V19 M32 45 V58 M6 32 H19 M45 32 H58 M30 32 H34",
	"pin":"M20 8 H44 M24 8 V22 L13 33 H51 L40 22 V8 M32 33 V56",
	"store":"M22 8 H42 V16 H22 Z M20 17 Q13 20 13 28 V49 Q13 55 20 55 H44 Q51 55 51 49 V28 Q51 20 44 17 M13 36 Q22 30 32 36 T51 36",
	"trap":"M6 24 L15 47 H49 L58 24 M9 28 L22 36 24 23 32 34 40 23 42 36 55 28 M25 56 H39",
	"reserve_damage":"M38 6 L17 34 H30 L25 52 49 24 H36 Z M8 41 Q10 55 21 56 M44 53 Q55 49 56 37",
	"gild":"M8 32 A24 24 0 1 0 56 32 A24 24 0 1 0 8 32 M32 20 L44 32 32 44 20 32 Z",
	"damage_up":"M18 36 L42 12 54 10 52 22 28 46 M12 30 L34 52 M23 41 L11 53 M8 50 L14 56",
	"area_up":"M10 24 V10 H24 M10 10 L24 24 M40 10 H54 V24 M54 10 L40 24 M10 40 V54 H24 M10 54 L24 40 M40 54 H54 V40 M54 54 L40 40",
	"heal_up":"M24 8 H40 V24 H56 V40 H40 V56 H24 V40 H8 V24 H24 Z",
	"control_time":"M14 8 H50 M14 56 H50 M18 8 Q18 22 32 32 Q46 42 46 56 M46 8 Q46 22 32 32 Q18 42 18 56 M24 19 H40",
	"cast_range":"M23 7 Q48 32 23 57 M23 7 L9 32 23 57 M9 32 H57 M49 24 L57 32 49 40",
	"zone_time":"M15 25 A17 17 0 1 1 49 25 A17 17 0 1 1 15 25 M32 15 V26 L40 29 M14 42 C-7 56 71 56 50 42",
	"push_distance":"M6 32 H58 M17 20 L6 32 17 44 M47 20 L58 32 47 44 M32 12 V20 M32 44 V52",
	"shot_speed":"M25 13 L57 32 25 51 33 32 Z M7 32 H23 M10 20 H17 M10 44 H17",
	"kill_chain":"M9 28 A23 23 0 0 1 51 20 M39 20 H52 V8 M55 36 A23 23 0 0 1 13 44 M25 44 H12 V56 M32 27 L37 32 32 37 27 32 Z",
	"rapid":"M13 14 L31 32 13 50 M33 14 L51 32 33 50",
	"volley":"M32 54 V7 M23 16 L32 7 41 16 M32 54 L8 24 M8 36 V24 H20 M32 54 L56 24 M44 24 H56 V36",
	"spread":"M32 26 L38 32 32 38 26 32 Z M32 26 V17 M26 32 L15 43 M38 32 L49 43 M26 11 A6 6 0 1 0 38 11 A6 6 0 1 0 26 11 M5 48 A6 6 0 1 0 17 48 A6 6 0 1 0 5 48 M47 48 A6 6 0 1 0 59 48 A6 6 0 1 0 47 48",
	"orbit":"M8 48 C-3 32 45 -3 56 16 C67 32 19 67 8 48 Z M21 13 C38 -2 61 54 39 55 M28 32 L32 27 36 32 32 37 Z",
	"pull":"M6 32 H21 M13 23 L21 32 13 41 M58 32 H43 M51 23 L43 32 51 41 M19 13 Q32 3 45 13 M19 51 Q32 61 45 51 M32 25 V39",
	"shatter":"M23 12 L7 31 21 50 25 38 19 29 Z M41 52 L57 33 43 14 39 26 45 35 Z M35 7 L28 26 36 34 29 57",
	"retort":"M7 14 Q11 46 32 56 Q53 46 57 14 L45 19 M7 14 L19 19 M32 40 V7 M20 20 L32 7 44 20 M23 32 H41",
	"imbue":"M27 7 Q9 29 9 39 A18 18 0 1 0 45 39 Q45 29 27 7 Z M11 37 Q19 30 27 37 T43 37 M49 7 V23 M41 15 H57",
	"crit_chance":"M16 51 L48 13 M8 20 A8 8 0 1 0 24 20 A8 8 0 1 0 8 20 M40 44 A8 8 0 1 0 56 44 A8 8 0 1 0 40 44",
	"crit_damage":"M26 8 H38 L34 35 H30 Z M31 47 H33 M7 24 L16 35 M57 24 L48 35 M9 46 L20 53 M55 46 L44 53",
}
static var _cache: Dictionary[StringName, Texture2D] = {}
static var _bolt: Texture2D

static func raster(id: StringName) -> Image:
	var path: String = CUTS.get(String(id),"")
	if path.is_empty():
		return null
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="0 0 64 64"><path d="%s" fill="none" stroke="#ffffff" stroke-width="5.2" stroke-linecap="round" stroke-linejoin="round"/></svg>' % path
	var image := Image.new()
	if image.load_svg_from_string(svg) != OK:
		return null
	# Alpha carries all antialiasing. Keep the same ivory ink even on translucent edges.
	var bytes := image.get_data()
	for offset in range(0,bytes.size(),4):
		bytes[offset] = INK.r8
		bytes[offset+1] = INK.g8
		bytes[offset+2] = INK.b8
	return Image.create_from_data(96,96,false,Image.FORMAT_RGBA8,bytes)

static func texture(id: StringName, fallback: Texture2D = null) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var pixels := raster(id)
	if pixels == null:
		return fallback
	pixels.generate_mipmaps()
	_cache[id] = ImageTexture.create_from_image(pixels)
	return _cache[id]

static func host_texture(id: StringName, fallback: Texture2D = null) -> Texture2D:
	# The independent basic attack can hold runes but has no workshop recipe.
	if id != &"magic_bolt":
		return SPELLS.texture(id, fallback)
	if not DIRECTION.enabled():
		return fallback
	if not _bolt and ResourceLoader.exists(BOLT, "Texture2D"):
		_bolt = load(BOLT) as Texture2D
	return _bolt if _bolt else fallback
