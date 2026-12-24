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

# Sheets observed on opening casts. The real texture is still selected in
# texture_for(), including fallback for skills without a family variant.
const OPENING_SHEETS := {
	"sk_thunder_salt": ["thunder_salt"],
	"sk_fire_oil": ["fire_oil", "star_coal"],
	"sk_magnesium_ribbon": ["star_coal", "star_trace"],
	"sk_brittle_mark": ["brittle_mark_break"],
	"sk_cinder_moths": ["star_moth", "star_spark", "star_wick", "star_burn", "recipe_rivet_thud"],
	"sk_ember_flail": ["star_hammerstone", "star_wick", "star_burn"],
	"sk_copper_stamp": ["star_spark", "recipe_rivet_thud"],
	"sk_furnace_lens": ["star_trace"],
	"sk_roasting_sieve": ["star_coal"],
	"sk_mist_flask": ["water_vapour", "mist_zone"],
	"sk_condensing_tube": ["water_jet", "water_crown"],
	"sk_wind_flask": ["wind_burst"],
	"sk_return_wind_powder": ["return_wind", "wind_flask"],
	"sk_gravity_stone": ["gravity_flight", "gravity_zone"],
	"sk_corrosive_flask": ["acid_zone"],
	"sk_mithril_drop": ["water_jet", "mithril_impact", "water_crown"],
	"sk_siphon_tube": ["water_jet"],
	"sk_mercury_ring": ["mercury_ring", "water_crown", "water_jet"],
	"sk_crystal_spring": ["stone_fault"],
	"sk_frost_powder": ["crystal_prism"],
	"sk_wind_boots": ["wind_boots"],
	"sk_rift_wedge": ["crystal_ray"],
	"sk_sandcrystal_die": ["roller_glass", "crystal_sand", "crystal_settling_grit"],
	"sk_geode_jaws": ["stone_fault"],
	"sk_iceland_prism": ["crystal_ray", "roller_glass"],
	"sk_calcite_anvil": ["crystal_cube", "stone_fault"],
	"sk_crystal_growth": ["crystal_impact", "crystal_splinter", "stone_fault"],
	"sk_soul_needle": ["aether_filament", "aether_knot"],
	"sk_spirit_gel": ["aether_dose", "spirit_gel_flight_24f", "spirit_gel_impact_24f"],
	"sk_renewal_flask": ["renewal_flask"],
	"sk_shadow_shuttle": ["aether_knot"],
	"sk_wraith_whale": ["valve_steam", "aether_eruption", "distill_surge"],
	"sk_pulse_bandage": ["aether_filament"],
	"sk_tuning_fork": ["aether_filament", "wax_resonance"],
	"sk_feather_draught": ["feather_draught"],
}

# Retain speculative resources on the field, never on a worker or a saved
# object. Once actually used, the existing source-to-family cache owns them.
var pending := PackedStringArray()
var ready: Array[Texture2D] = []


func request_opening(ids: Array) -> void:
	var requests := {}
	for skill: String in ids:
		var family := attribute_for(skill)
		if not FOLDERS.has(family):
			continue
		var folder := ROOT.path_join(FOLDERS[family])
		for key in ["cast_glint","contact_spark","contact_burst"]:
			requests[folder.path_join(key + ".png")] = true
		for key in OPENING_SHEETS.get(skill, []):
			requests[folder.path_join(key + ".png")] = true
	for key in ["aether_dose","aether_shuttle","contact_spark"]:
		requests[ROOT.path_join("aether").path_join(key + ".png")] = true
	for path: String in requests:
		if ResourceLoader.has_cached(path) or pending.has(path):
			continue
		if ResourceLoader.exists(path,"Texture2D") and ResourceLoader.load_threaded_request(path,"Texture2D") == OK:
			pending.append(path)


func collect_opening(closing := false) -> void:
	for i in range(pending.size() - 1, -1, -1):
		var path := pending[i]
		if not closing and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		var texture := ResourceLoader.load_threaded_get(path) as Texture2D
		if texture != null and not closing:
			ready.append(texture)
		pending.remove_at(i)


static func attribute_for(skill_id: String) -> String:
	if FOLDERS.has(skill_id):
		return skill_id
	if not _attributes.has(skill_id):
		var row := DATA.combo_by_id(skill_id) if skill_id.begins_with("combo_") else DATA.by_id(skill_id)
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
